from rest_framework.permissions import BasePermission


def _is_active_account(user) -> bool:
    return bool(
        user
        and user.is_authenticated
        and user.is_active
        and getattr(user, 'status', '') == 'active'
    )


class IsActiveUser(BasePermission):
    message = 'Your account is not active. Please verify or contact support.'

    def has_permission(self, request, view):
        return _is_active_account(request.user)


class IsActiveAdmin(BasePermission):
    message = 'Admin privileges are required for this action.'

    def has_permission(self, request, view):
        return _is_active_account(request.user) and (
            request.user.role == 'admin' or request.user.is_superuser
        )


class IsCustomer(BasePermission):
    message = 'This action is restricted to customer accounts.'

    def has_permission(self, request, view):
        return _is_active_account(request.user) and request.user.role == 'user'


class CanPurchaseParts(BasePermission):
    message = 'Only active Customers and verified Workshops can purchase spare parts.'

    def has_permission(self, request, view):
        if not _is_active_account(request.user):
            return False
        if request.user.role == 'user':
            return True
        if request.user.role == 'workshop':
            profile = getattr(request.user, 'seller_profile', None)
            return bool(profile and profile.verification_status == 'approved')
        return False


class IsSeller(BasePermission):
    message = 'This action is restricted to Dealer or Workshop accounts.'

    def has_permission(self, request, view):
        return _is_active_account(request.user) and request.user.role in ('dealer', 'workshop')


class IsVerifiedSeller(BasePermission):
    message = 'Your Dealer/Workshop account must be verified by an Admin before selling.'

    def has_permission(self, request, view):
        if not (_is_active_account(request.user) and request.user.role in ('dealer', 'workshop')):
            return False
        profile = getattr(request.user, 'seller_profile', None)
        return bool(profile and profile.verification_status == 'approved')


class IsDealer(BasePermission):
    message = 'This action is restricted to Dealer accounts.'

    def has_permission(self, request, view):
        return _is_active_account(request.user) and request.user.role == 'dealer'


class IsWorkshop(BasePermission):
    message = 'This action is restricted to Workshop accounts.'

    def has_permission(self, request, view):
        return _is_active_account(request.user) and request.user.role == 'workshop'


class IsOwnerOrAdmin(BasePermission):
    def has_object_permission(self, request, view, obj):
        if request.user.role == 'admin' or request.user.is_superuser:
            return True
        owner = getattr(obj, 'user', None)
        return owner == request.user
