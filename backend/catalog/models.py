from decimal import Decimal
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models
from django.utils.text import slugify
from core.validators import validate_image_file
from sellers.models import SellerProfile
from vehicles.models import VehicleMake, VehicleModel


class Category(models.Model):
    name = models.CharField(max_length=120, unique=True, db_index=True)
    slug = models.SlugField(max_length=140, unique=True, blank=True)
    parent = models.ForeignKey('self', on_delete=models.SET_NULL, null=True, blank=True, related_name='children')
    description = models.TextField(blank=True, default='')
    icon_name = models.CharField(max_length=60, blank=True, default='build')
    image = models.ImageField(upload_to='catalog/categories/', null=True, blank=True, validators=[validate_image_file])
    is_featured = models.BooleanField(default=False, db_index=True)
    sort_order = models.PositiveIntegerField(default=0)
    is_active = models.BooleanField(default=True, db_index=True)

    class Meta:
        verbose_name_plural = 'Categories'
        ordering = ['sort_order', 'name']

    def save(self, *args, **kwargs):
        if not self.slug:
            self.slug = slugify(self.name)
        super().save(*args, **kwargs)

    def __str__(self):
        return self.name


class Brand(models.Model):
    name = models.CharField(max_length=120, unique=True, db_index=True)
    slug = models.SlugField(max_length=140, unique=True, blank=True)
    logo = models.ImageField(upload_to='catalog/brands/', null=True, blank=True, validators=[validate_image_file])
    is_active = models.BooleanField(default=True, db_index=True)

    class Meta:
        ordering = ['name']

    def save(self, *args, **kwargs):
        if not self.slug:
            self.slug = slugify(self.name)
        super().save(*args, **kwargs)

    def __str__(self):
        return self.name


class Product(models.Model):
    class Condition(models.TextChoices):
        NEW = 'new', 'New'
        OEM = 'oem', 'OEM Genuine'
        AFTERMARKET = 'aftermarket', 'Aftermarket'
        REFURBISHED = 'refurbished', 'Refurbished'
        USED = 'used', 'Used'

    class ApprovalStatus(models.TextChoices):
        PENDING = 'pending', 'Pending Approval'
        APPROVED = 'approved', 'Approved'
        REJECTED = 'rejected', 'Rejected'
        SUSPENDED = 'suspended', 'Suspended'

    seller = models.ForeignKey(SellerProfile, on_delete=models.CASCADE, related_name='products')
    category = models.ForeignKey(Category, on_delete=models.PROTECT, related_name='products')
    brand = models.ForeignKey(Brand, on_delete=models.PROTECT, related_name='products')

    name = models.CharField(max_length=255, db_index=True)
    slug = models.SlugField(max_length=280, unique=True, blank=True)
    sku = models.CharField(max_length=80, db_index=True)
    description = models.TextField()
    condition = models.CharField(max_length=20, choices=Condition.choices, default=Condition.OEM)

    price = models.DecimalField(max_digits=12, decimal_places=2, validators=[MinValueValidator(Decimal('0.01'))])
    discount_percent = models.DecimalField(
        max_digits=5,
        decimal_places=2,
        default=Decimal('0.00'),
        validators=[MinValueValidator(Decimal('0.00')), MaxValueValidator(Decimal('95.00'))],
    )
    effective_price = models.DecimalField(max_digits=12, decimal_places=2, db_index=True, default=Decimal('0.00'))

    stock_quantity = models.PositiveIntegerField(default=0, db_index=True)
    low_stock_threshold = models.PositiveIntegerField(default=5)
    delivery_days = models.PositiveSmallIntegerField(default=3)
    delivery_fee_override = models.DecimalField(max_digits=10, decimal_places=2, null=True, blank=True)
    delivery_notes = models.CharField(max_length=255, blank=True, default='')

    approval_status = models.CharField(
        max_length=20,
        choices=ApprovalStatus.choices,
        default=ApprovalStatus.APPROVED,
        db_index=True,
    )
    moderation_note = models.TextField(blank=True, default='')
    is_active = models.BooleanField(default=True, db_index=True)
    is_featured = models.BooleanField(default=False, db_index=True)

    rating_avg = models.DecimalField(max_digits=3, decimal_places=2, default=Decimal('0.00'), db_index=True)
    rating_count = models.PositiveIntegerField(default=0)
    views_count = models.PositiveIntegerField(default=0)

    created_at = models.DateTimeField(auto_now_add=True, db_index=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        unique_together = ('seller', 'sku')
        indexes = [
            models.Index(fields=['approval_status', 'is_active', 'stock_quantity']),
            models.Index(fields=['category', 'effective_price']),
            models.Index(fields=['brand', 'effective_price']),
        ]
        ordering = ['-created_at']

    def save(self, *args, **kwargs):
        discount_multiplier = (Decimal('100.00') - (self.discount_percent or Decimal('0.00'))) / Decimal('100.00')
        self.effective_price = (self.price * discount_multiplier).quantize(Decimal('0.01'))
        if not self.slug:
            base = slugify(f'{self.name}-{self.sku}')[:240] or 'part'
            slug = base
            counter = 1
            while Product.objects.filter(slug=slug).exclude(pk=self.pk).exists():
                slug = f'{base}-{counter}'
                counter += 1
            self.slug = slug
        super().save(*args, **kwargs)

    @property
    def is_low_stock(self):
        return self.stock_quantity <= self.low_stock_threshold

    def __str__(self):
        return f'{self.name} ({self.sku}) - {self.seller.business_name}'


class ProductImage(models.Model):
    product = models.ForeignKey(Product, on_delete=models.CASCADE, related_name='images')
    image = models.ImageField(upload_to='catalog/products/', validators=[validate_image_file])
    alt_text = models.CharField(max_length=255, blank=True, default='')
    is_primary = models.BooleanField(default=False)
    sort_order = models.PositiveIntegerField(default=0)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['-is_primary', 'sort_order', 'id']

    def save(self, *args, **kwargs):
        if self.is_primary:
            ProductImage.objects.filter(product=self.product, is_primary=True).exclude(pk=self.pk).update(is_primary=False)
        super().save(*args, **kwargs)


class ProductCompatibility(models.Model):
    product = models.ForeignKey(Product, on_delete=models.CASCADE, related_name='compatibilities')
    vehicle_make = models.ForeignKey(VehicleMake, on_delete=models.CASCADE, related_name='product_compatibilities')
    vehicle_model = models.ForeignKey(VehicleModel, on_delete=models.CASCADE, related_name='product_compatibilities')
    year_from = models.PositiveSmallIntegerField()
    year_to = models.PositiveSmallIntegerField()
    variant_notes = models.CharField(max_length=255, blank=True, default='')
    is_verified = models.BooleanField(default=True)

    class Meta:
        indexes = [
            models.Index(fields=['vehicle_make', 'vehicle_model', 'year_from', 'year_to']),
        ]
        unique_together = ('product', 'vehicle_model', 'year_from', 'year_to')

    def __str__(self):
        return f'{self.product.name} -> {self.vehicle_make.name} {self.vehicle_model.name} ({self.year_from}-{self.year_to})'
