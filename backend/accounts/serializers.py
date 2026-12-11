from rest_framework import serializers
from django.contrib.auth.password_validation import validate_password
from .models import Address, User


class AddressSerializer(serializers.ModelSerializer):
    class Meta:
        model = Address
        fields = [
            'id', 'label', 'recipient_name', 'phone',
            'line1', 'line2', 'city', 'state', 'postal_code', 'country',
            'is_default', 'created_at',
        ]
        read_only_fields = ['id', 'created_at']


class UserSerializer(serializers.ModelSerializer):
    seller_profile_id = serializers.SerializerMethodField()
    verification_status = serializers.SerializerMethodField()

    class Meta:
        model = User
        fields = [
            'id', 'name', 'email', 'phone_number', 'role', 'business_name',
            'status', 'avatar', 'is_active', 'created_at',
            'seller_profile_id', 'verification_status',
        ]
        read_only_fields = ['id', 'email', 'role', 'status', 'is_active', 'created_at']

    def get_seller_profile_id(self, obj):
        profile = getattr(obj, 'seller_profile', None)
        return profile.id if profile else None

    def get_verification_status(self, obj):
        profile = getattr(obj, 'seller_profile', None)
        return profile.verification_status if profile else None


class PublicSignupSerializer(serializers.Serializer):
    name = serializers.CharField(max_length=255)
    email = serializers.EmailField()
    phone_number = serializers.CharField(max_length=20)
    password = serializers.CharField(write_only=True, min_length=8)
    role = serializers.ChoiceField(choices=['user', 'dealer', 'workshop'], default='user')
    business_name = serializers.CharField(max_length=255, required=False, allow_blank=True)
    address = serializers.CharField(max_length=500, required=False, allow_blank=True)
    city = serializers.CharField(max_length=100, required=False, allow_blank=True)
    state = serializers.CharField(max_length=100, required=False, allow_blank=True)
    postal_code = serializers.CharField(max_length=20, required=False, allow_blank=True)
    gst_or_tax_id = serializers.CharField(max_length=64, required=False, allow_blank=True)
    delivery_info = serializers.CharField(required=False, allow_blank=True)
    fcm_token = serializers.CharField(max_length=255, required=False, allow_blank=True, allow_null=True)

    def validate_role(self, value):
        role = value.lower().strip()
        if role == 'admin':
            raise serializers.ValidationError('Admin accounts cannot be registered publicly.')
        if role not in ('user', 'dealer', 'workshop'):
            raise serializers.ValidationError('Role must be user, dealer, or workshop.')
        return role

    def validate_password(self, value):
        validate_password(value)
        return value

    def validate(self, attrs):
        if attrs['role'] in ('dealer', 'workshop') and not attrs.get('business_name', '').strip():
            raise serializers.ValidationError({'business_name': 'Business or workshop name is required.'})
        return attrs


class VerifyOTPSerializer(serializers.Serializer):
    email = serializers.EmailField()
    otp = serializers.CharField(max_length=6)


class ResendOTPSerializer(serializers.Serializer):
    email = serializers.EmailField()


class LoginSerializer(serializers.Serializer):
    email = serializers.EmailField()
    password = serializers.CharField(write_only=True)
    fcm_token = serializers.CharField(max_length=255, required=False, allow_blank=True, allow_null=True)


class PasswordResetRequestSerializer(serializers.Serializer):
    email = serializers.EmailField()


class PasswordResetConfirmSerializer(serializers.Serializer):
    email = serializers.EmailField()
    otp = serializers.CharField(max_length=6)
    new_password = serializers.CharField(write_only=True, min_length=8)

    def validate_new_password(self, value):
        validate_password(value)
        return value


class DeviceTokenSerializer(serializers.Serializer):
    fcm_token = serializers.CharField(max_length=255)


class AdminUserCreateSerializer(serializers.ModelSerializer):
    password = serializers.CharField(write_only=True, min_length=8)

    class Meta:
        model = User
        fields = [
            'id', 'name', 'email', 'phone_number', 'password',
            'role', 'business_name', 'status', 'is_active',
        ]
        read_only_fields = ['id']

    def create(self, validated_data):
        password = validated_data.pop('password')
        role = validated_data.get('role', 'user').lower()
        validated_data['role'] = role
        if role == 'admin':
            validated_data['is_staff'] = True
        user = User.objects.create_user(password=password, **validated_data)
        return user
