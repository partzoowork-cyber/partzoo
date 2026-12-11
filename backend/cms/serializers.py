from rest_framework import serializers
from .models import Announcement, Banner, CMSPage, FAQ, PlatformSetting


class BannerSerializer(serializers.ModelSerializer):
    class Meta:
        model = Banner
        fields = [
            'id', 'title', 'subtitle', 'image', 'image_url', 'link_type', 'link_target',
            'placement', 'status', 'publish_at', 'expire_at', 'sort_order', 'created_at',
        ]


class CMSPageSerializer(serializers.ModelSerializer):
    class Meta:
        model = CMSPage
        fields = ['id', 'slug', 'title', 'content', 'status', 'publish_at', 'updated_at']


class FAQSerializer(serializers.ModelSerializer):
    class Meta:
        model = FAQ
        fields = ['id', 'category', 'question', 'answer', 'sort_order', 'status', 'created_at']


class AnnouncementSerializer(serializers.ModelSerializer):
    class Meta:
        model = Announcement
        fields = ['id', 'title', 'message', 'target_roles', 'status', 'publish_at', 'expire_at', 'created_at']


class PlatformSettingSerializer(serializers.ModelSerializer):
    class Meta:
        model = PlatformSetting
        fields = [
            'platform_name', 'currency_code', 'currency_symbol',
            'tax_rate_percent', 'service_charge_flat', 'default_commission_percent',
            'default_delivery_fee', 'free_delivery_threshold',
            'enabled_payment_methods', 'require_product_approval',
            'support_email', 'support_phone', 'updated_at',
        ]
