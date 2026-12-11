from rest_framework import serializers
from .models import (
    Coupon,
    Dispute,
    Order,
    OrderItem,
    OrderStatusHistory,
    Payment,
    Refund,
    SellerOrder,
)


class CouponSerializer(serializers.ModelSerializer):
    class Meta:
        model = Coupon
        fields = [
            'id', 'code', 'description', 'discount_type', 'value',
            'min_order_amount', 'max_discount', 'usage_limit', 'used_count',
            'valid_from', 'valid_until', 'is_active', 'created_at',
        ]
        read_only_fields = ['id', 'used_count', 'created_at']


class OrderItemSerializer(serializers.ModelSerializer):
    class Meta:
        model = OrderItem
        fields = [
            'id', 'product', 'product_name_snapshot', 'sku_snapshot',
            'unit_price', 'discount_percent', 'quantity', 'line_total',
        ]


class OrderStatusHistorySerializer(serializers.ModelSerializer):
    changed_by_name = serializers.CharField(source='changed_by.name', read_only=True, default='')

    class Meta:
        model = OrderStatusHistory
        fields = ['id', 'from_status', 'to_status', 'changed_by_name', 'note', 'created_at']


class SellerOrderSerializer(serializers.ModelSerializer):
    seller_name = serializers.CharField(source='seller.business_name', read_only=True)
    seller_type = serializers.CharField(source='seller.seller_type', read_only=True)
    order_number = serializers.CharField(source='order.order_number', read_only=True)
    customer_name = serializers.CharField(source='order.user.name', read_only=True)
    customer_phone = serializers.CharField(source='order.user.phone_number', read_only=True)
    shipping_address = serializers.JSONField(source='order.shipping_address_snapshot', read_only=True)
    payment_method = serializers.CharField(source='order.payment_method', read_only=True)
    payment_status = serializers.CharField(source='order.payment_status', read_only=True)
    items = OrderItemSerializer(many=True, read_only=True)
    status_history = OrderStatusHistorySerializer(many=True, read_only=True)

    class Meta:
        model = SellerOrder
        fields = [
            'id', 'order_id', 'order_number', 'sub_order_number',
            'seller_id', 'seller_name', 'seller_type',
            'customer_name', 'customer_phone', 'shipping_address',
            'payment_method', 'payment_status',
            'subtotal', 'delivery_fee', 'tax_amount',
            'commission_rate', 'commission_amount', 'seller_payout',
            'status', 'tracking_number', 'carrier', 'cancel_reason',
            'items', 'status_history', 'created_at', 'updated_at',
        ]


class PaymentSerializer(serializers.ModelSerializer):
    class Meta:
        model = Payment
        fields = ['id', 'provider', 'method', 'transaction_id', 'amount', 'currency', 'status', 'created_at']


class RefundSerializer(serializers.ModelSerializer):
    class Meta:
        model = Refund
        fields = ['id', 'order', 'seller_order', 'amount', 'reason', 'restore_stock', 'status', 'created_at']


class OrderSerializer(serializers.ModelSerializer):
    customer_name = serializers.CharField(source='user.name', read_only=True)
    customer_email = serializers.EmailField(source='user.email', read_only=True)
    seller_orders = SellerOrderSerializer(many=True, read_only=True)
    payments = PaymentSerializer(many=True, read_only=True)
    refunds = RefundSerializer(many=True, read_only=True)

    class Meta:
        model = Order
        fields = [
            'id', 'order_number', 'customer_name', 'customer_email',
            'shipping_address_snapshot', 'subtotal', 'discount_total',
            'delivery_total', 'tax_total', 'service_charge', 'grand_total',
            'payment_method', 'payment_status', 'overall_status', 'notes',
            'seller_orders', 'payments', 'refunds', 'created_at', 'updated_at',
        ]


class DisputeSerializer(serializers.ModelSerializer):
    order_number = serializers.CharField(source='order.order_number', read_only=True)
    raised_by_name = serializers.CharField(source='raised_by.name', read_only=True)

    class Meta:
        model = Dispute
        fields = [
            'id', 'order', 'order_number', 'seller_order', 'raised_by', 'raised_by_name',
            'subject', 'description', 'status', 'resolution_note', 'created_at', 'updated_at',
        ]
        read_only_fields = ['id', 'raised_by', 'created_at', 'updated_at']
