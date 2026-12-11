from django.urls import include, path
from rest_framework.routers import DefaultRouter
from . import views

router = DefaultRouter()
router.register(r'seller/products', views.SellerProductViewSet, basename='seller-products')
router.register(r'admin/categories', views.AdminCategoryViewSet, basename='admin-categories')
router.register(r'admin/brands', views.AdminBrandViewSet, basename='admin-brands')
router.register(r'admin/products', views.AdminProductViewSet, basename='admin-products')

urlpatterns = [
    path('catalog/categories', views.PublicCategoryListView.as_view(), name='public_categories'),
    path('catalog/brands', views.PublicBrandListView.as_view(), name='public_brands'),
    path('catalog/products', views.PublicProductListView.as_view(), name='public_products'),
    path('catalog/products/<int:pk>', views.PublicProductDetailView.as_view(), name='public_product_detail'),
    path('catalog/products/<int:pk>/compare', views.compare_product_listings, name='compare_product_listings'),
    path('seller/products/<int:product_id>/images', views.seller_upload_product_image, name='seller_product_image_upload'),
    path('seller/products/<int:product_id>/images/<int:image_id>', views.seller_delete_product_image, name='seller_product_image_delete'),
    path('seller/products/<int:product_id>/stock', views.seller_quick_stock_update, name='seller_product_stock'),
    path('admin/products/<int:product_id>/moderate', views.admin_moderate_product, name='admin_moderate_product'),
    path('', include(router.urls)),
]
