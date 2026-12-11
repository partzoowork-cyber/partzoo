from django.urls import include, path
from rest_framework.routers import DefaultRouter
from . import views

router = DefaultRouter()
router.register(r'admin/cms/banners', views.AdminBannerViewSet, basename='admin-cms-banners')
router.register(r'admin/cms/pages', views.AdminCMSPageViewSet, basename='admin-cms-pages')
router.register(r'admin/cms/faqs', views.AdminFAQViewSet, basename='admin-cms-faqs')
router.register(r'admin/cms/announcements', views.AdminAnnouncementViewSet, basename='admin-cms-announcements')

urlpatterns = [
    path('cms/home', views.public_home_feed, name='cms_home'),
    path('cms/policies', views.public_company_policies, name='cms_policies'),
    path('cms/pages/<slug:slug>', views.public_cms_page, name='cms_page'),
    path('cms/faqs', views.PublicFAQListView.as_view(), name='cms_faqs'),
    path('admin/settings', views.admin_platform_settings, name='admin_settings'),
    path('', include(router.urls)),
]
