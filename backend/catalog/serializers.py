from rest_framework import serializers
from vehicles.models import VehicleMake, VehicleModel
from .models import Brand, Category, Product, ProductCompatibility, ProductImage


class CategorySerializer(serializers.ModelSerializer):
    class Meta:
        model = Category
        fields = ['id', 'name', 'slug', 'parent', 'description', 'icon_name', 'image', 'is_featured', 'sort_order', 'is_active']
        read_only_fields = ['id', 'slug']


class BrandSerializer(serializers.ModelSerializer):
    class Meta:
        model = Brand
        fields = ['id', 'name', 'slug', 'logo', 'is_active']
        read_only_fields = ['id', 'slug']


class ProductImageSerializer(serializers.ModelSerializer):
    class Meta:
        model = ProductImage
        fields = ['id', 'image', 'alt_text', 'is_primary', 'sort_order']
        read_only_fields = ['id']


class ProductCompatibilitySerializer(serializers.ModelSerializer):
    make_name = serializers.CharField(source='vehicle_make.name', read_only=True)
    model_name = serializers.CharField(source='vehicle_model.name', read_only=True)

    class Meta:
        model = ProductCompatibility
        fields = ['id', 'vehicle_make', 'make_name', 'vehicle_model', 'model_name', 'year_from', 'year_to', 'variant_notes', 'is_verified']
        read_only_fields = ['id']


class ProductListSerializer(serializers.ModelSerializer):
    seller_id = serializers.IntegerField(source='seller.id', read_only=True)
    seller_name = serializers.CharField(source='seller.business_name', read_only=True)
    seller_type = serializers.CharField(source='seller.seller_type', read_only=True)
    seller_city = serializers.CharField(source='seller.city', read_only=True)
    category_name = serializers.CharField(source='category.name', read_only=True)
    brand_name = serializers.CharField(source='brand.name', read_only=True)
    primary_image = serializers.SerializerMethodField()
    images = ProductImageSerializer(many=True, read_only=True)
    compatibilities = ProductCompatibilitySerializer(many=True, read_only=True)
    delivery_fee = serializers.SerializerMethodField()
    delivery_info = serializers.SerializerMethodField()
    in_stock = serializers.SerializerMethodField()

    class Meta:
        model = Product
        fields = [
            'id', 'name', 'slug', 'sku', 'description', 'condition',
            'price', 'discount_percent', 'effective_price',
            'stock_quantity', 'low_stock_threshold', 'in_stock', 'is_low_stock',
            'delivery_days', 'delivery_fee', 'delivery_info', 'delivery_notes',
            'approval_status', 'is_active', 'is_featured',
            'rating_avg', 'rating_count', 'views_count',
            'seller_id', 'seller_name', 'seller_type', 'seller_city',
            'category', 'category_name', 'brand', 'brand_name',
            'primary_image', 'images', 'compatibilities', 'created_at',
        ]

    def get_primary_image(self, obj):
        img = obj.images.first()
        if not img or not img.image:
            return None
        request = self.context.get('request')
        return request.build_absolute_uri(img.image.url) if request else img.image.url

    def get_delivery_fee(self, obj):
        fee = obj.delivery_fee_override if obj.delivery_fee_override is not None else obj.seller.delivery_fee
        return float(fee)

    def get_delivery_info(self, obj):
        return obj.delivery_notes or obj.seller.delivery_info

    def get_in_stock(self, obj):
        return obj.stock_quantity > 0


class SellerProductWriteSerializer(serializers.ModelSerializer):
    compatibilities_input = serializers.ListField(
        child=serializers.DictField(), write_only=True, required=False
    )

    class Meta:
        model = Product
        fields = [
            'id', 'category', 'brand', 'name', 'sku', 'description', 'condition',
            'price', 'discount_percent', 'stock_quantity', 'low_stock_threshold',
            'delivery_days', 'delivery_fee_override', 'delivery_notes', 'is_active',
            'compatibilities_input',
        ]
        read_only_fields = ['id']

    def _sync_compatibilities(self, product, compat_list):
        if compat_list is None:
            return
        product.compatibilities.all().delete()
        for item in compat_list:
            model_id = item.get('vehicle_model')
            make_id = item.get('vehicle_make')
            if not model_id:
                continue
            try:
                v_model = VehicleModel.objects.select_related('make').get(id=model_id)
            except VehicleModel.DoesNotExist:
                continue
            v_make = v_model.make
            if make_id and v_make.id != int(make_id):
                try:
                    v_make = VehicleMake.objects.get(id=make_id)
                except VehicleMake.DoesNotExist:
                    pass
            ProductCompatibility.objects.get_or_create(
                product=product,
                vehicle_model=v_model,
                year_from=int(item.get('year_from', v_model.year_from)),
                year_to=int(item.get('year_to', v_model.year_to)),
                defaults={
                    'vehicle_make': v_make,
                    'variant_notes': item.get('variant_notes', ''),
                    'is_verified': True,
                },
            )

    def create(self, validated_data):
        compat_list = validated_data.pop('compatibilities_input', None)
        product = super().create(validated_data)
        self._sync_compatibilities(product, compat_list)
        return product

    def update(self, instance, validated_data):
        compat_list = validated_data.pop('compatibilities_input', None)
        product = super().update(instance, validated_data)
        self._sync_compatibilities(product, compat_list)
        return product
