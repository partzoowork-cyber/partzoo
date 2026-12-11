from django.urls import include, path
from rest_framework.routers import DefaultRouter
from . import views

router = DefaultRouter()
router.register(r'admin/reviews', views.AdminReviewViewSet, basename='admin-reviews')
router.register(r'admin/seller-reviews', views.AdminSellerReviewViewSet, basename='admin-seller-reviews')
router.register(r'admin/support-tickets', views.AdminSupportTicketViewSet, basename='admin-support-tickets')

urlpatterns = [
    path('catalog/products/<int:product_id>/reviews', views.ProductReviewListView.as_view(), name='product_reviews'),
    path('reviews', views.create_review, name='create_review'),
    path('sellers/<int:seller_id>/reviews', views.public_seller_reviews, name='public_seller_reviews'),
    path('seller-reviews', views.create_seller_review, name='create_seller_review'),
    path('seller/reviews', views.seller_own_reviews, name='seller_own_reviews'),
    path('seller/reviews/<str:review_type>/<int:review_id>/reply', views.seller_reply_to_review, name='seller_reply_review'),
    path('wishlist', views.WishlistListCreateView.as_view(), name='wishlist'),
    path('wishlist/<int:product_id>', views.remove_wishlist_product, name='wishlist_remove'),
    path('support-tickets', views.UserSupportTicketListCreateView.as_view(), name='support_tickets'),
    path('', include(router.urls)),
]
