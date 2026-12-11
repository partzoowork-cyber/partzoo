from django.urls import path
from . import views

urlpatterns = [
    path('sellers', views.PublicSellerListView.as_view(), name='public_sellers'),
    path('sellers/<int:pk>', views.PublicSellerDetailView.as_view(), name='public_seller_detail'),
    path('seller/profile', views.SellerOwnProfileView.as_view(), name='seller_profile'),
    path('seller/documents', views.SellerDocumentListCreateView.as_view(), name='seller_documents'),
    path('seller/documents/<int:pk>', views.SellerDocumentDeleteView.as_view(), name='seller_document_delete'),
    path('seller/dashboard', views.seller_dashboard, name='seller_dashboard'),
    path('admin/sellers', views.AdminSellerListView.as_view(), name='admin_sellers'),
    path('admin/sellers/<int:seller_id>/verify', views.admin_verify_seller, name='admin_verify_seller'),
]
