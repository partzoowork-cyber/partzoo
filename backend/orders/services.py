import uuid
from collections import defaultdict
from decimal import Decimal
from django.db import transaction
from rest_framework.exceptions import ValidationError

from accounts.models import Address
from catalog.models import Product
from cms.models import PlatformSetting
from notifications.services import notify_user
from reports.services import log_audit

from .models import (
    Cart,
    Coupon,
    Order,
    OrderItem,
    OrderStatusHistory,
    Payment,
    Refund,
    SellerOrder,
)


def calculate_cart_summary(user, coupon_code: str | None = None) -> dict:
    """Backend-authoritative cart pricing, multi-seller grouping, taxes, delivery, and discount."""
    cart, _ = Cart.objects.get_or_create(user=user)
    items = list(cart.items.select_related('product__seller', 'product__brand', 'product__category').all())
    settings_obj = PlatformSetting.get_solo()

    seller_groups = defaultdict(list)
    subtotal = Decimal('0.00')
    issues = []

    for ci in items:
        prod = ci.product
        if not prod.is_active or prod.approval_status != Product.ApprovalStatus.APPROVED:
            issues.append(f'{prod.name} is no longer available.')
        if prod.stock_quantity < ci.quantity:
            issues.append(f'Insufficient stock for {prod.name} (available: {prod.stock_quantity}).')
        line_total = (prod.effective_price * ci.quantity).quantize(Decimal('0.01'))
        subtotal += line_total
        seller_groups[prod.seller].append((ci, line_total))

    coupon = None
    discount_total = Decimal('0.00')
    coupon_error = None
    if coupon_code:
        try:
            c = Coupon.objects.get(code=coupon_code.strip().upper())
            ok, msg = c.is_valid_now(subtotal)
            if ok:
                coupon = c
                discount_total = c.calculate_discount(subtotal)
            else:
                coupon_error = msg
        except Coupon.DoesNotExist:
            coupon_error = 'Invalid coupon code.'

    tax_rate = settings_obj.tax_rate_percent / Decimal('100.00')
    delivery_total = Decimal('0.00')
    tax_total = Decimal('0.00')
    grouped_output = []

    for seller, group_items in seller_groups.items():
        s_subtotal = sum((lt for _, lt in group_items), Decimal('0.00'))
        s_delivery = Decimal('0.00') if s_subtotal >= seller.free_delivery_threshold else seller.delivery_fee
        s_tax = (s_subtotal * tax_rate).quantize(Decimal('0.01'))
        delivery_total += s_delivery
        tax_total += s_tax
        grouped_output.append({
            'seller_id': seller.id,
            'seller_name': seller.business_name,
            'seller_type': seller.seller_type,
            'subtotal': float(s_subtotal),
            'delivery_fee': float(s_delivery),
            'tax_amount': float(s_tax),
            'items': [
                {
                    'cart_item_id': ci.id,
                    'product_id': ci.product_id,
                    'name': ci.product.name,
                    'sku': ci.product.sku,
                    'unit_price': float(ci.product.effective_price),
                    'original_price': float(ci.product.price),
                    'discount_percent': float(ci.product.discount_percent),
                    'quantity': ci.quantity,
                    'available_stock': ci.product.stock_quantity,
                    'line_total': float(lt),
                }
                for ci, lt in group_items
            ],
        })

    service_charge = settings_obj.service_charge_flat if items else Decimal('0.00')
    grand_total = max(Decimal('0.00'), subtotal - discount_total + delivery_total + tax_total + service_charge).quantize(Decimal('0.01'))

    return {
        'items_count': sum(ci.quantity for ci in items),
        'seller_groups': grouped_output,
        'subtotal': float(subtotal),
        'discount_total': float(discount_total),
        'delivery_total': float(delivery_total),
        'tax_total': float(tax_total),
        'service_charge': float(service_charge),
        'grand_total': float(grand_total),
        'currency_symbol': settings_obj.currency_symbol,
        'enabled_payment_methods': settings_obj.enabled_payment_methods,
        'applied_coupon': coupon.code if coupon else None,
        'coupon_error': coupon_error,
        'issues': issues,
        '_coupon_obj': coupon,
    }


@transaction.atomic
def execute_checkout(user, address_id=None, new_address: dict | None = None, payment_method='cod', coupon_code=None, notes='', request=None) -> Order:
    """Atomic multi-seller checkout with row-level stock locking and backend price calculation."""
    settings_obj = PlatformSetting.get_solo()
    if payment_method not in settings_obj.enabled_payment_methods:
        raise ValidationError({'payment_method': f'Payment method "{payment_method}" is not enabled.'})

    if address_id:
        try:
            addr = Address.objects.get(id=address_id, user=user)
            addr_snapshot = addr.to_snapshot()
        except Address.DoesNotExist:
            raise ValidationError({'address_id': 'Selected delivery address not found.'})
    elif new_address:
        required = ('recipient_name', 'phone', 'line1', 'city', 'state', 'postal_code')
        missing = [f for f in required if not str(new_address.get(f, '')).strip()]
        if missing:
            raise ValidationError({'new_address': f'Missing fields: {", ".join(missing)}'})
        addr_snapshot = {k: str(new_address.get(k, '')).strip() for k in ('label', *required, 'line2', 'country')}
        addr_snapshot.setdefault('country', 'India')
    else:
        raise ValidationError({'address': 'Please select a saved address or provide a new delivery address.'})

    cart, _ = Cart.objects.get_or_create(user=user)
    cart_items = list(cart.items.select_related('product__seller').all())
    if not cart_items:
        raise ValidationError({'cart': 'Your cart is empty.'})

    # Lock all product rows in deterministic ID order to prevent deadlocks & race conditions
    product_ids = sorted({ci.product_id for ci in cart_items})
    locked_products = {
        p.id: p
        for p in Product.objects.select_for_update().select_related('seller__user').filter(id__in=product_ids)
    }

    seller_buckets = defaultdict(list)
    subtotal = Decimal('0.00')

    for ci in cart_items:
        prod = locked_products.get(ci.product_id)
        if not prod or not prod.is_active or prod.approval_status != Product.ApprovalStatus.APPROVED:
            raise ValidationError({'cart': f'"{ci.product.name}" is no longer available for purchase.'})
        if prod.seller.verification_status != 'approved':
            raise ValidationError({'cart': f'Seller for "{prod.name}" is currently unavailable.'})
        if user.role == 'workshop' and (prod.seller.seller_type != 'dealer' or prod.seller.user_id == user.id):
            raise ValidationError({'cart': f'Workshops can only purchase parts from verified Dealers ("{prod.name}" is not a Dealer listing).'})
        if prod.stock_quantity < ci.quantity:
            raise ValidationError({'stock': f'Insufficient stock for "{prod.name}". Only {prod.stock_quantity} left.'})
        line_total = (prod.effective_price * ci.quantity).quantize(Decimal('0.01'))
        subtotal += line_total
        seller_buckets[prod.seller].append((prod, ci.quantity, line_total))

    coupon = None
    discount_total = Decimal('0.00')
    if coupon_code:
        try:
            coupon = Coupon.objects.select_for_update().get(code=coupon_code.strip().upper())
        except Coupon.DoesNotExist:
            raise ValidationError({'coupon_code': 'Invalid coupon code.'})
        ok, msg = coupon.is_valid_now(subtotal)
        if not ok:
            raise ValidationError({'coupon_code': msg})
        discount_total = coupon.calculate_discount(subtotal)
        coupon.used_count += 1
        coupon.save(update_fields=['used_count'])

    tax_rate = settings_obj.tax_rate_percent / Decimal('100.00')
    commission_rate = settings_obj.default_commission_percent
    service_charge = settings_obj.service_charge_flat

    initial_order_status = (
        SellerOrder.Status.CONFIRMED if payment_method == 'cod' else SellerOrder.Status.CONFIRMED
    )
    payment_status = (
        Order.PaymentStatus.PENDING if payment_method == 'cod' else Order.PaymentStatus.PAID
    )

    order = Order.objects.create(
        user=user,
        shipping_address_snapshot=addr_snapshot,
        coupon=coupon,
        subtotal=subtotal,
        discount_total=discount_total,
        service_charge=service_charge,
        payment_method=payment_method,
        payment_status=payment_status,
        overall_status=initial_order_status,
        notes=notes,
    )

    delivery_total = Decimal('0.00')
    tax_total = Decimal('0.00')

    for seller, items_list in seller_buckets.items():
        s_subtotal = sum((lt for _, _, lt in items_list), Decimal('0.00'))
        s_delivery = Decimal('0.00') if s_subtotal >= seller.free_delivery_threshold else seller.delivery_fee
        s_tax = (s_subtotal * tax_rate).quantize(Decimal('0.01'))
        s_commission = (s_subtotal * commission_rate / Decimal('100.00')).quantize(Decimal('0.01'))
        s_payout = (s_subtotal - s_commission).quantize(Decimal('0.01'))

        delivery_total += s_delivery
        tax_total += s_tax

        so = SellerOrder.objects.create(
            order=order,
            seller=seller,
            subtotal=s_subtotal,
            delivery_fee=s_delivery,
            tax_amount=s_tax,
            commission_rate=commission_rate,
            commission_amount=s_commission,
            seller_payout=s_payout,
            status=initial_order_status,
        )
        OrderStatusHistory.objects.create(
            seller_order=so,
            from_status='',
            to_status=initial_order_status,
            changed_by=user,
            note='Order placed by customer.',
        )

        for prod, qty, lt in items_list:
            OrderItem.objects.create(
                seller_order=so,
                product=prod,
                product_name_snapshot=prod.name,
                sku_snapshot=prod.sku,
                unit_price=prod.effective_price,
                discount_percent=prod.discount_percent,
                quantity=qty,
                line_total=lt,
            )
            prod.stock_quantity -= qty
            prod.save(update_fields=['stock_quantity', 'updated_at'])
            if prod.is_low_stock:
                notify_user(
                    seller.user,
                    'Low Stock Alert',
                    f'{prod.name} (SKU: {prod.sku}) is down to {prod.stock_quantity} units.',
                    'stock',
                    {'product_id': prod.id},
                )

        notify_user(
            seller.user,
            f'New Order {so.sub_order_number}',
            f'You received a new order worth {settings_obj.currency_symbol}{s_subtotal} from {user.name}.',
            'order',
            {'seller_order_id': so.id},
        )

    grand_total = max(Decimal('0.00'), subtotal - discount_total + delivery_total + tax_total + service_charge).quantize(Decimal('0.01'))
    order.delivery_total = delivery_total
    order.tax_total = tax_total
    order.grand_total = grand_total
    order.save(update_fields=['delivery_total', 'tax_total', 'grand_total'])

    Payment.objects.create(
        order=order,
        provider='cod' if payment_method == 'cod' else 'simulated_gateway',
        method=payment_method,
        transaction_id=f'TXN-{uuid.uuid4().hex[:12].upper()}',
        amount=grand_total,
        currency=settings_obj.currency_code,
        status='pending' if payment_method == 'cod' else 'captured',
    )

    cart.items.all().delete()
    notify_user(
        user,
        f'Order Confirmed: {order.order_number}',
        f'Your order total of {settings_obj.currency_symbol}{grand_total} has been placed.',
        'order',
        {'order_id': order.id},
    )
    log_audit(user, 'order_placed', 'Order', order.id, {'order_number': order.order_number, 'grand_total': float(grand_total)}, request)
    return order


@transaction.atomic
def _restore_seller_order_stock(seller_order: SellerOrder):
    if seller_order.stock_restored:
        return
    for item in seller_order.items.select_related('product').all():
        prod = Product.objects.select_for_update().get(pk=item.product_id)
        prod.stock_quantity += item.quantity
        prod.save(update_fields=['stock_quantity', 'updated_at'])
    seller_order.stock_restored = True
    seller_order.save(update_fields=['stock_restored'])


@transaction.atomic
def transition_seller_order_status(seller_order: SellerOrder, new_status: str, actor, tracking_number='', carrier='', note='', is_admin=False, request=None) -> SellerOrder:
    current = seller_order.status
    if new_status not in SellerOrder.Status.values:
        raise ValidationError({'status': f'Invalid status "{new_status}".'})

    if not is_admin:
        allowed = SellerOrder.ALLOWED_SELLER_TRANSITIONS.get(current, [])
        if new_status not in allowed:
            raise ValidationError(
                {'status': f'Cannot transition order from "{current}" to "{new_status}". Allowed: {allowed}'}
            )

    seller_order.status = new_status
    if tracking_number:
        seller_order.tracking_number = tracking_number
    if carrier:
        seller_order.carrier = carrier
    if new_status == SellerOrder.Status.CANCELLED:
        seller_order.cancel_reason = note
        _restore_seller_order_stock(seller_order)
    seller_order.save()

    OrderStatusHistory.objects.create(
        seller_order=seller_order,
        from_status=current,
        to_status=new_status,
        changed_by=actor,
        note=note,
    )
    seller_order.order.refresh_overall_status()

    notify_user(
        seller_order.order.user,
        f'Order {seller_order.sub_order_number} {new_status.replace("_", " ").title()}',
        note or f'Your items from {seller_order.seller.business_name} are now {new_status}.',
        'order',
        {'order_id': seller_order.order_id, 'seller_order_id': seller_order.id},
    )
    log_audit(
        actor,
        'seller_order_status_change',
        'SellerOrder',
        seller_order.id,
        {'from': current, 'to': new_status, 'note': note},
        request,
    )
    return seller_order


@transaction.atomic
def cancel_customer_order(order: Order, user, reason='', request=None) -> Order:
    cancellable = {SellerOrder.Status.PENDING_PAYMENT, SellerOrder.Status.CONFIRMED}
    seller_orders = list(order.seller_orders.select_related('seller__user').all())
    if not seller_orders or any(so.status not in cancellable for so in seller_orders):
        raise ValidationError({'order': 'This order can no longer be cancelled because fulfillment has already started.'})

    for so in seller_orders:
        prev = so.status
        so.status = SellerOrder.Status.CANCELLED
        so.cancel_reason = reason or 'Cancelled by customer'
        so.save(update_fields=['status', 'cancel_reason', 'updated_at'])
        _restore_seller_order_stock(so)
        OrderStatusHistory.objects.create(
            seller_order=so,
            from_status=prev,
            to_status=SellerOrder.Status.CANCELLED,
            changed_by=user,
            note=so.cancel_reason,
        )
        notify_user(
            so.seller.user,
            f'Order {so.sub_order_number} Cancelled',
            f'Customer cancelled order {so.sub_order_number}. Stock has been restored.',
            'order',
            {'seller_order_id': so.id},
        )
    order.refresh_overall_status()
    log_audit(user, 'customer_cancel_order', 'Order', order.id, {'reason': reason}, request)
    return order


@transaction.atomic
def process_admin_refund(order: Order, seller_order: SellerOrder | None, amount: Decimal, reason: str, restore_stock: bool, admin_user, request=None) -> Refund:
    refund = Refund.objects.create(
        order=order,
        seller_order=seller_order,
        amount=amount,
        reason=reason,
        restore_stock=restore_stock,
        status=Refund.Status.PROCESSED,
        processed_by=admin_user,
    )
    if seller_order:
        prev = seller_order.status
        seller_order.status = SellerOrder.Status.REFUNDED
        seller_order.save(update_fields=['status', 'updated_at'])
        if restore_stock:
            _restore_seller_order_stock(seller_order)
        OrderStatusHistory.objects.create(
            seller_order=seller_order,
            from_status=prev,
            to_status=SellerOrder.Status.REFUNDED,
            changed_by=admin_user,
            note=f'Refund processed: {reason}',
        )
    order.payment_status = (
        Order.PaymentStatus.REFUNDED if amount >= order.grand_total else Order.PaymentStatus.PARTIALLY_REFUNDED
    )
    order.save(update_fields=['payment_status', 'updated_at'])
    order.refresh_overall_status()
    notify_user(order.user, f'Refund Processed for {order.order_number}', f'Amount {amount} refunded. Reason: {reason}', 'order', {'order_id': order.id})
    log_audit(admin_user, 'admin_refund', 'Order', order.id, {'amount': float(amount), 'reason': reason}, request)
    return refund
