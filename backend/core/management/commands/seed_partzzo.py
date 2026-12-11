from decimal import Decimal
from django.core.management.base import BaseCommand
from django.utils import timezone

from accounts.models import Address, User
from catalog.models import Brand, Category, Product, ProductCompatibility
from cms.models import Announcement, Banner, CMSPage, FAQ, PlatformSetting, PublishStatus
from notifications.models import NotificationTemplate
from orders.models import Coupon
from sellers.models import SellerProfile
from vehicles.models import VehicleMake, VehicleModel


class Command(BaseCommand):
    help = 'Seed Partzzo database with sample development accounts, catalog, vehicles, coupons, and CMS content.'

    def handle(self, *args, **options):
        self.stdout.write('Seeding Partzzo development data...')

        # 1. Platform Settings
        PlatformSetting.get_solo()

        # 2. Sample Accounts (all 4 roles)
        admin_user, _ = User.objects.get_or_create(
            email='admin@partzzo.com',
            defaults={
                'name': 'Partzzo Admin',
                'phone_number': '+919000000001',
                'role': User.Role.ADMIN,
                'status': User.Status.ACTIVE,
                'is_active': True,
                'is_staff': True,
                'is_superuser': True,
            },
        )
        admin_user.set_password('Admin@12345')
        admin_user.save()

        dealer_user, _ = User.objects.get_or_create(
            email='dealer@partzzo.com',
            defaults={
                'name': 'Rajesh Sharma',
                'phone_number': '+919000000002',
                'role': User.Role.DEALER,
                'business_name': 'Apex Auto Spares',
                'status': User.Status.ACTIVE,
                'is_active': True,
            },
        )
        dealer_user.set_password('Dealer@12345')
        dealer_user.save()

        workshop_user, _ = User.objects.get_or_create(
            email='workshop@partzzo.com',
            defaults={
                'name': 'Vikram Nair',
                'phone_number': '+919000000003',
                'role': User.Role.WORKSHOP,
                'business_name': 'Precision Motors Workshop',
                'status': User.Status.ACTIVE,
                'is_active': True,
            },
        )
        workshop_user.set_password('Workshop@12345')
        workshop_user.save()

        customer_user, _ = User.objects.get_or_create(
            email='user@partzzo.com',
            defaults={
                'name': 'Ananya Verma',
                'phone_number': '+919000000004',
                'role': User.Role.USER,
                'status': User.Status.ACTIVE,
                'is_active': True,
            },
        )
        customer_user.set_password('User@12345')
        customer_user.save()

        pending_dealer, _ = User.objects.get_or_create(
            email='pending.dealer@partzzo.com',
            defaults={
                'name': 'Karan Mehta',
                'phone_number': '+919000000005',
                'role': User.Role.DEALER,
                'business_name': 'Metro Spares Hub',
                'status': User.Status.PENDING_ADMIN,
                'is_active': False,
            },
        )
        pending_dealer.set_password('Dealer@12345')
        pending_dealer.save()

        # Customer default address
        Address.objects.get_or_create(
            user=customer_user,
            label='Home',
            defaults={
                'recipient_name': 'Ananya Verma',
                'phone': '+919000000004',
                'line1': '42 MG Road, Indiranagar',
                'city': 'Bengaluru',
                'state': 'Karnataka',
                'postal_code': '560038',
                'country': 'India',
                'is_default': True,
            },
        )

        # 3. Seller Profiles
        dealer_profile, _ = SellerProfile.objects.get_or_create(
            user=dealer_user,
            defaults={
                'seller_type': SellerProfile.SellerType.DEALER,
                'business_name': 'Apex Auto Spares',
                'description': 'Authorized multi-brand OEM & aftermarket spare-parts distributor.',
                'address': '18 JC Road, Auto Market',
                'city': 'Bengaluru',
                'state': 'Karnataka',
                'postal_code': '560002',
                'contact_phone': '+919000000002',
                'contact_email': 'dealer@partzzo.com',
                'business_hours': {'mon_sat': '09:30 - 19:30', 'sun': 'Closed'},
                'delivery_info': 'Same-day dispatch in Bengaluru, 2-4 days pan-India',
                'delivery_fee': Decimal('79.00'),
                'free_delivery_threshold': Decimal('2000.00'),
                'gst_or_tax_id': '29AABCA1234F1Z5',
                'verification_status': SellerProfile.VerificationStatus.APPROVED,
                'verified_by': admin_user,
                'verified_at': timezone.now(),
                'is_featured': True,
            },
        )

        workshop_profile, _ = SellerProfile.objects.get_or_create(
            user=workshop_user,
            defaults={
                'seller_type': SellerProfile.SellerType.WORKSHOP,
                'business_name': 'Precision Motors Workshop',
                'description': 'Certified multi-brand workshop selling inspected OEM & performance parts.',
                'address': '77 HSR Layout Sector 2',
                'city': 'Bengaluru',
                'state': 'Karnataka',
                'postal_code': '560102',
                'contact_phone': '+919000000003',
                'contact_email': 'workshop@partzzo.com',
                'business_hours': {'mon_sun': '08:30 - 20:00'},
                'delivery_info': 'Express courier delivery in 1-3 business days',
                'delivery_fee': Decimal('99.00'),
                'free_delivery_threshold': Decimal('2500.00'),
                'gst_or_tax_id': '29AABCP5678G1Z2',
                'verification_status': SellerProfile.VerificationStatus.APPROVED,
                'verified_by': admin_user,
                'verified_at': timezone.now(),
                'is_featured': True,
            },
        )

        SellerProfile.objects.get_or_create(
            user=pending_dealer,
            defaults={
                'seller_type': SellerProfile.SellerType.DEALER,
                'business_name': 'Metro Spares Hub',
                'city': 'Mumbai',
                'state': 'Maharashtra',
                'contact_phone': '+919000000005',
                'contact_email': 'pending.dealer@partzzo.com',
                'verification_status': SellerProfile.VerificationStatus.PENDING,
            },
        )

        # 4. Vehicles
        makes_data = {
            'Honda': [('City', 'Sedan', 2014, 2025), ('Civic', 'Sedan', 2016, 2024)],
            'Maruti Suzuki': [('Swift', 'Hatchback', 2012, 2025), ('Baleno', 'Hatchback', 2015, 2025)],
            'Hyundai': [('i20', 'Hatchback', 2014, 2025), ('Creta', 'SUV', 2015, 2025)],
            'Tata': [('Nexon', 'SUV', 2017, 2025)],
            'Toyota': [('Fortuner', 'SUV', 2016, 2025)],
        }
        v_models = {}
        for make_name, models_list in makes_data.items():
            mk, _ = VehicleMake.objects.get_or_create(name=make_name)
            for m_name, body, y1, y2 in models_list:
                vm, _ = VehicleModel.objects.get_or_create(
                    make=mk, name=m_name, defaults={'body_type': body, 'year_from': y1, 'year_to': y2}
                )
                v_models[f'{make_name} {m_name}'] = (mk, vm)

        # 5. Categories & Brands
        cats = {}
        for idx, (c_name, icon, feat) in enumerate([
            ('Braking System', 'album', True),
            ('Filters & Fluids', 'filter_alt', True),
            ('Engine Parts', 'settings', True),
            ('Suspension & Steering', 'compress', True),
            ('Electrical & Lighting', 'bolt', True),
            ('Clutch & Transmission', 'sync', False),
            ('Body & Wipers', 'directions_car', False),
        ]):
            cats[c_name], _ = Category.objects.get_or_create(
                name=c_name, defaults={'icon_name': icon, 'is_featured': feat, 'sort_order': idx}
            )

        brands = {}
        for b_name in ['Bosch', 'Brembo', 'Denso', 'Monroe', 'Valeo', 'NGK', 'Exide', 'Mann-Filter']:
            brands[b_name], _ = Brand.objects.get_or_create(name=b_name)

        # 6. Products + Compatibilities
        sample_products = [
            (dealer_profile, 'Braking System', 'Bosch', 'Bosch Front Ceramic Brake Pads Set', 'BSH-BP-HC18', 'OEM-grade low-dust ceramic front brake pads offering smooth stopping power and extended rotor life.', 'oem', Decimal('2450.00'), Decimal('10.00'), 24, True, [('Honda City', 2014, 2022)]),
            (workshop_profile, 'Braking System', 'Brembo', 'Brembo Front Brake Pads Premium', 'BRM-BP-HC18', 'High-friction Brembo front brake pads engineered for heat resistance and quiet braking.', 'aftermarket', Decimal('2890.00'), Decimal('5.00'), 14, True, [('Honda City', 2014, 2023)]),
            (dealer_profile, 'Filters & Fluids', 'Mann-Filter', 'Mann-Filter Engine Oil Filter', 'MNF-OF-SW20', 'Precision spin-on oil filter trapping 99% of fine engine contaminants.', 'oem', Decimal('480.00'), Decimal('0.00'), 60, True, [('Maruti Swift', 2012, 2025), ('Maruti Baleno', 2015, 2025)]),
            (workshop_profile, 'Engine Parts', 'NGK', 'NGK Iridium Spark Plugs (Set of 4)', 'NGK-SP-IR04', 'Laser iridium spark plugs for crisp ignition, fuel efficiency, and long service intervals.', 'oem', Decimal('1950.00'), Decimal('8.00'), 18, True, [('Honda City', 2014, 2024), ('Hyundai i20', 2014, 2024)]),
            (dealer_profile, 'Suspension & Steering', 'Monroe', 'Monroe Front Shock Absorber Strut', 'MNR-SA-CR19', 'Gas-charged front strut absorber designed for Indian road conditions.', 'aftermarket', Decimal('3650.00'), Decimal('12.00'), 4, True, [('Hyundai Creta', 2015, 2024)]),
            (workshop_profile, 'Clutch & Transmission', 'Valeo', 'Valeo Complete Clutch Kit', 'VLO-CK-NX21', 'Complete clutch cover, plate, and release bearing kit for smooth gear shifts.', 'oem', Decimal('6400.00'), Decimal('10.00'), 9, False, [('Tata Nexon', 2017, 2025)]),
            (dealer_profile, 'Electrical & Lighting', 'Denso', 'Denso High-Output Alternator 12V', 'DNS-AL-FT20', 'OEM replacement alternator with integrated voltage regulator.', 'oem', Decimal('11500.00'), Decimal('5.00'), 3, False, [('Toyota Fortuner', 2016, 2025)]),
            (workshop_profile, 'Body & Wipers', 'Bosch', 'Bosch AeroTwin Frameless Wiper Blades Pair', 'BSH-WB-2416', 'All-weather dual rubber frameless wiper blades with streak-free wipe.', 'new', Decimal('1150.00'), Decimal('15.00'), 42, True, [('Honda City', 2014, 2025), ('Hyundai i20', 2014, 2025), ('Maruti Swift', 2015, 2025)]),
        ]

        for seller, cat_n, br_n, name, sku, desc, cond, price, disc, stock, feat, compats in sample_products:
            prod, _ = Product.objects.get_or_create(
                seller=seller,
                sku=sku,
                defaults={
                    'category': cats[cat_n],
                    'brand': brands[br_n],
                    'name': name,
                    'description': desc,
                    'condition': cond,
                    'price': price,
                    'discount_percent': disc,
                    'stock_quantity': stock,
                    'is_featured': feat,
                    'approval_status': Product.ApprovalStatus.APPROVED,
                    'is_active': True,
                },
            )
            for vm_key, y1, y2 in compats:
                if vm_key in v_models:
                    mk, vm = v_models[vm_key]
                    ProductCompatibility.objects.get_or_create(
                        product=prod, vehicle_model=vm, year_from=y1, year_to=y2,
                        defaults={'vehicle_make': mk, 'is_verified': True},
                    )

        # 7. Coupons
        Coupon.objects.get_or_create(
            code='SAVE10',
            defaults={'description': '10% off on orders above ₹1,000', 'discount_type': 'percent', 'value': Decimal('10.00'), 'min_order_amount': Decimal('1000.00'), 'max_discount': Decimal('500.00')},
        )
        Coupon.objects.get_or_create(
            code='FLAT200',
            defaults={'description': 'Flat ₹200 off on orders above ₹1,500', 'discount_type': 'fixed', 'value': Decimal('200.00'), 'min_order_amount': Decimal('1500.00')},
        )

        # 8. CMS Content
        Banner.objects.get_or_create(
            title='Genuine OEM Spare Parts',
            defaults={'subtitle': 'Compare verified Dealers & Workshops across India', 'placement': 'home_hero', 'status': PublishStatus.PUBLISHED, 'sort_order': 1},
        )
        Banner.objects.get_or_create(
            title='Use Code SAVE10 on Braking & Filters',
            defaults={'subtitle': 'Save 10% up to ₹500 on orders above ₹1,000', 'placement': 'home_hero', 'status': PublishStatus.PUBLISHED, 'sort_order': 2},
        )
        Announcement.objects.get_or_create(
            title='AI Spare-Parts Search is Live!',
            defaults={'message': 'Try natural language queries like "front brake pads for 2018 Honda City under ₹3,000".', 'status': PublishStatus.PUBLISHED},
        )
        for slug, title, body in [
            ('terms', 'Terms & Conditions', 'By using Partzzo, all Users, Dealers, and Workshops agree to verified marketplace policies, accurate part descriptions, honest stock reporting, transparent fulfillment SLAs, and fair dispute resolution.'),
            ('privacy', 'Privacy Policy', 'Partzzo protects your personal, business KYC, vehicle, and payment data. AI queries never expose sensitive customer or seller PII.'),
            ('seller-policy', 'Dealer & Workshop Partner Terms', 'Verified Dealers and Workshops must maintain authentic spare-part listings, honor confirmed orders within stated dispatch timelines, keep inventory accurate, and comply with platform commission and refund policies. Workshops may also purchase genuine spare parts directly from verified Dealers.'),
            ('about', 'About Partzzo', 'Partzzo connects vehicle owners, certified workshops, and authorized spare-parts dealers on one trusted automotive marketplace.'),
            ('support', 'Help & Support', 'Need help with an order, KYC verification, or part fitment? Contact support@partzzo.local or raise a support ticket from your profile.'),
        ]:
            CMSPage.objects.get_or_create(slug=slug, defaults={'title': title, 'content': body, 'status': PublishStatus.PUBLISHED})

        for cat_q, q, a in [
            ('Orders', 'Can I order parts from multiple dealers in one checkout?', 'Yes! Partzzo automatically splits your checkout into seller-specific order groups while showing one clear summary.'),
            ('Compatibility', 'How do I know a spare part fits my car?', 'Look for the Verified Fitment badge on listings, or use the AI Vehicle Compatibility Assistant and verify before ordering.'),
            ('Sellers', 'How do Dealers and Workshops get verified?', 'Submit your business details and KYC documents during registration. Our Admin team reviews and activates verified sellers.'),
        ]:
            FAQ.objects.get_or_create(question=q, defaults={'category': cat_q, 'answer': a, 'status': PublishStatus.PUBLISHED})

        # 9. Notification Templates
        for key, name, subj, body in [
            ('order_confirmed', 'Order Confirmed', 'Order {order_number} Confirmed', 'Your order {order_number} has been confirmed.'),
            ('seller_approved', 'Seller Verified', 'Your Partzzo Seller Account is Approved', 'Welcome {business_name}! You can now publish spare parts.'),
            ('low_stock', 'Low Stock Alert', 'Low Stock: {product_name}', '{product_name} (SKU {sku}) has reached {stock_quantity} units.'),
        ]:
            NotificationTemplate.objects.get_or_create(key=key, defaults={'name': name, 'subject': subj, 'body_template': body})

        self.stdout.write(self.style.SUCCESS(
            'Seed complete! Sample accounts:\n'
            '  Admin:    admin@partzzo.com / Admin@12345\n'
            '  Dealer:   dealer@partzzo.com / Dealer@12345\n'
            '  Workshop: workshop@partzzo.com / Workshop@12345\n'
            '  User:     user@partzzo.com / User@12345\n'
            '  Pending:  pending.dealer@partzzo.com / Dealer@12345'
        ))
