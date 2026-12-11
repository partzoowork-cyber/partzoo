from django.urls import path
from . import views

urlpatterns = [
    path('ai/search', views.ai_natural_language_search, name='ai_search'),
    path('ai/compatibility', views.ai_vehicle_compatibility, name='ai_compatibility'),
    path('ai/recommendations/<int:product_id>', views.ai_similar_products, name='ai_recommendations'),
    path('ai/seller/draft-listing', views.ai_seller_draft_listing, name='ai_seller_draft_listing'),
    path('ai/admin/insights', views.ai_admin_insights, name='ai_admin_insights'),
]
