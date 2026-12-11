from decimal import Decimal
from django.db.models import F, Q
from rest_framework import generics, status, viewsets
from rest_framework.decorators import api_view, permission_classes
from rest_framework.parsers import FormParser, JSONParser, MultiPartParser
from rest_framework.permissions import AllowAny
from rest_framework.response import Response

from cms.models import PlatformSetting
from core.permissions import IsActiveAdmin, IsVerifiedSeller
from notifications.services import notify_user
from reports.models import SearchLog
from reports.services import log_audit

from .models import Brand, Category, Product, ProductImage
from .serializers import (
    BrandSerializer,
    CategorySerializer,
    ProductImageSerializer,
    ProductListSerializer,
    SellerProductWriteSerializer,
)


def _published_products_qs():
    return (
        Product.objects.select_related('seller', 'category', 'brand')
        .prefetch_related('images', 'compatibilities__vehicle_make', 'compatibilities__vehicle_model')
        .filter(
            is_active=True,
            approval_status=Product.ApprovalStatus.APPROVED,
            seller__verification_status='approved',
            seller__user__is_active=True,
        )
    )


class PublicCategoryListView(generics.ListAPIView):
    permission_classes = [AllowAny]
    serializer_class = CategorySerializer
    pagination_class = None

    def get_queryset(self):
        qs = Category.objects.filter(is_active=True)
        if self.request.query_params.get('featured') == 'true':
            qs = qs.filter(is_featured=True)
        return qs


class PublicBrandListView(generics.ListAPIView):
    permission_classes = [AllowAny]
    serializer_class = BrandSerializer
    pagination_class = None

    def get_queryset(self):
        return Brand.objects.filter(is_active=True)


class PublicProductListView(generics.ListAPIView):
    permission_classes = [AllowAny]
    serializer_class = ProductListSerializer

    def get_queryset(self):
        qs = _published_products_qs()
        p = self.request.query_params

        q = (p.get('q') or p.get('search') or '').strip()
        if q:
            qs = qs.filter(
                Q(name__icontains=q)
                | Q(description__icontains=q)
                | Q(sku__icontains=q)
                | Q(brand__name__icontains=q)
                | Q(category__name__icontains=q)
                | Q(compatibilities__vehicle_make__name__icontains=q)
                | Q(compatibilities__vehicle_model__name__icontains=q)
            ).distinct()

        if p.get('category'):
            qs = qs.filter(category_id=p['category'])
        if p.get('brand'):
            qs = qs.filter(brand_id=p['brand'])
        if p.get('seller'):
            qs = qs.filter(seller_id=p['seller'])
        if p.get('seller_type') in ('dealer', 'workshop'):
            qs = qs.filter(seller__seller_type=p['seller_type'])
        if p.get('condition'):
            qs = qs.filter(condition=p['condition'])
        if p.get('city'):
            qs = qs.filter(seller__city__icontains=p['city'])
        if p.get('in_stock') == 'true':
            qs = qs.filter(stock_quantity__gt=0)
        if p.get('featured') == 'true':
            qs = qs.filter(is_featured=True)
        if p.get('min_price'):
            try:
                qs = qs.filter(effective_price__gte=Decimal(p['min_price']))
            except Exception:
                pass
        if p.get('max_price'):
            try:
                qs = qs.filter(effective_price__lte=Decimal(p['max_price']))
            except Exception:
                pass
        if p.get('min_rating'):
            try:
                qs = qs.filter(rating_avg__gte=Decimal(p['min_rating']))
            except Exception:
                pass
        if p.get('make'):
            qs = qs.filter(compatibilities__vehicle_make_id=p['make']).distinct()
        if p.get('model'):
            qs = qs.filter(compatibilities__vehicle_model_id=p['model']).distinct()
        if p.get('year'):
            try:
                yr = int(p['year'])
                qs = qs.filter(
                    compatibilities__year_from__lte=yr,
                    compatibilities__year_to__gte=yr,
                ).distinct()
            except ValueError:
                pass

        sort = p.get('sort', 'relevance')
        if sort == 'price_asc':
            qs = qs.order_by('effective_price')
        elif sort == 'price_desc':
            qs = qs.order_by('-effective_price')
        elif sort == 'rating':
            qs = qs.order_by('-rating_avg', '-rating_count')
        elif sort == 'newest':
            qs = qs.order_by('-created_at')
        else:
            qs = qs.order_by('-is_featured', '-rating_avg', '-created_at')

        if q:
            SearchLog.objects.create(
                user=self.request.user if self.request.user.is_authenticated else None,
                query=q[:300],
                filters={k: v for k, v in p.items() if k not in ('page', 'page_size')},
                results_count=qs.count(),
                used_ai=False,
            )
        return qs


class PublicProductDetailView(generics.RetrieveAPIView):
    permission_classes = [AllowAny]
    serializer_class = ProductListSerializer

    def get_queryset(self):
        return _published_products_qs()

    def retrieve(self, request, *args, **kwargs):
        instance = self.get_object()
        Product.objects.filter(pk=instance.pk).update(views_count=F('views_count') + 1)
        instance.refresh_from_db()
        return Response(self.get_serializer(instance).data)


@api_view(['GET'])
@permission_classes([AllowAny])
def compare_product_listings(request, pk):
    """Compare same or compatible spare parts offered by different verified sellers."""
    try:
        target = _published_products_qs().get(pk=pk)
    except Product.DoesNotExist:
        return Response({'detail': 'Product not found.'}, status=status.HTTP_404_NOT_FOUND)

    compat_models = list(target.compatibilities.values_list('vehicle_model_id', flat=True))
    similar_qs = _published_products_qs().exclude(pk=target.pk).filter(category=target.category)
    if compat_models:
        similar_qs = similar_qs.filter(
            Q(compatibilities__vehicle_model_id__in=compat_models) | Q(sku__iexact=target.sku)
        ).distinct()
    similar_qs = similar_qs.order_by('effective_price')[:10]

    return Response({
        'base_product': ProductListSerializer(target, context={'request': request}).data,
        'alternatives': ProductListSerializer(similar_qs, many=True, context={'request': request}).data,
    })


# ---- Seller (Dealer & Workshop) Product & Inventory Management ----

class SellerProductViewSet(viewsets.ModelViewSet):
    permission_classes = [IsVerifiedSeller]

    def get_queryset(self):
        return (
            Product.objects.filter(seller=self.request.user.seller_profile)
            .select_related('seller', 'category', 'brand')
            .prefetch_related('images', 'compatibilities__vehicle_make', 'compatibilities__vehicle_model')
        )

    def get_serializer_class(self):
        if self.action in ('create', 'update', 'partial_update'):
            return SellerProductWriteSerializer
        return ProductListSerializer

    def perform_create(self, serializer):
        settings_obj = PlatformSetting.get_solo()
        approval = (
            Product.ApprovalStatus.PENDING
            if settings_obj.require_product_approval
            else Product.ApprovalStatus.APPROVED
        )
        serializer.save(seller=self.request.user.seller_profile, approval_status=approval)

    def create(self, request, *args, **kwargs):
        serializer = self.get_serializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        self.perform_create(serializer)
        out = ProductListSerializer(serializer.instance, context={'request': request})
        return Response(out.data, status=status.HTTP_201_CREATED)

    def update(self, request, *args, **kwargs):
        partial = kwargs.pop('partial', False)
        instance = self.get_object()
        serializer = self.get_serializer(instance, data=request.data, partial=partial)
        serializer.is_valid(raise_exception=True)
        self.perform_update(serializer)
        out = ProductListSerializer(serializer.instance, context={'request': request})
        return Response(out.data)


@api_view(['POST'])
@permission_classes([IsVerifiedSeller])
def seller_upload_product_image(request, product_id):
    try:
        product = Product.objects.get(id=product_id, seller=request.user.seller_profile)
    except Product.DoesNotExist:
        return Response({'detail': 'Product not found.'}, status=status.HTTP_404_NOT_FOUND)

    image_file = request.FILES.get('image')
    if not image_file:
        return Response({'detail': 'No image file provided.'}, status=status.HTTP_400_BAD_REQUEST)

    serializer = ProductImageSerializer(data={
        'image': image_file,
        'alt_text': request.data.get('alt_text', product.name),
        'is_primary': str(request.data.get('is_primary', 'false')).lower() == 'true' or not product.images.exists(),
    })
    serializer.is_valid(raise_exception=True)
    serializer.save(product=product)
    return Response(serializer.data, status=status.HTTP_201_CREATED)


@api_view(['DELETE'])
@permission_classes([IsVerifiedSeller])
def seller_delete_product_image(request, product_id, image_id):
    deleted, _ = ProductImage.objects.filter(
        id=image_id, product_id=product_id, product__seller=request.user.seller_profile
    ).delete()
    if not deleted:
        return Response({'detail': 'Image not found.'}, status=status.HTTP_404_NOT_FOUND)
    return Response({'detail': 'Image deleted.'})


@api_view(['PATCH'])
@permission_classes([IsVerifiedSeller])
def seller_quick_stock_update(request, product_id):
    try:
        product = Product.objects.get(id=product_id, seller=request.user.seller_profile)
    except Product.DoesNotExist:
        return Response({'detail': 'Product not found.'}, status=status.HTTP_404_NOT_FOUND)

    if 'stock_quantity' in request.data:
        qty = int(request.data['stock_quantity'])
        if qty < 0:
            return Response({'detail': 'Stock quantity cannot be negative.'}, status=status.HTTP_400_BAD_REQUEST)
        product.stock_quantity = qty
    if 'price' in request.data:
        product.price = Decimal(str(request.data['price']))
    if 'discount_percent' in request.data:
        product.discount_percent = Decimal(str(request.data['discount_percent']))
    if 'is_active' in request.data:
        product.is_active = bool(request.data['is_active'])
    product.save()

    if product.is_low_stock:
        notify_user(
            request.user,
            'Low Stock Alert',
            f'{product.name} (SKU: {product.sku}) has only {product.stock_quantity} left in stock.',
            'stock',
            {'product_id': product.id},
        )
    return Response(ProductListSerializer(product, context={'request': request}).data)


# ---- Admin Catalog & Moderation ----

class AdminCategoryViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = CategorySerializer
    queryset = Category.objects.all()
    parser_classes = [JSONParser, MultiPartParser, FormParser]


class AdminBrandViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = BrandSerializer
    queryset = Brand.objects.all()
    parser_classes = [JSONParser, MultiPartParser, FormParser]


class AdminProductViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = ProductListSerializer
    queryset = Product.objects.select_related('seller', 'category', 'brand').prefetch_related('images', 'compatibilities').all()

    def get_queryset(self):
        qs = super().get_queryset()
        status_param = self.request.query_params.get('approval_status')
        search = self.request.query_params.get('search')
        if status_param and status_param != 'all':
            qs = qs.filter(approval_status=status_param)
        if search:
            qs = qs.filter(Q(name__icontains=search) | Q(sku__icontains=search) | Q(seller__business_name__icontains=search))
        return qs


@api_view(['POST'])
@permission_classes([IsActiveAdmin])
def admin_moderate_product(request, product_id):
    try:
        product = Product.objects.select_related('seller__user').get(id=product_id)
    except Product.DoesNotExist:
        return Response({'detail': 'Product not found.'}, status=status.HTTP_404_NOT_FOUND)

    action = (request.data.get('action') or '').lower().strip()
    note = request.data.get('note', '')

    if action == 'approve':
        product.approval_status = Product.ApprovalStatus.APPROVED
        product.is_active = True
    elif action == 'reject':
        product.approval_status = Product.ApprovalStatus.REJECTED
        product.is_active = False
    elif action == 'suspend':
        product.approval_status = Product.ApprovalStatus.SUSPENDED
        product.is_active = False
    elif action == 'toggle_featured':
        product.is_featured = not product.is_featured
    else:
        return Response({'detail': f'Invalid action: {action}'}, status=status.HTTP_400_BAD_REQUEST)

    product.moderation_note = note
    product.save()
    notify_user(
        product.seller.user,
        f'Listing {action.replace("_", " ").title()}',
        f'Your listing "{product.name}" was updated by Admin. {note}'.strip(),
        'system',
        {'product_id': product.id},
    )
    log_audit(request.user, f'admin_product_{action}', 'Product', product.id, {'note': note}, request)
    return Response(ProductListSerializer(product, context={'request': request}).data)
