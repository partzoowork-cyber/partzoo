from datetime import timedelta
from django.conf import settings
from django.contrib.auth import authenticate
from django.db import transaction
from django.db.models import Q
from django.utils import timezone
from rest_framework import generics, status, viewsets
from rest_framework.decorators import api_view, permission_classes, throttle_classes
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework_simplejwt.exceptions import TokenError
from rest_framework_simplejwt.tokens import RefreshToken

from core.permissions import IsActiveAdmin, IsActiveUser
from core.throttling import AdminLoginRateThrottle, LoginRateThrottle, PasswordResetRateThrottle
from notifications.services import notify_user
from reports.services import log_audit
from sellers.models import SellerDocument, SellerProfile

from .models import Address, User
from .serializers import (
    AddressSerializer,
    AdminUserCreateSerializer,
    DeviceTokenSerializer,
    LoginSerializer,
    PasswordResetConfirmSerializer,
    PasswordResetRequestSerializer,
    PublicSignupSerializer,
    ResendOTPSerializer,
    UserSerializer,
    VerifyOTPSerializer,
)
from .utils import (
    generate_otp,
    send_approval_email,
    send_otp_email,
    send_rejection_email,
)


def get_tokens_for_user(user: User) -> dict:
    refresh = RefreshToken.for_user(user)
    refresh['sub'] = user.email
    refresh['role'] = user.role
    return {
        'access_token': str(refresh.access_token),
        'refresh_token': str(refresh),
        'token_type': 'Bearer',
        'role': user.role,
        'user': UserSerializer(user).data,
    }


def _check_account_status_message(user: User) -> str | None:
    if user.status == User.Status.PENDING_OTP:
        return 'Please verify your email via OTP before signing in.'
    if user.status == User.Status.PENDING_ADMIN:
        return 'Your account is pending admin verification. You will be notified once approved.'
    if user.status == User.Status.REJECTED:
        return 'Your registration request was rejected by an administrator.'
    if user.status == User.Status.SUSPENDED:
        return 'Your account has been suspended. Please contact support.'
    if user.status == User.Status.DEACTIVATED or not user.is_active:
        return 'Your account has been deactivated. Please contact support.'
    return None


@api_view(['POST'])
@permission_classes([AllowAny])
@throttle_classes([LoginRateThrottle])
def signup(request):
    """Public registration for User, Dealer, and Workshop roles (Admin is strictly forbidden)."""
    raw_role = str(request.data.get('role', 'user')).lower().strip()
    if raw_role == 'admin':
        return Response(
            {'detail': 'Admin accounts cannot be created through public registration.'},
            status=status.HTTP_403_FORBIDDEN,
        )

    serializer = PublicSignupSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    data = serializer.validated_data
    email = data['email'].lower().strip()

    if User.objects.filter(email__iexact=email).exists():
        return Response({'detail': 'An account with this email already exists.'}, status=status.HTTP_400_BAD_REQUEST)

    role = data['role']
    otp_val = None
    otp_expires = None

    if role == User.Role.USER:
        status_val = User.Status.PENDING_OTP
        is_active_val = True
        otp_val = generate_otp()
        otp_expires = timezone.now() + timedelta(minutes=10)
    else:
        status_val = User.Status.PENDING_ADMIN
        is_active_val = False

    with transaction.atomic():
        user = User.objects.create_user(
            email=email,
            password=data['password'],
            name=data['name'],
            phone_number=data['phone_number'],
            role=role,
            business_name=data.get('business_name', ''),
            status=status_val,
            otp=otp_val,
            otp_expires_at=otp_expires,
            fcm_token=data.get('fcm_token'),
            is_active=is_active_val,
        )

        if role in (User.Role.DEALER, User.Role.WORKSHOP):
            profile = SellerProfile.objects.create(
                user=user,
                seller_type=role,
                business_name=data.get('business_name', '').strip(),
                address=data.get('address', ''),
                city=data.get('city', ''),
                state=data.get('state', ''),
                postal_code=data.get('postal_code', ''),
                contact_phone=data['phone_number'],
                contact_email=email,
                gst_or_tax_id=data.get('gst_or_tax_id', ''),
                delivery_info=data.get('delivery_info') or 'Standard 2-4 business days delivery',
                verification_status=SellerProfile.VerificationStatus.PENDING,
            )
            doc_file = request.FILES.get('verification_document')
            if doc_file:
                SellerDocument.objects.create(
                    seller=profile,
                    document_type=request.data.get('document_type', SellerDocument.DocumentType.BUSINESS_LICENSE),
                    title=request.data.get('document_title', 'Registration Verification Document'),
                    file=doc_file,
                )

    if role == User.Role.USER and otp_val:
        send_otp_email(email, otp_val)

    resp_data = {
        'user': UserSerializer(user).data,
        'detail': (
            'Registration successful. Please verify your email with the OTP sent to you.'
            if role == User.Role.USER
            else 'Registration submitted. An administrator will review and verify your business account.'
        ),
    }
    if settings.DEBUG and otp_val:
        resp_data['dev_otp'] = otp_val
    return Response(resp_data, status=status.HTTP_201_CREATED)


@api_view(['POST'])
@permission_classes([AllowAny])
@throttle_classes([LoginRateThrottle])
def verify_otp(request):
    serializer = VerifyOTPSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    email = serializer.validated_data['email'].lower().strip()
    otp = serializer.validated_data['otp']

    try:
        user = User.objects.get(email__iexact=email)
    except User.DoesNotExist:
        return Response({'detail': 'Account not found.'}, status=status.HTTP_404_NOT_FOUND)

    if user.status != User.Status.PENDING_OTP:
        return Response({'detail': 'Account is not awaiting OTP verification.'}, status=status.HTTP_400_BAD_REQUEST)
    if user.otp != otp:
        return Response({'detail': 'Invalid OTP code.'}, status=status.HTTP_400_BAD_REQUEST)
    if not user.otp_expires_at or user.otp_expires_at < timezone.now():
        return Response({'detail': 'OTP has expired. Please request a new one.'}, status=status.HTTP_400_BAD_REQUEST)

    user.status = User.Status.ACTIVE
    user.is_active = True
    user.otp = None
    user.otp_expires_at = None
    user.save(update_fields=['status', 'is_active', 'otp', 'otp_expires_at'])
    notify_user(user, 'Welcome to Partzzo!', 'Your account is now verified and ready to shop.', 'account')
    return Response(get_tokens_for_user(user), status=status.HTTP_200_OK)


@api_view(['POST'])
@permission_classes([AllowAny])
@throttle_classes([LoginRateThrottle])
def resend_otp(request):
    serializer = ResendOTPSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    email = serializer.validated_data['email'].lower().strip()
    try:
        user = User.objects.get(email__iexact=email)
    except User.DoesNotExist:
        return Response({'detail': 'Account not found.'}, status=status.HTTP_404_NOT_FOUND)
    if user.status != User.Status.PENDING_OTP:
        return Response({'detail': 'Account is already verified or pending admin approval.'}, status=status.HTTP_400_BAD_REQUEST)

    otp_val = generate_otp()
    user.otp = otp_val
    user.otp_expires_at = timezone.now() + timedelta(minutes=10)
    user.save(update_fields=['otp', 'otp_expires_at'])
    send_otp_email(user.email, otp_val)
    payload = {'detail': 'A new OTP has been sent to your email.'}
    if settings.DEBUG:
        payload['dev_otp'] = otp_val
    return Response(payload, status=status.HTTP_200_OK)


@api_view(['POST'])
@permission_classes([AllowAny])
@throttle_classes([LoginRateThrottle])
def login(request):
    """Regular login for User, Dealer, and Workshop accounts. Admin accounts are blocked here."""
    serializer = LoginSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    email = serializer.validated_data['email'].lower().strip()
    password = serializer.validated_data['password']
    fcm_token = serializer.validated_data.get('fcm_token')

    try:
        candidate = User.objects.get(email__iexact=email)
    except User.DoesNotExist:
        return Response({'detail': 'Incorrect email or password.'}, status=status.HTTP_400_BAD_REQUEST)

    if not candidate.check_password(password):
        return Response({'detail': 'Incorrect email or password.'}, status=status.HTTP_400_BAD_REQUEST)

    # Enforce separate admin login flow on backend
    if candidate.role == User.Role.ADMIN or candidate.is_superuser:
        return Response(
            {'detail': 'Admin accounts must sign in through the dedicated Admin Portal login.'},
            status=status.HTTP_403_FORBIDDEN,
        )

    status_error = _check_account_status_message(candidate)
    if status_error:
        return Response({'detail': status_error, 'account_status': candidate.status}, status=status.HTTP_403_FORBIDDEN)

    if fcm_token and candidate.fcm_token != fcm_token:
        candidate.fcm_token = fcm_token
        candidate.save(update_fields=['fcm_token'])

    return Response(get_tokens_for_user(candidate), status=status.HTTP_200_OK)


@api_view(['POST'])
@permission_classes([AllowAny])
@throttle_classes([AdminLoginRateThrottle])
def admin_login(request):
    """Dedicated, rate-limited login endpoint strictly for Admin accounts."""
    serializer = LoginSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    email = serializer.validated_data['email'].lower().strip()
    password = serializer.validated_data['password']

    user = authenticate(email=email, password=password)
    if not user:
        return Response({'detail': 'Invalid administrator credentials.'}, status=status.HTTP_401_UNAUTHORIZED)

    if user.role != User.Role.ADMIN and not user.is_superuser:
        log_audit(user, 'admin_login_denied', 'User', user.id, {'reason': 'non_admin_role'}, request)
        return Response({'detail': 'Access denied. Administrator role required.'}, status=status.HTTP_403_FORBIDDEN)

    status_error = _check_account_status_message(user)
    if status_error:
        return Response({'detail': status_error}, status=status.HTTP_403_FORBIDDEN)

    log_audit(user, 'admin_login_success', 'User', user.id, {}, request)
    return Response(get_tokens_for_user(user), status=status.HTTP_200_OK)


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def logout(request):
    refresh_token = request.data.get('refresh_token')
    if refresh_token:
        try:
            token = RefreshToken(refresh_token)
            token.blacklist()
        except TokenError:
            pass
    return Response({'detail': 'Signed out successfully.'}, status=status.HTTP_200_OK)


@api_view(['POST'])
@permission_classes([AllowAny])
@throttle_classes([PasswordResetRateThrottle])
def password_reset_request(request):
    serializer = PasswordResetRequestSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    email = serializer.validated_data['email'].lower().strip()
    payload = {'detail': 'If an account exists for this email, a password reset code has been sent.'}
    try:
        user = User.objects.get(email__iexact=email)
        otp_val = generate_otp()
        user.reset_otp = otp_val
        user.reset_otp_expires_at = timezone.now() + timedelta(minutes=15)
        user.save(update_fields=['reset_otp', 'reset_otp_expires_at'])
        send_otp_email(user.email, otp_val)
        if settings.DEBUG:
            payload['dev_reset_otp'] = otp_val
    except User.DoesNotExist:
        pass
    return Response(payload, status=status.HTTP_200_OK)


@api_view(['POST'])
@permission_classes([AllowAny])
@throttle_classes([PasswordResetRateThrottle])
def password_reset_confirm(request):
    serializer = PasswordResetConfirmSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    email = serializer.validated_data['email'].lower().strip()
    otp = serializer.validated_data['otp']
    new_password = serializer.validated_data['new_password']

    try:
        user = User.objects.get(email__iexact=email)
    except User.DoesNotExist:
        return Response({'detail': 'Invalid email or reset code.'}, status=status.HTTP_400_BAD_REQUEST)

    if not user.reset_otp or user.reset_otp != otp:
        return Response({'detail': 'Invalid reset code.'}, status=status.HTTP_400_BAD_REQUEST)
    if not user.reset_otp_expires_at or user.reset_otp_expires_at < timezone.now():
        return Response({'detail': 'Reset code has expired.'}, status=status.HTTP_400_BAD_REQUEST)

    user.set_password(new_password)
    user.reset_otp = None
    user.reset_otp_expires_at = None
    user.save(update_fields=['password', 'reset_otp', 'reset_otp_expires_at'])
    log_audit(user, 'password_reset', 'User', user.id, {}, request)
    return Response({'detail': 'Password reset successful. You may now sign in.'}, status=status.HTTP_200_OK)


@api_view(['GET', 'PATCH'])
@permission_classes([IsActiveUser])
def me(request):
    if request.method == 'GET':
        return Response(UserSerializer(request.user).data)
    serializer = UserSerializer(request.user, data=request.data, partial=True)
    serializer.is_valid(raise_exception=True)
    serializer.save()
    return Response(serializer.data)


@api_view(['POST'])
@permission_classes([IsAuthenticated])
def update_device_token(request):
    serializer = DeviceTokenSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    request.user.fcm_token = serializer.validated_data['fcm_token']
    request.user.save(update_fields=['fcm_token'])
    return Response({'detail': 'Device token updated.'})


class AddressViewSet(viewsets.ModelViewSet):
    serializer_class = AddressSerializer
    permission_classes = [IsActiveUser]

    def get_queryset(self):
        return Address.objects.filter(user=self.request.user)

    def perform_create(self, serializer):
        serializer.save(user=self.request.user)


# ---- Admin User Management (strictly IsActiveAdmin) ----

class AdminUserListCreateView(generics.ListCreateAPIView):
    permission_classes = [IsActiveAdmin]

    def get_serializer_class(self):
        return AdminUserCreateSerializer if self.request.method == 'POST' else UserSerializer

    def get_queryset(self):
        qs = User.objects.all().order_by('-created_at')
        role = self.request.query_params.get('role')
        status_filter = self.request.query_params.get('status')
        search = self.request.query_params.get('search')
        if role and role.lower() != 'all':
            qs = qs.filter(role__iexact=role)
        if status_filter and status_filter.lower() != 'all':
            qs = qs.filter(status__iexact=status_filter)
        if search:
            qs = qs.filter(
                Q(name__icontains=search)
                | Q(email__icontains=search)
                | Q(phone_number__icontains=search)
                | Q(business_name__icontains=search)
            )
        return qs

    def perform_create(self, serializer):
        user = serializer.save()
        if user.role in (User.Role.DEALER, User.Role.WORKSHOP):
            SellerProfile.objects.get_or_create(
                user=user,
                defaults={
                    'seller_type': user.role,
                    'business_name': user.business_name or user.name,
                    'contact_phone': user.phone_number,
                    'contact_email': user.email,
                    'verification_status': (
                        SellerProfile.VerificationStatus.APPROVED
                        if user.status == User.Status.ACTIVE
                        else SellerProfile.VerificationStatus.PENDING
                    ),
                },
            )
        log_audit(self.request.user, 'admin_create_user', 'User', user.id, {'role': user.role}, self.request)


class AdminUserDetailView(generics.RetrieveUpdateDestroyAPIView):
    permission_classes = [IsActiveAdmin]
    serializer_class = UserSerializer
    queryset = User.objects.all()

    def perform_update(self, serializer):
        user = serializer.save()
        log_audit(self.request.user, 'admin_update_user', 'User', user.id, {}, self.request)

    def destroy(self, request, *args, **kwargs):
        user = self.get_object()
        if user.is_superuser or user.role == User.Role.ADMIN:
            return Response({'detail': 'Cannot delete an administrator account.'}, status=status.HTTP_400_BAD_REQUEST)
        uid, email = user.id, user.email
        user.delete()
        log_audit(request.user, 'admin_delete_user', 'User', uid, {'email': email}, request)
        return Response({'detail': f'User {email} deleted.', 'id': uid}, status=status.HTTP_200_OK)


@api_view(['POST', 'PATCH'])
@permission_classes([IsActiveAdmin])
def admin_update_user_status(request, user_id):
    try:
        user = User.objects.get(id=user_id)
    except User.DoesNotExist:
        return Response({'detail': 'User not found.'}, status=status.HTTP_404_NOT_FOUND)

    action = (request.data.get('action') or request.data.get('status') or '').lower().strip()
    reason = request.data.get('reason', '')

    if action in ('approve', 'verify', 'active', 'activate'):
        user.status = User.Status.ACTIVE
        user.is_active = True
        user.save(update_fields=['status', 'is_active'])
        profile = getattr(user, 'seller_profile', None)
        if profile:
            profile.verification_status = SellerProfile.VerificationStatus.APPROVED
            profile.verified_by = request.user
            profile.verified_at = timezone.now()
            profile.rejection_reason = ''
            profile.save(update_fields=['verification_status', 'verified_by', 'verified_at', 'rejection_reason'])
        send_approval_email(user.email, user.name, user.business_name)
        notify_user(user, 'Account Approved', 'Your Partzzo account has been verified and activated.', 'account')
    elif action in ('reject', 'rejected'):
        user.status = User.Status.REJECTED
        user.is_active = False
        user.save(update_fields=['status', 'is_active'])
        profile = getattr(user, 'seller_profile', None)
        if profile:
            profile.verification_status = SellerProfile.VerificationStatus.REJECTED
            profile.rejection_reason = reason
            profile.save(update_fields=['verification_status', 'rejection_reason'])
        send_rejection_email(user.email, user.name, user.business_name)
        notify_user(user, 'Registration Rejected', reason or 'Your registration was rejected by admin.', 'account')
    elif action in ('suspend', 'suspended'):
        user.status = User.Status.SUSPENDED
        user.is_active = False
        user.save(update_fields=['status', 'is_active'])
        profile = getattr(user, 'seller_profile', None)
        if profile:
            profile.verification_status = SellerProfile.VerificationStatus.SUSPENDED
            profile.save(update_fields=['verification_status'])
        notify_user(user, 'Account Suspended', reason or 'Your account has been suspended.', 'account')
    elif action in ('deactivate', 'deactivated'):
        user.status = User.Status.DEACTIVATED
        user.is_active = False
        user.save(update_fields=['status', 'is_active'])
    else:
        return Response({'detail': f'Invalid action: {action}'}, status=status.HTTP_400_BAD_REQUEST)

    log_audit(request.user, f'admin_user_{action}', 'User', user.id, {'reason': reason}, request)
    return Response(UserSerializer(user).data, status=status.HTTP_200_OK)
