from django.urls import include, path
from rest_framework.routers import DefaultRouter
from . import views

router = DefaultRouter()
router.register(r'admin/notification-templates', views.AdminNotificationTemplateViewSet, basename='admin-notification-templates')

urlpatterns = [
    path('notifications', views.NotificationListView.as_view(), name='notifications'),
    path('notifications/<int:notification_id>/read', views.mark_notification_read, name='notification_read'),
    path('notifications/read-all', views.mark_all_notifications_read, name='notifications_read_all'),
    path('', include(router.urls)),
]
