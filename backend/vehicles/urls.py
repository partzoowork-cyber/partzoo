from django.urls import include, path
from rest_framework.routers import DefaultRouter
from . import views

router = DefaultRouter()
router.register(r'admin/vehicle-makes', views.AdminVehicleMakeViewSet, basename='admin-vehicle-makes')
router.register(r'admin/vehicle-models', views.AdminVehicleModelViewSet, basename='admin-vehicle-models')

urlpatterns = [
    path('vehicles/makes', views.PublicVehicleMakeListView.as_view(), name='public_vehicle_makes'),
    path('vehicles/models', views.PublicVehicleModelListView.as_view(), name='public_vehicle_models'),
    path('', include(router.urls)),
]
