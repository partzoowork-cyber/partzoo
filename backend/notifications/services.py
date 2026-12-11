from .models import Notification


def notify_user(user, title: str, body: str, notification_type: str = 'system', data: dict | None = None):
    if not user:
        return None
    return Notification.objects.create(
        user=user,
        title=title,
        body=body,
        notification_type=notification_type,
        data=data or {},
    )
