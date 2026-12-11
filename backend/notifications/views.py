from rest_framework import generics, viewsets
from rest_framework.decorators import api_view, permission_classes
from rest_framework.response import Response
from core.permissions import IsActiveAdmin, IsActiveUser
from .models import Notification, NotificationTemplate
from .serializers import NotificationSerializer, NotificationTemplateSerializer


class NotificationListView(generics.ListAPIView):
    permission_classes = [IsActiveUser]
    serializer_class = NotificationSerializer

    def get_queryset(self):
        return Notification.objects.filter(user=self.request.user)


@api_view(['POST'])
@permission_classes([IsActiveUser])
def mark_notification_read(request, notification_id):
    Notification.objects.filter(id=notification_id, user=request.user).update(is_read=True)
    return Response({'detail': 'Marked as read.'})


@api_view(['POST'])
@permission_classes([IsActiveUser])
def mark_all_notifications_read(request):
    Notification.objects.filter(user=request.user, is_read=False).update(is_read=True)
    return Response({'detail': 'All notifications marked as read.'})


class AdminNotificationTemplateViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = NotificationTemplateSerializer
    queryset = NotificationTemplate.objects.all().order_by('key')
