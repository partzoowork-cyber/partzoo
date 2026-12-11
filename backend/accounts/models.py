from django.db import models
from django.contrib.auth.models import AbstractBaseUser, BaseUserManager, PermissionsMixin
from django.utils import timezone
from core.validators import validate_image_file


class UserManager(BaseUserManager):
    def create_user(self, email, password=None, **extra_fields):
        if not email:
            raise ValueError('The Email field must be set')
        email = self.normalize_email(email)
        role = str(extra_fields.get('role', User.Role.USER)).lower()
        extra_fields['role'] = role
        user = self.model(email=email, **extra_fields)
        if password:
            user.set_password(password)
        else:
            user.set_unusable_password()
        user.save(using=self._db)
        return user

    def create_superuser(self, email, password=None, **extra_fields):
        extra_fields.setdefault('is_staff', True)
        extra_fields.setdefault('is_superuser', True)
        extra_fields.setdefault('is_active', True)
        extra_fields['role'] = User.Role.ADMIN
        extra_fields.setdefault('status', User.Status.ACTIVE)
        extra_fields.setdefault('name', 'System Admin')
        extra_fields.setdefault('phone_number', '+910000000000')
        return self.create_user(email, password, **extra_fields)


class User(AbstractBaseUser, PermissionsMixin):
    class Role(models.TextChoices):
        ADMIN = 'admin', 'Admin'
        DEALER = 'dealer', 'Dealer'
        WORKSHOP = 'workshop', 'Workshop'
        USER = 'user', 'User'

    class Status(models.TextChoices):
        PENDING_OTP = 'pending_otp', 'Pending OTP'
        PENDING_ADMIN = 'pending_admin', 'Pending Admin Verification'
        ACTIVE = 'active', 'Active'
        SUSPENDED = 'suspended', 'Suspended'
        REJECTED = 'rejected', 'Rejected'
        DEACTIVATED = 'deactivated', 'Deactivated'

    name = models.CharField(max_length=255, db_index=True)
    email = models.EmailField(unique=True, db_index=True)
    phone_number = models.CharField(max_length=20, blank=True, default='')
    role = models.CharField(max_length=20, choices=Role.choices, default=Role.USER, db_index=True)
    business_name = models.CharField(max_length=255, null=True, blank=True)
    status = models.CharField(max_length=30, choices=Status.choices, default=Status.PENDING_OTP, db_index=True)
    avatar = models.ImageField(upload_to='avatars/', null=True, blank=True, validators=[validate_image_file])

    otp = models.CharField(max_length=6, null=True, blank=True)
    otp_expires_at = models.DateTimeField(null=True, blank=True)
    reset_otp = models.CharField(max_length=6, null=True, blank=True)
    reset_otp_expires_at = models.DateTimeField(null=True, blank=True)
    fcm_token = models.CharField(max_length=255, null=True, blank=True)

    created_at = models.DateTimeField(default=timezone.now, db_index=True)
    updated_at = models.DateTimeField(auto_now=True)

    is_active = models.BooleanField(default=True)
    is_staff = models.BooleanField(default=False)

    objects = UserManager()

    USERNAME_FIELD = 'email'
    REQUIRED_FIELDS = ['name', 'phone_number', 'role']

    class Meta:
        db_table = 'users'
        indexes = [
            models.Index(fields=['role', 'status']),
        ]

    def save(self, *args, **kwargs):
        if self.role:
            self.role = self.role.lower()
        super().save(*args, **kwargs)

    def __str__(self):
        return f'{self.email} ({self.role})'


class Address(models.Model):
    user = models.ForeignKey(User, on_delete=models.CASCADE, related_name='addresses')
    label = models.CharField(max_length=50, default='Home')
    recipient_name = models.CharField(max_length=255)
    phone = models.CharField(max_length=20)
    line1 = models.CharField(max_length=255)
    line2 = models.CharField(max_length=255, blank=True, default='')
    city = models.CharField(max_length=100, db_index=True)
    state = models.CharField(max_length=100)
    postal_code = models.CharField(max_length=20)
    country = models.CharField(max_length=100, default='India')
    is_default = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['-is_default', '-created_at']

    def save(self, *args, **kwargs):
        if self.is_default:
            Address.objects.filter(user=self.user, is_default=True).exclude(pk=self.pk).update(is_default=False)
        super().save(*args, **kwargs)

    def to_snapshot(self):
        return {
            'label': self.label,
            'recipient_name': self.recipient_name,
            'phone': self.phone,
            'line1': self.line1,
            'line2': self.line2,
            'city': self.city,
            'state': self.state,
            'postal_code': self.postal_code,
            'country': self.country,
        }

    def __str__(self):
        return f'{self.label} - {self.city}'
