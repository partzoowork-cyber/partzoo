from rest_framework import status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from django.utils import timezone
from datetime import timedelta
from django.contrib.auth import authenticate
from rest_framework_simplejwt.tokens import RefreshToken

from .models import User
from .serializers import SignupSerializer, VerifyOTPSerializer, LoginSerializer, UserSerializer
from .utils import generate_otp, send_otp_email

def get_tokens_for_user(user):
    refresh = RefreshToken.for_user(user)
    # The frontend expects 'sub' and 'role'
    refresh['sub'] = user.email
    refresh['role'] = user.role
    
    return {
        'access_token': str(refresh.access_token),
        'token_type': 'bearer',
        'role': user.role
    }

@api_view(['POST'])
@permission_classes([AllowAny])
def signup(request):
    serializer = SignupSerializer(data=request.data)
    if serializer.is_valid():
        email = serializer.validated_data['email']
        if User.objects.filter(email=email).exists():
            return Response({"detail": "Email already registered"}, status=status.HTTP_400_BAD_REQUEST)
        
        status_val = "pending_admin"
        otp_val = None
        otp_expires = None
        
        role = serializer.validated_data.get('role', 'User')
        
        if role == "User":
            status_val = "pending_otp"
            otp_val = generate_otp()
            otp_expires = timezone.now() + timedelta(minutes=10)
            send_otp_email(email, otp_val)
            
        user = User.objects.create_user(
            email=email,
            password=serializer.validated_data['password'],
            name=serializer.validated_data['name'],
            phone_number=serializer.validated_data.get('phone_number', ''),
            role=role,
            business_name=serializer.validated_data.get('business_name', ''),
            status=status_val,
            otp=otp_val,
            otp_expires_at=otp_expires
        )
        
        user_data = UserSerializer(user).data
        return Response(user_data, status=status.HTTP_201_CREATED)
    
    return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

@api_view(['POST'])
@permission_classes([AllowAny])
def verify_otp(request):
    serializer = VerifyOTPSerializer(data=request.data)
    if serializer.is_valid():
        email = serializer.validated_data['email']
        otp = serializer.validated_data['otp']
        
        try:
            user = User.objects.get(email=email)
        except User.DoesNotExist:  # type: ignore
            return Response({"detail": "User not found"}, status=status.HTTP_404_NOT_FOUND)
            
        if user.status != "pending_otp":
            return Response({"detail": "User is not pending OTP verification"}, status=status.HTTP_400_BAD_REQUEST)
            
        if user.otp != otp:
            return Response({"detail": "Invalid OTP"}, status=status.HTTP_400_BAD_REQUEST)
            
        if not user.otp_expires_at or user.otp_expires_at < timezone.now():
            return Response({"detail": "OTP expired"}, status=status.HTTP_400_BAD_REQUEST)
            
        user.status = "active"
        user.otp = None
        user.otp_expires_at = None
        user.save()
        
        return Response(get_tokens_for_user(user), status=status.HTTP_200_OK)
        
    return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)

@api_view(['POST'])
@permission_classes([AllowAny])
def login(request):
    serializer = LoginSerializer(data=request.data)
    if serializer.is_valid():
        email = serializer.validated_data['email']
        password = serializer.validated_data['password']
        
        user = authenticate(email=email, password=password)
        if not user:
            return Response({"detail": "Incorrect email or password"}, status=status.HTTP_400_BAD_REQUEST)
            
        if user.status == "pending_otp":
            return Response({"detail": "Please verify your email via OTP first"}, status=status.HTTP_403_FORBIDDEN)
            
        if user.status == "pending_admin":
            return Response({"detail": "Your account is pending admin verification"}, status=status.HTTP_403_FORBIDDEN)
            
        return Response(get_tokens_for_user(user), status=status.HTTP_200_OK)
        
    return Response(serializer.errors, status=status.HTTP_400_BAD_REQUEST)
