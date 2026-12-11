from django.urls import include, path
from rest_framework.routers import DefaultRouter
from . import views

router = DefaultRouter()
router.register(r'admin/disputes', views.AdminDisputeViewSet, basename='admin-disputes')
router.register(r'admin/coupons', views.AdminCouponViewSet, basename='admin-coupons')

urlpatterns = [
    path('cart', views.get_cart, name='cart_detail'),
    path('cart/items', views.add_cart_item, name='cart_add_item'),
    path('cart/items/<int:item_id>', views.manage_cart_item, name='cart_manage_item'),
    path('orders/checkout', views.checkout, name='orders_checkout'),
    path('orders', views.CustomerOrderListView.as_view(), name='customer_orders'),
    path('orders/<int:pk>', views.CustomerOrderDetailView.as_view(), name='customer_order_detail'),
    path('orders/<int:order_id>/cancel', views.customer_cancel_order, name='customer_cancel_order'),
    path('orders/<int:order_id>/disputes', views.customer_create_dispute, name='customer_create_dispute'),
    path('seller/orders', views.SellerOrderListView.as_view(), name='seller_orders'),
    path('seller/orders/<int:pk>', views.SellerOrderDetailView.as_view(), name='seller_order_detail'),
    path('seller/orders/<int:seller_order_id>/status', views.seller_update_order_status, name='seller_order_status'),
    path('admin/orders', views.AdminOrderListView.as_view(), name='admin_orders'),
    path('admin/seller-orders/<int:seller_order_id>/status', views.admin_update_seller_order_status, name='admin_seller_order_status'),
    path('admin/orders/<int:order_id>/refund', views.admin_refund_order, name='admin_refund_order'),
    path('', include(router.urls)),
]
