from decimal import Decimal
from django.conf import settings
from django.db import models
from django.utils import timezone
from core.validators import validate_image_file


class PublishStatus(models.TextChoices):
    DRAFT = 'draft', 'Draft'
    PUBLISHED = 'published', 'Published'
    SCHEDULED = 'scheduled', 'Scheduled'
    ARCHIVED = 'archived', 'Archived'


class Banner(models.Model):
    title = models.CharField(max_length=160)
    subtitle = models.CharField(max_length=255, blank=True, default='')
    image = models.ImageField(upload_to='cms/banners/', null=True, blank=True, validators=[validate_image_file])
    image_url = models.URLField(blank=True, default='')
    link_type = models.CharField(max_length=40, default='none', help_text='none|category|product|search|url')
    link_target = models.CharField(max_length=255, blank=True, default='')
    placement = models.CharField(max_length=40, default='home_hero', db_index=True)
    status = models.CharField(max_length=20, choices=PublishStatus.choices, default=PublishStatus.DRAFT, db_index=True)
    publish_at = models.DateTimeField(null=True, blank=True)
    expire_at = models.DateTimeField(null=True, blank=True)
    sort_order = models.PositiveIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['sort_order', '-created_at']

    def is_live(self):
        now = timezone.now()
        if self.status == PublishStatus.PUBLISHED:
            return not self.expire_at or self.expire_at >= now
        if self.status == PublishStatus.SCHEDULED and self.publish_at and self.publish_at <= now:
            return not self.expire_at or self.expire_at >= now
        return False


class CMSPage(models.Model):
    slug = models.SlugField(max_length=100, unique=True, db_index=True)
    title = models.CharField(max_length=200)
    content = models.TextField()
    status = models.CharField(max_length=20, choices=PublishStatus.choices, default=PublishStatus.PUBLISHED, db_index=True)
    publish_at = models.DateTimeField(null=True, blank=True)
    updated_by = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.SET_NULL, null=True, blank=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['slug']


class FAQ(models.Model):
    category = models.CharField(max_length=80, default='General', db_index=True)
    question = models.CharField(max_length=300)
    answer = models.TextField()
    sort_order = models.PositiveIntegerField(default=0)
    status = models.CharField(max_length=20, choices=PublishStatus.choices, default=PublishStatus.PUBLISHED, db_index=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['category', 'sort_order', 'id']


class Announcement(models.Model):
    title = models.CharField(max_length=200)
    message = models.TextField()
    target_roles = models.JSONField(default=list, blank=True, help_text='Empty = all roles, else ["user","dealer","workshop"]')
    status = models.CharField(max_length=20, choices=PublishStatus.choices, default=PublishStatus.DRAFT, db_index=True)
    publish_at = models.DateTimeField(null=True, blank=True)
    expire_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-created_at']


class PlatformSetting(models.Model):
    """Singleton platform configuration managed by Admin."""

    platform_name = models.CharField(max_length=100, default='Partzzo')
    currency_code = models.CharField(max_length=10, default='INR')
    currency_symbol = models.CharField(max_length=10, default='₹')
    tax_rate_percent = models.DecimalField(max_digits=5, decimal_places=2, default=Decimal('18.00'))
    service_charge_flat = models.DecimalField(max_digits=10, decimal_places=2, default=Decimal('25.00'))
    default_commission_percent = models.DecimalField(max_digits=5, decimal_places=2, default=Decimal('8.00'))
    default_delivery_fee = models.DecimalField(max_digits=10, decimal_places=2, default=Decimal('99.00'))
    free_delivery_threshold = models.DecimalField(max_digits=10, decimal_places=2, default=Decimal('1500.00'))
    enabled_payment_methods = models.JSONField(
        default=list,
        blank=True,
        help_text='e.g. ["cod", "upi", "card", "netbanking"]',
    )
    require_product_approval = models.BooleanField(default=False)
    support_email = models.EmailField(default='support@partzzo.local')
    support_phone = models.CharField(max_length=30, default='+91-800-555-0199')
    updated_at = models.DateTimeField(auto_now=True)

    @classmethod
    def get_solo(cls):
        obj, created = cls.objects.get_or_create(
            pk=1,
            defaults={'enabled_payment_methods': ['cod', 'upi', 'card', 'netbanking']},
        )
        if not obj.enabled_payment_methods:
            obj.enabled_payment_methods = ['cod', 'upi', 'card', 'netbanking']
            obj.save(update_fields=['enabled_payment_methods'])
        return obj
