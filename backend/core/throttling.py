from rest_framework.throttling import AnonRateThrottle, UserRateThrottle


class LoginRateThrottle(AnonRateThrottle):
    scope = 'auth_login'


class AdminLoginRateThrottle(AnonRateThrottle):
    scope = 'auth_admin_login'


class PasswordResetRateThrottle(AnonRateThrottle):
    scope = 'auth_password_reset'


class AIEndpointRateThrottle(UserRateThrottle):
    scope = 'ai_endpoint'
