from django.urls import include, path
from rest_framework.routers import DefaultRouter
from rest_framework_simplejwt.views import TokenRefreshView
from . import views

router = DefaultRouter()
router.register(r'auth/addresses', views.AddressViewSet, basename='address')

urlpatterns = [
    path('auth/signup', views.signup, name='signup'),
    path('auth/verify-otp', views.verify_otp, name='verify_otp'),
    path('auth/resend-otp', views.resend_otp, name='resend_otp'),
    path('auth/login', views.login, name='login'),
    path('auth/admin/login', views.admin_login, name='admin_login'),
    path('auth/token/refresh', TokenRefreshView.as_view(), name='token_refresh'),
    path('auth/logout', views.logout, name='logout'),
    path('auth/password-reset/request', views.password_reset_request, name='password_reset_request'),
    path('auth/password-reset/confirm', views.password_reset_confirm, name='password_reset_confirm'),
    path('auth/me', views.me, name='me'),
    path('auth/device-token', views.update_device_token, name='update_device_token'),
    path('', include(router.urls)),

    # Admin user management
    path('admin/users', views.AdminUserListCreateView.as_view(), name='admin_users'),
    path('admin/users/<int:pk>', views.AdminUserDetailView.as_view(), name='admin_user_detail'),
    path('admin/users/<int:user_id>/action', views.admin_update_user_status, name='admin_user_action'),
]
