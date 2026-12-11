from django.db.models import Q
from django.utils import timezone
from rest_framework import generics, status, viewsets
from rest_framework.decorators import api_view, permission_classes
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.permissions import AllowAny
from rest_framework.response import Response

from catalog.models import Category, Product
from catalog.serializers import CategorySerializer, ProductListSerializer
from core.permissions import IsActiveAdmin
from reports.services import log_audit
from sellers.models import SellerProfile
from sellers.serializers import PublicSellerSerializer

from .models import Announcement, Banner, CMSPage, FAQ, PlatformSetting, PublishStatus
from .serializers import (
    AnnouncementSerializer,
    BannerSerializer,
    CMSPageSerializer,
    FAQSerializer,
    PlatformSettingSerializer,
)


def _live_filter(qs):
    now = timezone.now()
    return qs.filter(
        Q(status=PublishStatus.PUBLISHED)
        | Q(status=PublishStatus.SCHEDULED, publish_at__lte=now)
    ).filter(Q(expire_at__isnull=True) | Q(expire_at__gte=now))


@api_view(['GET'])
@permission_classes([AllowAny])
def public_home_feed(request):
    """CMS-driven home payload: live banners, announcements, featured categories/products/sellers."""
    banners = _live_filter(Banner.objects.all()).order_by('sort_order', '-created_at')
    announcements_qs = _live_filter(Announcement.objects.all()).order_by('-created_at')
    role = request.user.role if request.user.is_authenticated else 'user'
    announcements = [a for a in announcements_qs if not a.target_roles or role in a.target_roles][:5]

    featured_categories = Category.objects.filter(is_active=True, is_featured=True)[:10]
    featured_products = (
        Product.objects.select_related('seller', 'category', 'brand')
        .prefetch_related('images', 'compatibilities__vehicle_make', 'compatibilities__vehicle_model')
        .filter(
            is_active=True,
            is_featured=True,
            approval_status=Product.ApprovalStatus.APPROVED,
            seller__verification_status='approved',
        )[:12]
    )
    featured_sellers = SellerProfile.objects.filter(
        verification_status='approved', is_featured=True, user__is_active=True
    )[:8]
    settings_obj = PlatformSetting.get_solo()

    return Response({
        'banners': BannerSerializer(banners, many=True, context={'request': request}).data,
        'announcements': AnnouncementSerializer(announcements, many=True).data,
        'featured_categories': CategorySerializer(featured_categories, many=True, context={'request': request}).data,
        'featured_products': ProductListSerializer(featured_products, many=True, context={'request': request}).data,
        'featured_sellers': PublicSellerSerializer(featured_sellers, many=True, context={'request': request}).data,
        'platform': {
            'name': settings_obj.platform_name,
            'currency_symbol': settings_obj.currency_symbol,
            'support_email': settings_obj.support_email,
            'support_phone': settings_obj.support_phone,
        },
    })


@api_view(['GET'])
@permission_classes([AllowAny])
def public_cms_page(request, slug):
    try:
        page = CMSPage.objects.get(slug=slug, status=PublishStatus.PUBLISHED)
    except CMSPage.DoesNotExist:
        return Response({'detail': 'Page not found.'}, status=status.HTTP_404_NOT_FOUND)
    return Response(CMSPageSerializer(page).data)


class PublicFAQListView(generics.ListAPIView):
    permission_classes = [AllowAny]
    serializer_class = FAQSerializer
    pagination_class = None

    def get_queryset(self):
        return FAQ.objects.filter(status=PublishStatus.PUBLISHED)


@api_view(['GET'])
@permission_classes([AllowAny])
def public_company_policies(request):
    """Returns published Terms, Privacy, Partner Policies, FAQs, Announcements, and Company/Platform details."""
    pages = CMSPage.objects.filter(status=PublishStatus.PUBLISHED).order_by('slug')
    faqs = FAQ.objects.filter(status=PublishStatus.PUBLISHED)
    announcements_qs = _live_filter(Announcement.objects.all()).order_by('-created_at')
    role = request.user.role if request.user.is_authenticated else 'user'
    announcements = [a for a in announcements_qs if not a.target_roles or role in a.target_roles][:10]
    s = PlatformSetting.get_solo()

    return Response({
        'company': {
            'platform_name': s.platform_name,
            'support_email': s.support_email,
            'support_phone': s.support_phone,
            'currency_code': s.currency_code,
            'currency_symbol': s.currency_symbol,
            'default_commission_percent': float(s.default_commission_percent),
            'tax_rate_percent': float(s.tax_rate_percent),
            'default_delivery_fee': float(s.default_delivery_fee),
            'free_delivery_threshold': float(s.free_delivery_threshold),
            'enabled_payment_methods': s.enabled_payment_methods,
            'require_product_approval': s.require_product_approval,
        },
        'pages': CMSPageSerializer(pages, many=True).data,
        'faqs': FAQSerializer(faqs, many=True).data,
        'announcements': AnnouncementSerializer(announcements, many=True).data,
    })


# ---- Admin CMS & Platform Settings ----

class AdminBannerViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = BannerSerializer
    queryset = Banner.objects.all()
    parser_classes = [JSONParser, MultiPartParser, FormParser]


class AdminCMSPageViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = CMSPageSerializer
    queryset = CMSPage.objects.all()

    def perform_create(self, serializer):
        serializer.save(updated_by=self.request.user)

    def perform_update(self, serializer):
        serializer.save(updated_by=self.request.user)


class AdminFAQViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = FAQSerializer
    queryset = FAQ.objects.all()


class AdminAnnouncementViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = AnnouncementSerializer
    queryset = Announcement.objects.all()


@api_view(['GET', 'PATCH'])
@permission_classes([IsActiveAdmin])
def admin_platform_settings(request):
    settings_obj = PlatformSetting.get_solo()
    if request.method == 'GET':
        return Response(PlatformSettingSerializer(settings_obj).data)
    serializer = PlatformSettingSerializer(settings_obj, data=request.data, partial=True)
    serializer.is_valid(raise_exception=True)
    serializer.save()
    log_audit(request.user, 'admin_update_settings', 'PlatformSetting', settings_obj.id, request.data, request)
    return Response(serializer.data)
