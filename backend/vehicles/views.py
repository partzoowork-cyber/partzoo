from rest_framework import generics, viewsets
from rest_framework.permissions import AllowAny
from core.permissions import IsActiveAdmin
from .models import VehicleMake, VehicleModel
from .serializers import VehicleMakeSerializer, VehicleModelSerializer


class PublicVehicleMakeListView(generics.ListAPIView):
    permission_classes = [AllowAny]
    serializer_class = VehicleMakeSerializer
    pagination_class = None

    def get_queryset(self):
        return VehicleMake.objects.filter(is_active=True)


class PublicVehicleModelListView(generics.ListAPIView):
    permission_classes = [AllowAny]
    serializer_class = VehicleModelSerializer
    pagination_class = None

    def get_queryset(self):
        qs = VehicleModel.objects.select_related('make').filter(is_active=True)
        make_id = self.request.query_params.get('make')
        if make_id:
            qs = qs.filter(make_id=make_id)
        return qs


class AdminVehicleMakeViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = VehicleMakeSerializer
    queryset = VehicleMake.objects.all()


class AdminVehicleModelViewSet(viewsets.ModelViewSet):
    permission_classes = [IsActiveAdmin]
    serializer_class = VehicleModelSerializer
    queryset = VehicleModel.objects.select_related('make').all()
