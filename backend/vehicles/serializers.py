from rest_framework import serializers
from .models import VehicleMake, VehicleModel


class VehicleMakeSerializer(serializers.ModelSerializer):
    class Meta:
        model = VehicleMake
        fields = ['id', 'name', 'slug', 'logo', 'is_active']
        read_only_fields = ['id', 'slug']


class VehicleModelSerializer(serializers.ModelSerializer):
    make_name = serializers.CharField(source='make.name', read_only=True)

    class Meta:
        model = VehicleModel
        fields = ['id', 'make', 'make_name', 'name', 'slug', 'body_type', 'year_from', 'year_to', 'is_active']
        read_only_fields = ['id', 'slug']
