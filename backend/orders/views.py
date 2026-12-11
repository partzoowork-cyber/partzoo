from decimal import Decimal
from rest_framework import generics, status, viewsets
from rest_framework.decorators import api_view, permission_classes
from rest_framework.response import Response

from catalog.models import Product
from core.permissions import CanPurchaseParts, IsActiveAdmin, IsVerifiedSeller

from .models import Cart, CartItem, Coupon, Dispute, Order, SellerOrder
from .serializers import (
    CouponSerializer,
    DisputeSerializer,
    OrderSerializer,
    RefundSerializer,
    SellerOrderSerializer,
)
from .services import (
    calculate_cart_summary,
    cancel_customer_order,
    execute_checkout,
    process_admin_refund,
    transition_seller_order_status,
)


# ---- Customer Cart ----

@api_view(['GET'])
@permission_classes([CanPurchaseParts])
def get_cart(request):
    coupon_code = request.query_params.get('coupon_code')
    summary = calculate_cart_summary(request.user, coupon_code)
    summary.pop('_coupon_obj', None)
    return Response(summary)


@api_view(['POST'])
@permission_classes([CanPurchaseParts])
def add_cart_item(request):
    product_id = request.data.get('product_id')
    quantity = int(request.data.get('quantity', 1))
    if quantity < 1:
        return Response({'detail': 'Quantity must be at least 1.'}, status=status.HTTP_400_BAD_REQUEST)
    try:
        product = Product.objects.select_related('seller').get(
            id=product_id,
            is_active=True,
            approval_status=Product.ApprovalStatus.APPROVED,
            seller__verification_status='approved',
        )
    except Product.DoesNotExist:
        return Response({'detail': 'Product not found or unavailable.'}, status=status.HTTP_404_NOT_FOUND)

    if request.user.role == 'workshop':
        if product.seller.seller_type != 'dealer' or product.seller.user_id == request.user.id:
            return Response(
                {'detail': 'Workshops can only purchase spare parts listed by verified Dealers.'},
                status=status.HTTP_403_FORBIDDEN,
            )

    cart, _ = Cart.objects.get_or_create(user=request.user)
    existing = CartItem.objects.filter(cart=cart, product=product).first()
    new_qty = (existing.quantity + quantity) if existing else quantity
    if new_qty > product.stock_quantity:
        return Response(
            {'detail': f'Only {product.stock_quantity} units available in stock.'},
            status=status.HTTP_400_BAD_REQUEST,
        )
    if existing:
        existing.quantity = new_qty
        existing.save(update_fields=['quantity'])
    else:
        CartItem.objects.create(cart=cart, product=product, quantity=new_qty)
    summary = calculate_cart_summary(request.user)
    summary.pop('_coupon_obj', None)
    return Response(summary, status=status.HTTP_200_OK)


@api_view(['PATCH', 'DELETE'])
@permission_classes([CanPurchaseParts])
def manage_cart_item(request, item_id):
    try:
        item = CartItem.objects.select_related('product').get(id=item_id, cart__user=request.user)
    except CartItem.DoesNotExist:
        return Response({'detail': 'Cart item not found.'}, status=status.HTTP_404_NOT_FOUND)

    if request.method == 'DELETE':
        item.delete()
    else:
        qty = int(request.data.get('quantity', 1))
        if qty <= 0:
            item.delete()
        else:
            if qty > item.product.stock_quantity:
                return Response(
                    {'detail': f'Only {item.product.stock_quantity} units available.'},
                    status=status.HTTP_400_BAD_REQUEST,
                )
            item.quantity = qty
            item.save()

    summary = calculate_cart_summary(request.user)
    summary.pop('_coupon_obj', None)
    return Response(summary)


@api_view(['POST'])
@permission_classes([CanPurchaseParts])
def checkout(request):
    order = execute_checkout(
        user=request.user,
        address_id=request.data.get('address_id'),
        new_address=request.data.get('new_address'),
        payment_method=request.data.get('payment_method', 'cod'),
        coupon_code=request.data.get('coupon_code'),
        notes=request.data.get('notes', ''),
        request=request,
    )
    return Response(OrderSerializer(order).data, status=status.HTTP_201_CREATED)


# ---- Customer Orders & Disputes ----

class CustomerOrderListView(generics.ListAPIView):
    permission_classes = [CanPurchaseParts]
    serializer_class = OrderSerializer

    def get_queryset(self):
        return (
            Order.objects.filter(user=self.request.user)
            .prefetch_related('seller_orders__items', 'seller_orders__status_history', 'payments', 'refunds')
        )


class CustomerOrderDetailView(generics.RetrieveAPIView):
    permission_classes = [CanPurchaseParts]
    serializer_class = OrderSerializer

    def get_queryset(self):
        return (
            Order.objects.filter(user=self.request.user)
            .prefetch_related('seller_orders__items', 'seller_orders__status_history', 'payments', 'refunds')
        )


@api_view(['POST'])
@permission_classes([CanPurchaseParts])
def customer_cancel_order(request, order_id):
    try:
        order = Order.objects.get(id=order_id, user=request.user)
    except Order.DoesNotExist:
        return Response({'detail': 'Order not found.'}, status=status.HTTP_404_NOT_FOUND)
    order = cancel_customer_order(order, request.user, request.data.get('reason', ''), request)
    return Response(OrderSerializer(order).data)


@api_view(['POST'])
@permission_classes([CanPurchaseParts])
def customer_create_dispute(request, order_id):
    try:
        order = Order.objects.get(id=order_id, user=request.user)
    except Order.DoesNotExist:
        return Response({'detail': 'Order not found.'}, status=status.HTTP_404_NOT_FOUND)
    serializer = DisputeSerializer(data={
        'order': order.id,
        'seller_order': request.data.get('seller_order'),
        'subject': request.data.get('subject', ''),
        'description': request.data.get('description', ''),
    })
    serializer.is_valid(raise_exception=True)
    serializer.save(raised_by=request.user)
    return Response(serializer.data, status=status.HTTP_201_CREATED)


# ---- Seller (Dealer & Workshop) Orders ----

class SellerOrderListView(generics.ListAPIView):
    permission_classes = [IsVerifiedSeller]
    serializer_class = SellerOrderSerializer

    def get_queryset(self):
        qs = (
            SellerOrder.objects.filter(seller=self.request.user.seller_profile)
            .select_related('order__user', 'seller')
            .prefetch_related('items', 'status_history')
        )
        st = self.request.query_params.get('status')
        if st and st != 'all':
            qs = qs.filter(status=st)
        return qs


class SellerOrderDetailView(generics.RetrieveAPIView):
    permission_classes = [IsVerifiedSeller]
    serializer_class = SellerOrderSerializer

    def get_queryset(self):
        return (
            SellerOrder.objects.filter(seller=self.request.user.seller_profile)
            .select_related('order__user', 'seller')
            .prefetch_related('items', 'status_history')
        )


@api_view(['PATCH'])
@permission_classes([IsVerifiedSeller])
def seller_update_order_status(request, seller_order_id):
    try:
        so = SellerOrder.objects.select_related('order__user', 'seller').get(
            id=seller_order_id, seller=request.user.seller_profile
        )
    except SellerOrder.DoesNotExist:
        return Response({'detail': 'Order not found.'}, status=status.HTTP_404_NOT_FOUND)

    so = transition_seller_order_status(
        seller_order=so,
        new_status=request.data.get('status', ''),
        actor=request.user,
        tracking_number=request.data.get('tracking_number', ''),
        carrier=request.data.get('carrier', ''),
        note=request.data.get('note', ''),
        is_admin=False,
        request=request,
    )
    return Response(SellerOrderSerializer(so).data)


# ---- Admin Orders, Refunds, Disputes, Coupons ----

class AdminOrderListView(generics.ListAPIView):
    permission_classes = [IsActiveAdmin]
    serializer_class = OrderSerializer

    def get_queryset(self):
        qs = Order.objects.select_related('user').prefetch_related(
            'seller_orders__items', 'seller_orders__seller', 'payments', 'refunds'
        )
        st = self.request.query_params.get('status')
        if st and st != 'all':
            qs = qs.filter(overall_status=st)
        return qs


@api_view(['PATCH'])
@permission_classes([IsActiveAdmin])
def admin_update_seller_order_status(request, seller_order_id):
    try:
        so = SellerOrder.objects.select_related('order__user', 'seller').get(id=seller_order_id)
    except SellerOrder.DoesNotExist:
        return Response({'detail': 'Seller order not found.'}, status=status.HTTP_404_NOT_FOUND)

    so = transition_seller_order_status(
        seller_order=so,
        new_status=request.data.get('status', ''),
        actor=request.user,
        tracking_number=request.data.get('tracking_number', ''),
        carrier=request.data.get('carrier', ''),
        note=request.data.get('note', ''),
        is_admin=True,
        request=request,
    )
    return Response(SellerOrderSerializer(so).data)


@api_view(['POST'])
@permission_classes([IsActiveAdmin])
def admin_refund_order(request, order_id):
    try:
        order = Order.objects.get(id=order_id)
    except Order.DoesNotExist:
        return Response({'detail': 'Order not found.'}, status=status.HTTP_404_NOT_FOUND)

    seller_order = None
    so_id = request.data.get('seller_order_id')
    if so_id:
        seller_order = SellerOrder.objects.filter(id=so_id, order=order).first()
    amount = Decimal(str(request.data.get('amount', order.grand_total)))
    reason = request.data.get('reason', 'Admin initiated refund')
    restore_stock = bool(request.data.get('restore_stock', True))

    refund = process_admin_refund(order, seller_order, amount, reason, restore_stock, request.user, request)
    return Response(RefundSerializer(refund).data, status=status.HTTP_201_CREATED)


class AdminDisputeViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = DisputeSerializer
    queryset = Dispute.objects.select_related('order', 'raised_by').all().order_by('-created_at')

    def perform_update(self, serializer):
        serializer.save(resolved_by=self.request.user)


class AdminCouponViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = CouponSerializer
    queryset = Coupon.objects.all().order_by('-created_at')
