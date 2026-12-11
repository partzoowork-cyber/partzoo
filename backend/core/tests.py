from decimal import Decimal
from unittest.mock import patch
from django.core.management import call_command
from django.test import TestCase
from rest_framework.test import APIClient

from accounts.models import Address, User
from catalog.models import Product
from orders.models import Order, SellerOrder


class PartzzoMarketplaceTests(TestCase):
    @classmethod
    def setUpTestData(cls):
        call_command('seed_partzzo')

    def setUp(self):
        self.client = APIClient()

    def _login(self, email, password, admin=False):
        url = '/api/v1/auth/admin/login' if admin else '/api/v1/auth/login'
        res = self.client.post(url, {'email': email, 'password': password}, format='json')
        return res

    def _auth_client(self, email, password, admin=False):
        c = APIClient()
        res = c.post('/api/v1/auth/admin/login' if admin else '/api/v1/auth/login', {'email': email, 'password': password}, format='json')
        self.assertEqual(res.status_code, 200, res.data)
        c.credentials(HTTP_AUTHORIZATION=f"Bearer {res.data['access_token']}")
        return c

    # 1. Auth & Role Separation Tests
    def test_public_admin_signup_is_blocked(self):
        res = self.client.post('/api/v1/auth/signup', {
            'name': 'Hacker',
            'email': 'hacker@example.com',
            'phone_number': '+919999999999',
            'password': 'StrongPassword@123',
            'role': 'admin',
        }, format='json')
        self.assertEqual(res.status_code, 403)

    def test_admin_blocked_on_regular_login_and_allowed_on_admin_login(self):
        res_reg = self._login('admin@partzzo.com', 'Admin@12345', admin=False)
        self.assertEqual(res_reg.status_code, 403)

        res_adm = self._login('admin@partzzo.com', 'Admin@12345', admin=True)
        self.assertEqual(res_adm.status_code, 200)
        self.assertEqual(res_adm.data['role'], 'admin')

    def test_non_admin_blocked_on_admin_login_and_admin_apis(self):
        res = self._login('user@partzzo.com', 'User@12345', admin=True)
        self.assertEqual(res.status_code, 403)

        user_c = self._auth_client('user@partzzo.com', 'User@12345')
        self.assertEqual(user_c.get('/api/v1/admin/users').status_code, 403)
        self.assertEqual(user_c.get('/api/v1/admin/dashboard').status_code, 403)

    def test_pending_dealer_cannot_login_until_admin_approves(self):
        res = self._login('pending.dealer@partzzo.com', 'Dealer@12345')
        self.assertEqual(res.status_code, 403)
        self.assertIn('pending admin verification', res.data['detail'].lower())

        # Admin approves pending dealer
        admin_c = self._auth_client('admin@partzzo.com', 'Admin@12345', admin=True)
        pending_user = User.objects.get(email='pending.dealer@partzzo.com')
        approve = admin_c.post(f'/api/v1/admin/users/{pending_user.id}/action', {'action': 'approve'}, format='json')
        self.assertEqual(approve.status_code, 200)

        # Now login succeeds
        res2 = self._login('pending.dealer@partzzo.com', 'Dealer@12345')
        self.assertEqual(res2.status_code, 200)
        self.assertEqual(res2.data['role'], 'dealer')

    # 2. Seller Object-Level Isolation
    def test_seller_cannot_modify_another_sellers_product(self):
        dealer_c = self._auth_client('dealer@partzzo.com', 'Dealer@12345')
        workshop_prod = Product.objects.filter(seller__seller_type='workshop').first()
        res = dealer_c.patch(f'/api/v1/seller/products/{workshop_prod.id}/stock', {'stock_quantity': 999}, format='json')
        self.assertEqual(res.status_code, 404)

    # 3. Multi-Seller Checkout, Stock Deduction, Cancellation & Stock Restoration
    def test_multi_seller_checkout_and_stock_restoration(self):
        user_c = self._auth_client('user@partzzo.com', 'User@12345')
        dealer_prod = Product.objects.get(sku='BSH-BP-HC18')
        workshop_prod = Product.objects.get(sku='BRM-BP-HC18')
        d_stock_before = dealer_prod.stock_quantity
        w_stock_before = workshop_prod.stock_quantity

        # Insufficient stock rejected
        bad = user_c.post('/api/v1/cart/items', {'product_id': dealer_prod.id, 'quantity': d_stock_before + 10}, format='json')
        self.assertEqual(bad.status_code, 400)

        # Add items from two different sellers (1 Dealer + 1 Workshop)
        self.assertEqual(user_c.post('/api/v1/cart/items', {'product_id': dealer_prod.id, 'quantity': 2}, format='json').status_code, 200)
        self.assertEqual(user_c.post('/api/v1/cart/items', {'product_id': workshop_prod.id, 'quantity': 1}, format='json').status_code, 200)

        address = Address.objects.filter(user__email='user@partzzo.com').first()
        checkout_res = user_c.post('/api/v1/orders/checkout', {
            'address_id': address.id,
            'payment_method': 'upi',
            'coupon_code': 'SAVE10',
        }, format='json')
        self.assertEqual(checkout_res.status_code, 201, checkout_res.data)
        order_id = checkout_res.data['id']
        self.assertEqual(len(checkout_res.data['seller_orders']), 2)
        self.assertGreater(float(checkout_res.data['discount_total']), 0)

        # Verify stock deducted atomically
        dealer_prod.refresh_from_db()
        workshop_prod.refresh_from_db()
        self.assertEqual(dealer_prod.stock_quantity, d_stock_before - 2)
        self.assertEqual(workshop_prod.stock_quantity, w_stock_before - 1)

        # Verify seller isolation on orders
        dealer_c = self._auth_client('dealer@partzzo.com', 'Dealer@12345')
        d_orders = dealer_c.get('/api/v1/seller/orders')
        self.assertEqual(d_orders.status_code, 200)
        self.assertEqual(len(d_orders.data['results']), 1)

        # Customer cancels order -> stock restored atomically
        cancel_res = user_c.post(f'/api/v1/orders/{order_id}/cancel', {'reason': 'Changed mind'}, format='json')
        self.assertEqual(cancel_res.status_code, 200)
        self.assertEqual(cancel_res.data['overall_status'], 'cancelled')

        dealer_prod.refresh_from_db()
        workshop_prod.refresh_from_db()
        self.assertEqual(dealer_prod.stock_quantity, d_stock_before)
        self.assertEqual(workshop_prod.stock_quantity, w_stock_before)

    # 4. Seller Order Workflow & Verified Purchase Review
    def test_order_workflow_and_verified_review(self):
        user_c = self._auth_client('user@partzzo.com', 'User@12345')
        dealer_c = self._auth_client('dealer@partzzo.com', 'Dealer@12345')
        prod = Product.objects.get(sku='BSH-BP-HC18')

        # Cannot review before delivery
        pre_rev = user_c.post('/api/v1/reviews', {'product': prod.id, 'rating': 5, 'comment': 'Great'}, format='json')
        self.assertEqual(pre_rev.status_code, 403)

        # Place order
        user_c.post('/api/v1/cart/items', {'product_id': prod.id, 'quantity': 1}, format='json')
        address = Address.objects.filter(user__email='user@partzzo.com').first()
        order_res = user_c.post('/api/v1/orders/checkout', {'address_id': address.id, 'payment_method': 'cod'}, format='json')
        so_id = order_res.data['seller_orders'][0]['id']

        # Invalid status jump (confirmed -> delivered) blocked
        bad_jump = dealer_c.patch(f'/api/v1/seller/orders/{so_id}/status', {'status': 'delivered'}, format='json')
        self.assertEqual(bad_jump.status_code, 400)

        # Valid transitions: confirmed -> processing -> shipped -> delivered
        for st in ('processing', 'shipped', 'delivered'):
            r = dealer_c.patch(f'/api/v1/seller/orders/{so_id}/status', {'status': st, 'tracking_number': 'TRK123'}, format='json')
            self.assertEqual(r.status_code, 200, r.data)

        # Now customer can review!
        rev = user_c.post('/api/v1/reviews', {'product': prod.id, 'rating': 5, 'title': 'Perfect fit', 'comment': 'Genuine Bosch pads.'}, format='json')
        self.assertEqual(rev.status_code, 201, rev.data)
        prod.refresh_from_db()
        self.assertEqual(prod.rating_avg, Decimal('5.00'))

    # 5. AI Features & Fallback Resilience
    def test_ai_nl_search_compatibility_listing_and_admin_insights_with_fallback(self):
        # NL Search with typo ("break pads") + vehicle + year + price ceiling
        res = self.client.post('/api/v1/ai/search', {
            'query': 'Find front break pads for a 2018 Honda City under ₹3,000',
        }, format='json')
        self.assertEqual(res.status_code, 200, res.data)
        self.assertTrue(res.data['ai_labeled'])
        self.assertEqual(res.data['extracted_filters']['make'], 'Honda')
        self.assertEqual(res.data['extracted_filters']['model'], 'City')
        self.assertEqual(res.data['extracted_filters']['year'], 2018)
        self.assertEqual(res.data['extracted_filters']['max_price'], 3000)
        self.assertGreaterEqual(res.data['results_count'], 2)

        # Vehicle compatibility distinguishes verified vs inferred
        compat = self.client.post('/api/v1/ai/compatibility', {
            'make': 'Honda', 'model': 'City', 'year': 2018, 'part_query': 'brake',
        }, format='json')
        self.assertEqual(compat.status_code, 200)
        self.assertGreaterEqual(len(compat.data['verified_matches']), 2)
        self.assertEqual(compat.data['verified_matches'][0]['match_type'], 'verified')

        # Seller listing assistant requires seller review
        dealer_c = self._auth_client('dealer@partzzo.com', 'Dealer@12345')
        draft = dealer_c.post('/api/v1/ai/seller/draft-listing', {
            'part_name': 'Rear Brake Rotor', 'brand': 'Brembo', 'compatible_vehicles': 'Honda City 2018',
        }, format='json')
        self.assertEqual(draft.status_code, 200)
        self.assertTrue(draft.data['requires_seller_review'])
        self.assertIn('title', draft.data['draft'])

        # Admin insights shows underlying metrics AND gracefully falls back if external provider errors
        admin_c = self._auth_client('admin@partzzo.com', 'Admin@12345', admin=True)
        with patch('ai_assistant.services.get_ai_provider') as mock_prov:
            mock_prov.return_value.name = 'gemini'
            mock_prov.return_value.summarize_admin_metrics.side_effect = RuntimeError('API down')
            ins = admin_c.get('/api/v1/ai/admin/insights')
            self.assertEqual(ins.status_code, 200)
            self.assertEqual(ins.data['ai_mode'], 'fallback')
            self.assertIn('underlying_metrics', ins.data)
            self.assertIn('summary', ins.data)

    # 6. Workshop Purchasing from Dealers
    def test_workshop_can_buy_from_dealer_but_not_from_workshop(self):
        workshop_c = self._auth_client('workshop@partzzo.com', 'Workshop@12345')
        dealer_c = self._auth_client('dealer@partzzo.com', 'Dealer@12345')
        dealer_prod = Product.objects.get(sku='BSH-BP-HC18')
        workshop_prod = Product.objects.get(sku='BRM-BP-HC18')
        stock_before = dealer_prod.stock_quantity

        # Workshop cannot buy from another workshop / itself
        blocked = workshop_c.post('/api/v1/cart/items', {'product_id': workshop_prod.id, 'quantity': 1}, format='json')
        self.assertEqual(blocked.status_code, 403)

        # Dealer cannot use buyer cart
        dealer_blocked = dealer_c.post('/api/v1/cart/items', {'product_id': dealer_prod.id, 'quantity': 1}, format='json')
        self.assertEqual(dealer_blocked.status_code, 403)

        # Workshop CAN add Dealer's part and checkout
        added = workshop_c.post('/api/v1/cart/items', {'product_id': dealer_prod.id, 'quantity': 2}, format='json')
        self.assertEqual(added.status_code, 200, added.data)

        checkout_res = workshop_c.post('/api/v1/orders/checkout', {
            'new_address': {
                'label': 'Workshop Bay',
                'recipient_name': 'Precision Motors Workshop',
                'phone': '+919000000003',
                'line1': '77 HSR Layout',
                'city': 'Bengaluru',
                'state': 'Karnataka',
                'postal_code': '560102',
            },
            'payment_method': 'upi',
        }, format='json')
        self.assertEqual(checkout_res.status_code, 201, checkout_res.data)
        dealer_prod.refresh_from_db()
        self.assertEqual(dealer_prod.stock_quantity, stock_before - 2)

    # 7. Dealers & Workshops Can View Admin/Company Policies, Terms, Privacy & Details
    def test_dealer_and_workshop_can_view_company_policies(self):
        for email, pwd in [('dealer@partzzo.com', 'Dealer@12345'), ('workshop@partzzo.com', 'Workshop@12345')]:
            c = self._auth_client(email, pwd)
            res = c.get('/api/v1/cms/policies')
            self.assertEqual(res.status_code, 200)
            self.assertIn('company', res.data)
            self.assertIn('default_commission_percent', res.data['company'])
            slugs = {p['slug'] for p in res.data['pages']}
            self.assertTrue({'terms', 'privacy', 'seller-policy', 'about', 'support'}.issubset(slugs))

    # 8. User Reviews for Dealers & Workshops + Seller Replies
    def test_user_can_review_dealer_and_dealer_can_reply(self):
        user_c = self._auth_client('user@partzzo.com', 'User@12345')
        dealer_c = self._auth_client('dealer@partzzo.com', 'Dealer@12345')
        prod = Product.objects.get(sku='BSH-BP-HC18')
        seller_id = prod.seller_id

        # Cannot review dealer before a delivered order
        pre = user_c.post('/api/v1/seller-reviews', {'seller': seller_id, 'rating': 5, 'comment': 'Great dealer'}, format='json')
        self.assertEqual(pre.status_code, 403)

        # Place & deliver order
        user_c.post('/api/v1/cart/items', {'product_id': prod.id, 'quantity': 1}, format='json')
        address = Address.objects.filter(user__email='user@partzzo.com').first()
        order_res = user_c.post('/api/v1/orders/checkout', {'address_id': address.id, 'payment_method': 'cod'}, format='json')
        so_id = order_res.data['seller_orders'][0]['id']
        for st in ('processing', 'shipped', 'delivered'):
            dealer_c.patch(f'/api/v1/seller/orders/{so_id}/status', {'status': st}, format='json')

        # Now user reviews the dealer directly
        rev = user_c.post('/api/v1/seller-reviews', {
            'seller': seller_id, 'rating': 5, 'title': 'Fast Dispatch', 'comment': 'Genuine parts and great packaging.',
        }, format='json')
        self.assertEqual(rev.status_code, 201, rev.data)
        rev_id = rev.data['id']

        # Dealer views own reviews and posts a reply
        own = dealer_c.get('/api/v1/seller/reviews')
        self.assertEqual(own.status_code, 200)
        self.assertEqual(len(own.data['seller_reviews']), 1)

        rep = dealer_c.post(f'/api/v1/seller/reviews/seller/{rev_id}/reply', {'reply': 'Thank you for your trust!'}, format='json')
        self.assertEqual(rep.status_code, 200)
        self.assertEqual(rep.data['seller_reply'], 'Thank you for your trust!')

        # Public seller reviews endpoint shows the review & reply
        pub = user_c.get(f'/api/v1/sellers/{seller_id}/reviews')
        self.assertEqual(pub.status_code, 200)
        self.assertEqual(pub.data['seller_reviews'][0]['seller_reply'], 'Thank you for your trust!')

    # 9. Workshop Service Appointments, Slot Capacity & Open/Closed Status
    def test_workshop_appointment_slots_capacity_and_open_status(self):
        from datetime import timedelta
        from django.utils import timezone
        from sellers.models import SellerProfile

        user_c = self._auth_client('user@partzzo.com', 'User@12345')
        workshop_c = self._auth_client('workshop@partzzo.com', 'Workshop@12345')
        workshop = SellerProfile.objects.get(seller_type='workshop')

        # Find next non-Sunday date
        target = timezone.localdate() + timedelta(days=1)
        if target.weekday() == 6:
            target += timedelta(days=1)

        # Workshop sets max 1 booking per slot and toggles closed -> open
        s1 = workshop_c.patch('/api/v1/workshop/booking-settings', {
            'max_bookings_per_slot': 1,
            'is_open_now': False,
        }, format='json')
        self.assertEqual(s1.status_code, 200)
        self.assertFalse(s1.data['open_status']['is_open'])

        s2 = workshop_c.patch('/api/v1/workshop/booking-settings', {'is_open_now': True}, format='json')
        self.assertEqual(s2.status_code, 200)

        # Fetch slots
        slots_res = user_c.get(f'/api/v1/workshops/{workshop.id}/slots?date={target.isoformat()}')
        self.assertEqual(slots_res.status_code, 200)
        self.assertGreater(len(slots_res.data['slots']), 0)
        first_slot = slots_res.data['slots'][0]['start_time']

        # Book first slot
        book1 = user_c.post('/api/v1/appointments', {
            'workshop': workshop.id,
            'appointment_date': target.isoformat(),
            'start_time': first_slot,
            'service_type': 'General Service',
            'vehicle_make': 'Honda',
            'vehicle_model': 'City',
            'vehicle_year': 2018,
            'vehicle_registration': 'KA01AB1234',
        }, format='json')
        self.assertEqual(book1.status_code, 201, book1.data)
        appt_id = book1.data['id']

        # Second booking for same full slot is rejected (capacity=1)
        book2 = user_c.post('/api/v1/appointments', {
            'workshop': workshop.id,
            'appointment_date': target.isoformat(),
            'start_time': first_slot,
            'service_type': 'Brake & Clutch Service',
            'vehicle_make': 'Maruti',
            'vehicle_model': 'Swift',
        }, format='json')
        self.assertEqual(book2.status_code, 400)

        # Workshop confirms appointment
        conf = workshop_c.patch(f'/api/v1/workshop/appointments/{appt_id}/status', {
            'status': 'confirmed', 'workshop_notes': 'Bay 1 reserved.',
        }, format='json')
        self.assertEqual(conf.status_code, 200)
        self.assertEqual(conf.data['status'], 'confirmed')

        # Customer cancels -> slot becomes available again
        canc = user_c.post(f'/api/v1/appointments/{appt_id}/cancel', {'reason': 'Rescheduling'}, format='json')
        self.assertEqual(canc.status_code, 200)
        slots_after = user_c.get(f'/api/v1/workshops/{workshop.id}/slots?date={target.isoformat()}')
        self.assertTrue(slots_after.data['slots'][0]['available'])
