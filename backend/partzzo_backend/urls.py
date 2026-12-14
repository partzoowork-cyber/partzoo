from django.conf import settings
from django.conf.urls.static import static
from django.contrib import admin
from django.http import JsonResponse
from django.urls import include, path
from drf_spectacular.views import SpectacularAPIView, SpectacularRedocView, SpectacularSwaggerView


def health_check(_request):
    return JsonResponse({'status': 'ok', 'service': 'partzzo-api'})


api_v1_patterns = [
    path('health', health_check, name='health_check'),
    path('', include('accounts.urls')),
    path('', include('sellers.urls')),
    path('', include('vehicles.urls')),
    path('', include('catalog.urls')),
    path('', include('orders.urls')),
    path('', include('reviews.urls')),
    path('', include('notifications.urls')),
    path('', include('cms.urls')),
    path('', include('reports.urls')),
    path('', include('ai_assistant.urls')),
    path('', include('bookings.urls')),
]

urlpatterns = [
    path('admin/', admin.site.urls),
    # Versioned API v1
    path('api/v1/', include(api_v1_patterns)),
    # Backward-compatible alias for /api/
    path('api/', include(api_v1_patterns)),
    # OpenAPI / Swagger Documentation
    path('api/schema/', SpectacularAPIView.as_view(), name='schema'),
    path('api/docs/', SpectacularSwaggerView.as_view(url_name='schema'), name='swagger-ui'),
    path('api/redoc/', SpectacularRedocView.as_view(url_name='schema'), name='redoc'),
]

if settings.DEBUG:
    urlpatterns += static(settings.MEDIA_URL, document_root=settings.MEDIA_ROOT)
