from django.db.models import Count
from django.utils import timezone
from rest_framework import generics, status, viewsets
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response

from catalog.models import Product
from core.permissions import CanPurchaseParts, IsActiveAdmin, IsActiveUser, IsVerifiedSeller
from notifications.services import notify_user
from orders.models import OrderItem, SellerOrder
from reports.services import log_audit
from sellers.models import SellerProfile
from sellers.serializers import PublicSellerSerializer

from .models import Review, SellerReview, SupportTicket, WishlistItem
from .serializers import ReviewSerializer, SellerReviewSerializer, SupportTicketSerializer, WishlistItemSerializer


class ProductReviewListView(generics.ListAPIView):
    permission_classes = [AllowAny]
    serializer_class = ReviewSerializer

    def get_queryset(self):
        return Review.objects.filter(
            product_id=self.kwargs['product_id'], is_approved=True
        ).select_related('user', 'product')


@api_view(['POST'])
@permission_classes([CanPurchaseParts])
def create_review(request):
    product_id = request.data.get('product')
    try:
        product = Product.objects.select_related('seller__user').get(id=product_id)
    except Product.DoesNotExist:
        return Response({'detail': 'Product not found.'}, status=status.HTTP_404_NOT_FOUND)

    delivered_item = OrderItem.objects.filter(
        product=product,
        seller_order__order__user=request.user,
        seller_order__status=SellerOrder.Status.DELIVERED,
    ).first()
    if not delivered_item:
        return Response(
            {'detail': 'You can only review products from your delivered orders.'},
            status=status.HTTP_403_FORBIDDEN,
        )

    if Review.objects.filter(user=request.user, product=product).exists():
        return Response({'detail': 'You have already reviewed this product.'}, status=status.HTTP_400_BAD_REQUEST)

    serializer = ReviewSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    review = serializer.save(user=request.user, order_item=delivered_item)
    notify_user(
        product.seller.user,
        f'New {review.rating}★ Product Review',
        f'{request.user.name} rated "{product.name}" {review.rating}/5.',
        'system',
        {'review_id': review.id, 'product_id': product.id},
    )
    return Response(serializer.data, status=status.HTTP_201_CREATED)


# ---- Direct Dealer & Workshop Reviews ----

@api_view(['GET'])
@permission_classes([AllowAny])
def public_seller_reviews(request, seller_id):
    """Public profile + rating breakdown + verified reviews for a Dealer or Workshop."""
    try:
        seller = SellerProfile.objects.get(id=seller_id, verification_status='approved')
    except SellerProfile.DoesNotExist:
        return Response({'detail': 'Dealer or Workshop not found.'}, status=status.HTTP_404_NOT_FOUND)

    s_reviews = SellerReview.objects.filter(seller=seller, is_approved=True).select_related('user', 'seller')
    p_reviews = Review.objects.filter(product__seller=seller, is_approved=True).select_related('user', 'product')

    # Rating breakdown (5 down to 1)
    breakdown = {str(i): 0 for i in range(1, 6)}
    for row in s_reviews.values('rating').annotate(c=Count('id')):
        breakdown[str(row['rating'])] += row['c']
    for row in p_reviews.values('rating').annotate(c=Count('id')):
        breakdown[str(row['rating'])] += row['c']

    can_review = False
    if request.user.is_authenticated and request.user.role in ('user', 'workshop'):
        has_delivered = SellerOrder.objects.filter(
            seller=seller, order__user=request.user, status=SellerOrder.Status.DELIVERED
        ).exists()
        already = SellerReview.objects.filter(seller=seller, user=request.user).exists()
        can_review = has_delivered and not already

    return Response({
        'seller': PublicSellerSerializer(seller, context={'request': request}).data,
        'rating_breakdown': breakdown,
        'can_review': can_review,
        'seller_reviews': SellerReviewSerializer(s_reviews, many=True).data,
        'product_reviews': ReviewSerializer(p_reviews[:20], many=True).data,
    })


@api_view(['POST'])
@permission_classes([CanPurchaseParts])
def create_seller_review(request):
    seller_id = request.data.get('seller')
    try:
        seller = SellerProfile.objects.select_related('user').get(id=seller_id, verification_status='approved')
    except SellerProfile.DoesNotExist:
        return Response({'detail': 'Dealer or Workshop not found.'}, status=status.HTTP_404_NOT_FOUND)

    if seller.user_id == request.user.id:
        return Response({'detail': 'You cannot review your own business.'}, status=status.HTTP_400_BAD_REQUEST)

    delivered_so = SellerOrder.objects.filter(
        seller=seller,
        order__user=request.user,
        status=SellerOrder.Status.DELIVERED,
    ).first()
    if not delivered_so:
        return Response(
            {'detail': f'You can only review this {seller.seller_type} after an order from them is delivered.'},
            status=status.HTTP_403_FORBIDDEN,
        )

    if SellerReview.objects.filter(user=request.user, seller=seller).exists():
        return Response({'detail': 'You have already reviewed this seller.'}, status=status.HTTP_400_BAD_REQUEST)

    serializer = SellerReviewSerializer(data=request.data)
    serializer.is_valid(raise_exception=True)
    review = serializer.save(user=request.user, seller_order=delivered_so)
    notify_user(
        seller.user,
        f'New {review.rating}★ Store Review',
        f'{request.user.name} left a {review.rating}/5 review for {seller.business_name}.',
        'system',
        {'seller_review_id': review.id},
    )
    return Response(serializer.data, status=status.HTTP_201_CREATED)


@api_view(['GET'])
@permission_classes([IsVerifiedSeller])
def seller_own_reviews(request):
    """Lets Dealers and Workshops view all customer reviews for their store/workshop and products."""
    seller = request.user.seller_profile
    s_reviews = SellerReview.objects.filter(seller=seller).select_related('user', 'seller')
    p_reviews = Review.objects.filter(product__seller=seller).select_related('user', 'product')
    return Response({
        'rating_avg': float(seller.rating_avg),
        'rating_count': seller.rating_count,
        'seller_reviews': SellerReviewSerializer(s_reviews, many=True).data,
        'product_reviews': ReviewSerializer(p_reviews, many=True).data,
    })


@api_view(['POST'])
@permission_classes([IsVerifiedSeller])
def seller_reply_to_review(request, review_type, review_id):
    """Lets Dealers and Workshops post a reply to a store review or product review."""
    reply_text = str(request.data.get('reply', '')).strip()
    if not reply_text:
        return Response({'detail': 'Reply text is required.'}, status=status.HTTP_400_BAD_REQUEST)

    seller = request.user.seller_profile
    if review_type == 'seller':
        try:
            rev = SellerReview.objects.get(id=review_id, seller=seller)
        except SellerReview.DoesNotExist:
            return Response({'detail': 'Review not found.'}, status=status.HTTP_404_NOT_FOUND)
        rev.seller_reply = reply_text
        rev.seller_replied_at = timezone.now()
        rev.save(update_fields=['seller_reply', 'seller_replied_at'])
        return Response(SellerReviewSerializer(rev).data)
    elif review_type == 'product':
        try:
            rev = Review.objects.get(id=review_id, product__seller=seller)
        except Review.DoesNotExist:
            return Response({'detail': 'Product review not found.'}, status=status.HTTP_404_NOT_FOUND)
        rev.seller_reply = reply_text
        rev.seller_replied_at = timezone.now()
        rev.save(update_fields=['seller_reply', 'seller_replied_at'])
        return Response(ReviewSerializer(rev).data)
    return Response({'detail': 'Invalid review_type. Use "seller" or "product".'}, status=status.HTTP_400_BAD_REQUEST)


# ---- Wishlist & Support ----

class WishlistListCreateView(generics.ListCreateAPIView):
    permission_classes = [CanPurchaseParts]
    serializer_class = WishlistItemSerializer

    def get_queryset(self):
        return WishlistItem.objects.filter(user=self.request.user).select_related(
            'product__seller', 'product__brand', 'product__category'
        ).prefetch_related('product__images')

    def create(self, request, *args, **kwargs):
        product_id = request.data.get('product')
        try:
            product = Product.objects.get(id=product_id, is_active=True)
        except Product.DoesNotExist:
            return Response({'detail': 'Product not found.'}, status=status.HTTP_404_NOT_FOUND)
        item, created = WishlistItem.objects.get_or_create(user=request.user, product=product)
        return Response(
            WishlistItemSerializer(item, context={'request': request}).data,
            status=status.HTTP_201_CREATED if created else status.HTTP_200_OK,
        )


@api_view(['DELETE'])
@permission_classes([CanPurchaseParts])
def remove_wishlist_product(request, product_id):
    WishlistItem.objects.filter(user=request.user, product_id=product_id).delete()
    return Response({'detail': 'Removed from wishlist.'})


class UserSupportTicketListCreateView(generics.ListCreateAPIView):
    permission_classes = [IsActiveUser]
    serializer_class = SupportTicketSerializer

    def get_queryset(self):
        return SupportTicket.objects.filter(user=self.request.user)

    def perform_create(self, serializer):
        serializer.save(user=self.request.user)


# ---- Admin Moderation ----

class AdminReviewViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = ReviewSerializer
    queryset = Review.objects.select_related('user', 'product').all()

    def perform_update(self, serializer):
        review = serializer.save()
        log_audit(self.request.user, 'admin_moderate_review', 'Review', review.id, {'is_approved': review.is_approved}, self.request)


class AdminSellerReviewViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = SellerReviewSerializer
    queryset = SellerReview.objects.select_related('user', 'seller').all()

    def perform_update(self, serializer):
        review = serializer.save()
        log_audit(self.request.user, 'admin_moderate_seller_review', 'SellerReview', review.id, {'is_approved': review.is_approved}, self.request)


class AdminSupportTicketViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = SupportTicketSerializer
    queryset = SupportTicket.objects.select_related('user').all()
