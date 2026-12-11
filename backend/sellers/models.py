from decimal import Decimal
from django.conf import settings
from django.db import models
from django.utils.text import slugify
from core.validators import validate_document_file, validate_image_file


class SellerProfile(models.Model):
    class SellerType(models.TextChoices):
        DEALER = 'dealer', 'Dealer'
        WORKSHOP = 'workshop', 'Workshop'

    class VerificationStatus(models.TextChoices):
        PENDING = 'pending', 'Pending Review'
        APPROVED = 'approved', 'Verified'
        REJECTED = 'rejected', 'Rejected'
        SUSPENDED = 'suspended', 'Suspended'

    user = models.OneToOneField(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name='seller_profile',
    )
    seller_type = models.CharField(max_length=20, choices=SellerType.choices, db_index=True)
    business_name = models.CharField(max_length=255, db_index=True)
    slug = models.SlugField(max_length=280, unique=True, blank=True)
    description = models.TextField(blank=True, default='')
    logo = models.ImageField(upload_to='sellers/logos/', null=True, blank=True, validators=[validate_image_file])
    address = models.CharField(max_length=500, blank=True, default='')
    city = models.CharField(max_length=100, blank=True, default='', db_index=True)
    state = models.CharField(max_length=100, blank=True, default='')
    postal_code = models.CharField(max_length=20, blank=True, default='')
    contact_phone = models.CharField(max_length=20, blank=True, default='')
    contact_email = models.EmailField(blank=True, default='')
    business_hours = models.JSONField(
        default=dict,
        blank=True,
        help_text='e.g. {"mon_sat": "09:00 - 19:00", "sun": "Closed"}',
    )
    delivery_info = models.TextField(blank=True, default='Standard 2-4 business days delivery')
    delivery_fee = models.DecimalField(max_digits=10, decimal_places=2, default=Decimal('99.00'))
    free_delivery_threshold = models.DecimalField(max_digits=10, decimal_places=2, default=Decimal('1500.00'))
    gst_or_tax_id = models.CharField(max_length=64, blank=True, default='')

    verification_status = models.CharField(
        max_length=20,
        choices=VerificationStatus.choices,
        default=VerificationStatus.PENDING,
        db_index=True,
    )
    verified_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name='verified_sellers',
    )
    verified_at = models.DateTimeField(null=True, blank=True)
    rejection_reason = models.TextField(blank=True, default='')

    rating_avg = models.DecimalField(max_digits=3, decimal_places=2, default=Decimal('0.00'))
    rating_count = models.PositiveIntegerField(default=0)
    is_featured = models.BooleanField(default=False, db_index=True)
    low_stock_threshold = models.PositiveIntegerField(default=5)

    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        indexes = [
            models.Index(fields=['seller_type', 'verification_status']),
        ]

    def save(self, *args, **kwargs):
        if not self.slug:
            base = slugify(self.business_name) or f'seller-{self.user_id}'
            slug = base
            counter = 1
            while SellerProfile.objects.filter(slug=slug).exclude(pk=self.pk).exists():
                slug = f'{base}-{counter}'
                counter += 1
            self.slug = slug
        super().save(*args, **kwargs)

    def __str__(self):
        return f'{self.business_name} ({self.seller_type})'


class SellerDocument(models.Model):
    class DocumentType(models.TextChoices):
        BUSINESS_LICENSE = 'business_license', 'Business License'
        TAX_CERTIFICATE = 'tax_certificate', 'GST / Tax Certificate'
        ID_PROOF = 'id_proof', 'Owner ID Proof'
        WORKSHOP_CERT = 'workshop_cert', 'Workshop Registration / Certification'
        OTHER = 'other', 'Other'

    class ReviewStatus(models.TextChoices):
        PENDING = 'pending', 'Pending'
        APPROVED = 'approved', 'Approved'
        REJECTED = 'rejected', 'Rejected'

    seller = models.ForeignKey(SellerProfile, on_delete=models.CASCADE, related_name='documents')
    document_type = models.CharField(max_length=40, choices=DocumentType.choices, default=DocumentType.BUSINESS_LICENSE)
    title = models.CharField(max_length=255, blank=True, default='')
    file = models.FileField(upload_to='sellers/documents/', validators=[validate_document_file])
    status = models.CharField(max_length=20, choices=ReviewStatus.choices, default=ReviewStatus.PENDING)
    review_note = models.TextField(blank=True, default='')
    uploaded_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-uploaded_at']

    def __str__(self):
        return f'{self.seller.business_name} - {self.document_type}'
