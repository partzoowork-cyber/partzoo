from django.db.models import Count, F, Sum
from django.utils import timezone
from rest_framework import generics, status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.permissions import AllowAny
from rest_framework.response import Response

from accounts.models import User
from catalog.models import Product
from core.permissions import IsActiveAdmin, IsSeller, IsVerifiedSeller
from notifications.services import notify_user
from orders.models import SellerOrder
from reports.services import log_audit

from .models import SellerDocument, SellerProfile
from .serializers import PublicSellerSerializer, SellerDocumentSerializer, SellerProfileSerializer


class PublicSellerListView(generics.ListAPIView):
    permission_classes = [AllowAny]
    serializer_class = PublicSellerSerializer

    def get_queryset(self):
        qs = SellerProfile.objects.filter(
            verification_status=SellerProfile.VerificationStatus.APPROVED,
            user__is_active=True,
        ).order_by('-is_featured', '-rating_avg')
        seller_type = self.request.query_params.get('seller_type')
        featured = self.request.query_params.get('featured')
        city = self.request.query_params.get('city')
        if seller_type in ('dealer', 'workshop'):
            qs = qs.filter(seller_type=seller_type)
        if featured == 'true':
            qs = qs.filter(is_featured=True)
        if city:
            qs = qs.filter(city__icontains=city)
        return qs


class PublicSellerDetailView(generics.RetrieveAPIView):
    permission_classes = [AllowAny]
    serializer_class = PublicSellerSerializer

    def get_queryset(self):
        return SellerProfile.objects.filter(
            verification_status=SellerProfile.VerificationStatus.APPROVED,
            user__is_active=True,
        )


class SellerOwnProfileView(generics.RetrieveUpdateAPIView):
    permission_classes = [IsSeller]
    serializer_class = SellerProfileSerializer
    parser_classes = [JSONParser, MultiPartParser, FormParser]

    def get_object(self):
        profile, _ = SellerProfile.objects.get_or_create(
            user=self.request.user,
            defaults={
                'seller_type': self.request.user.role,
                'business_name': self.request.user.business_name or self.request.user.name,
                'contact_phone': self.request.user.phone_number,
                'contact_email': self.request.user.email,
            },
        )
        return profile


class SellerDocumentListCreateView(generics.ListCreateAPIView):
    permission_classes = [IsSeller]
    serializer_class = SellerDocumentSerializer
    parser_classes = [MultiPartParser, FormParser]

    def get_queryset(self):
        return SellerDocument.objects.filter(seller=self.request.user.seller_profile)

    def perform_create(self, serializer):
        serializer.save(seller=self.request.user.seller_profile)


class SellerDocumentDeleteView(generics.DestroyAPIView):
    permission_classes = [IsSeller]

    def get_queryset(self):
        return SellerDocument.objects.filter(seller=self.request.user.seller_profile)


@api_view(['GET'])
@permission_classes([IsVerifiedSeller])
def seller_dashboard(request):
    seller = request.user.seller_profile
    products = Product.objects.filter(seller=seller)
    orders = SellerOrder.objects.filter(seller=seller)

    revenue_agg = orders.exclude(status__in=['cancelled', 'refunded']).aggregate(
        gross_sales=Sum('subtotal'),
        net_payout=Sum('seller_payout'),
        commission_paid=Sum('commission_amount'),
    )
    status_counts = {
        row['status']: row['count']
        for row in orders.values('status').annotate(count=Count('id'))
    }
    low_stock_products = list(
        products.filter(is_active=True, stock_quantity__lte=F('low_stock_threshold')).values(
            'id', 'name', 'sku', 'stock_quantity', 'low_stock_threshold'
        )[:15]
    )
    top_products = list(
        products.order_by('-rating_avg', '-views_count').values(
            'id', 'name', 'sku', 'effective_price', 'stock_quantity', 'rating_avg', 'views_count'
        )[:5]
    )

    return Response({
        'seller': {
            'id': seller.id,
            'business_name': seller.business_name,
            'seller_type': seller.seller_type,
            'verification_status': seller.verification_status,
            'rating_avg': float(seller.rating_avg),
            'rating_count': seller.rating_count,
        },
        'metrics': {
            'total_products': products.count(),
            'active_products': products.filter(is_active=True, approval_status='approved').count(),
            'low_stock_count': len(low_stock_products),
            'out_of_stock_count': products.filter(stock_quantity=0).count(),
            'total_orders': orders.count(),
            'pending_fulfillment': orders.filter(status__in=['confirmed', 'processing']).count(),
            'gross_sales': float(revenue_agg['gross_sales'] or 0),
            'net_payout': float(revenue_agg['net_payout'] or 0),
            'commission_paid': float(revenue_agg['commission_paid'] or 0),
        },
        'orders_by_status': status_counts,
        'low_stock_alerts': low_stock_products,
        'top_products': top_products,
    })


# ---- Admin Seller KYC & Management ----

class AdminSellerListView(generics.ListAPIView):
    permission_classes = [IsActiveAdmin]
    serializer_class = SellerProfileSerializer

    def get_queryset(self):
        qs = SellerProfile.objects.select_related('user').prefetch_related('documents').order_by('-created_at')
        seller_type = self.request.query_params.get('seller_type')
        v_status = self.request.query_params.get('verification_status')
        if seller_type in ('dealer', 'workshop'):
            qs = qs.filter(seller_type=seller_type)
        if v_status and v_status != 'all':
            qs = qs.filter(verification_status=v_status)
        return qs


@api_view(['POST'])
@permission_classes([IsActiveAdmin])
def admin_verify_seller(request, seller_id):
    try:
        seller = SellerProfile.objects.select_related('user').get(id=seller_id)
    except SellerProfile.DoesNotExist:
        return Response({'detail': 'Seller profile not found.'}, status=status.HTTP_404_NOT_FOUND)

    action = (request.data.get('action') or '').lower().strip()
    reason = request.data.get('reason', '')

    if action == 'approve':
        seller.verification_status = SellerProfile.VerificationStatus.APPROVED
        seller.verified_by = request.user
        seller.verified_at = timezone.now()
        seller.rejection_reason = ''
        seller.save()
        seller.documents.filter(status='pending').update(status='approved')
        seller.user.status = User.Status.ACTIVE
        seller.user.is_active = True
        seller.user.save(update_fields=['status', 'is_active'])
        notify_user(seller.user, 'Seller Account Verified', f'{seller.business_name} is now verified and can list spare parts.', 'account')
    elif action == 'reject':
        seller.verification_status = SellerProfile.VerificationStatus.REJECTED
        seller.rejection_reason = reason
        seller.save()
        seller.documents.filter(status='pending').update(status='rejected', review_note=reason)
        seller.user.status = User.Status.REJECTED
        seller.user.is_active = False
        seller.user.save(update_fields=['status', 'is_active'])
        notify_user(seller.user, 'Verification Rejected', reason or 'Your seller verification was rejected.', 'account')
    elif action == 'suspend':
        seller.verification_status = SellerProfile.VerificationStatus.SUSPENDED
        seller.rejection_reason = reason
        seller.save()
        seller.user.status = User.Status.SUSPENDED
        seller.user.is_active = False
        seller.user.save(update_fields=['status', 'is_active'])
        notify_user(seller.user, 'Seller Account Suspended', reason or 'Your seller account has been suspended.', 'account')
    elif action == 'toggle_featured':
        seller.is_featured = not seller.is_featured
        seller.save(update_fields=['is_featured'])
    else:
        return Response({'detail': f'Unsupported action: {action}'}, status=status.HTTP_400_BAD_REQUEST)

    log_audit(request.user, f'admin_seller_{action}', 'SellerProfile', seller.id, {'reason': reason}, request)
    return Response(SellerProfileSerializer(seller).data)
