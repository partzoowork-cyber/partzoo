from rest_framework import serializers
from .models import SellerDocument, SellerProfile


class SellerDocumentSerializer(serializers.ModelSerializer):
    class Meta:
        model = SellerDocument
        fields = ['id', 'document_type', 'title', 'file', 'status', 'review_note', 'uploaded_at']
        read_only_fields = ['id', 'status', 'review_note', 'uploaded_at']


class SellerProfileSerializer(serializers.ModelSerializer):
    user_email = serializers.EmailField(source='user.email', read_only=True)
    user_name = serializers.CharField(source='user.name', read_only=True)
    documents = SellerDocumentSerializer(many=True, read_only=True)
    product_count = serializers.IntegerField(source='products.count', read_only=True)

    class Meta:
        model = SellerProfile
        fields = [
            'id', 'user_id', 'user_name', 'user_email', 'seller_type', 'business_name', 'slug',
            'description', 'logo', 'address', 'city', 'state', 'postal_code',
            'contact_phone', 'contact_email', 'business_hours', 'delivery_info',
            'delivery_fee', 'free_delivery_threshold', 'gst_or_tax_id',
            'verification_status', 'verified_at', 'rejection_reason',
            'rating_avg', 'rating_count', 'is_featured', 'low_stock_threshold',
            'product_count', 'documents', 'created_at', 'updated_at',
        ]
        read_only_fields = [
            'id', 'user_id', 'seller_type', 'slug', 'verification_status',
            'verified_at', 'rejection_reason', 'rating_avg', 'rating_count',
            'is_featured', 'created_at', 'updated_at',
        ]


class PublicSellerSerializer(serializers.ModelSerializer):
    is_open = serializers.SerializerMethodField()
    open_status_label = serializers.SerializerMethodField()
    accepting_bookings = serializers.SerializerMethodField()

    class Meta:
        model = SellerProfile
        fields = [
            'id', 'seller_type', 'business_name', 'slug', 'description', 'logo',
            'city', 'state', 'business_hours', 'delivery_info', 'delivery_fee',
            'free_delivery_threshold', 'rating_avg', 'rating_count', 'is_featured',
            'is_open', 'open_status_label', 'accepting_bookings',
        ]

    def _get_setting(self, obj):
        if obj.seller_type != SellerProfile.SellerType.WORKSHOP:
            return None
        try:
            from bookings.models import WorkshopBookingSetting
            return WorkshopBookingSetting.get_for_workshop(obj)
        except Exception:
            return None

    def get_is_open(self, obj) -> bool | None:
        s = self._get_setting(obj)
        return s.get_open_status()['is_open'] if s else None

    def get_open_status_label(self, obj) -> str | None:
        s = self._get_setting(obj)
        return s.get_open_status()['status_label'] if s else None

    def get_accepting_bookings(self, obj) -> bool:
        s = self._get_setting(obj)
        return bool(s.accepting_bookings) if s else False
