from rest_framework import status
from rest_framework.decorators import api_view, permission_classes, throttle_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response

from catalog.models import Product
from core.permissions import IsActiveAdmin, IsVerifiedSeller
from core.throttling import AIEndpointRateThrottle

from .services import (
    run_admin_insights,
    run_nl_search,
    run_seller_listing_draft,
    run_similar_products,
    run_vehicle_compatibility_assist,
)


@api_view(['POST'])
@permission_classes([AllowAny])
def ai_natural_language_search(request):
    query = str(request.data.get('query', '')).strip()
    if not query:
        return Response({'detail': 'Please enter a search query.'}, status=status.HTTP_400_BAD_REQUEST)
    result = run_nl_search(query=query, user=request.user, request=request)
    return Response(result)


@api_view(['POST'])
@permission_classes([AllowAny])
def ai_vehicle_compatibility(request):
    make = str(request.data.get('make', '')).strip()
    model = str(request.data.get('model', '')).strip()
    if not make or not model:
        return Response({'detail': 'Vehicle make and model are required.'}, status=status.HTTP_400_BAD_REQUEST)
    year = request.data.get('year')
    try:
        year = int(year) if year else None
    except (ValueError, TypeError):
        year = None
    part_query = str(request.data.get('part_query', '')).strip()
    return Response(run_vehicle_compatibility_assist(make, model, year, part_query, request=request))


@api_view(['GET'])
@permission_classes([AllowAny])
def ai_similar_products(request, product_id):
    try:
        return Response(run_similar_products(product_id, request=request))
    except Product.DoesNotExist:
        return Response({'detail': 'Product not found.'}, status=status.HTTP_404_NOT_FOUND)


@api_view(['POST'])
@permission_classes([IsVerifiedSeller])
@throttle_classes([AIEndpointRateThrottle])
def ai_seller_draft_listing(request):
    if not request.data.get('part_name'):
        return Response({'detail': 'part_name is required to draft a listing.'}, status=status.HTTP_400_BAD_REQUEST)
    return Response(run_seller_listing_draft(request.data))


@api_view(['GET'])
@permission_classes([IsActiveAdmin])
def ai_admin_insights(request):
    return Response(run_admin_insights())
