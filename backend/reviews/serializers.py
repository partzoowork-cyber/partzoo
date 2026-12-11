from rest_framework import serializers
from catalog.serializers import ProductListSerializer
from .models import Review, SellerReview, SupportTicket, WishlistItem


class ReviewSerializer(serializers.ModelSerializer):
    user_name = serializers.CharField(source='user.name', read_only=True)
    product_name = serializers.CharField(source='product.name', read_only=True)

    class Meta:
        model = Review
        fields = [
            'id', 'user', 'user_name', 'product', 'product_name',
            'rating', 'title', 'comment', 'seller_reply', 'seller_replied_at',
            'is_approved', 'is_flagged', 'moderation_note', 'created_at',
        ]
        read_only_fields = ['id', 'user', 'seller_reply', 'seller_replied_at', 'is_approved', 'is_flagged', 'moderation_note', 'created_at']


class SellerReviewSerializer(serializers.ModelSerializer):
    user_name = serializers.CharField(source='user.name', read_only=True)
    user_role = serializers.CharField(source='user.role', read_only=True)
    seller_name = serializers.CharField(source='seller.business_name', read_only=True)
    seller_type = serializers.CharField(source='seller.seller_type', read_only=True)

    class Meta:
        model = SellerReview
        fields = [
            'id', 'user', 'user_name', 'user_role', 'seller', 'seller_name', 'seller_type',
            'rating', 'title', 'comment', 'seller_reply', 'seller_replied_at',
            'is_approved', 'is_flagged', 'moderation_note', 'created_at',
        ]
        read_only_fields = ['id', 'user', 'seller_reply', 'seller_replied_at', 'is_approved', 'is_flagged', 'moderation_note', 'created_at']


class WishlistItemSerializer(serializers.ModelSerializer):
    product_detail = ProductListSerializer(source='product', read_only=True)

    class Meta:
        model = WishlistItem
        fields = ['id', 'product', 'product_detail', 'created_at']
        read_only_fields = ['id', 'created_at']


class SupportTicketSerializer(serializers.ModelSerializer):
    user_name = serializers.CharField(source='user.name', read_only=True)
    user_email = serializers.EmailField(source='user.email', read_only=True)

    class Meta:
        model = SupportTicket
        fields = [
            'id', 'user', 'user_name', 'user_email', 'subject', 'category',
            'message', 'status', 'admin_reply', 'created_at', 'updated_at',
        ]
        read_only_fields = ['id', 'user', 'created_at', 'updated_at']
