from django.contrib import admin
from .models import Cart, CartItem, Coupon, Dispute, Order, OrderItem, OrderStatusHistory, Payment, Refund, SellerOrder

for m in (Cart, CartItem, Coupon, Order, SellerOrder, OrderItem, OrderStatusHistory, Payment, Refund, Dispute):
    admin.site.register(m)
