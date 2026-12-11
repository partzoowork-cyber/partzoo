import logging
from decimal import Decimal
from django.db.models import Count, F, Q, Sum

from accounts.models import User
from catalog.models import Category, Product
from catalog.serializers import ProductListSerializer
from orders.models import Dispute, Order, SellerOrder
from reports.models import SearchLog
from reviews.models import Review, SupportTicket
from sellers.models import SellerProfile
from vehicles.models import VehicleMake, VehicleModel

from .providers.factory import get_ai_provider
from .providers.fallback import HeuristicFallbackProvider

logger = logging.getLogger('ai_assistant')


def _published_products():
    return (
        Product.objects.select_related('seller', 'category', 'brand')
        .prefetch_related('images', 'compatibilities__vehicle_make', 'compatibilities__vehicle_model')
        .filter(
            is_active=True,
            approval_status=Product.ApprovalStatus.APPROVED,
            seller__verification_status='approved',
            seller__user__is_active=True,
        )
    )


def run_nl_search(query: str, user=None, request=None) -> dict:
    known_makes = list(VehicleMake.objects.filter(is_active=True).values_list('name', flat=True))
    known_models = list(VehicleModel.objects.filter(is_active=True).values_list('name', flat=True))
    known_categories = list(Category.objects.filter(is_active=True).values_list('name', flat=True))

    provider = get_ai_provider()
    ai_mode = provider.name
    try:
        parsed = provider.parse_search_query(query, known_makes, known_models, known_categories)
    except Exception as exc:
        logger.warning('AI search provider "%s" failed (%s); falling back to heuristic parser.', provider.name, type(exc).__name__)
        fallback = HeuristicFallbackProvider()
        parsed = fallback.parse_search_query(query, known_makes, known_models, known_categories)
        ai_mode = 'fallback'

    # Query verified database records ONLY
    qs = _published_products()
    keywords = (parsed.get('keywords') or '').strip()
    if keywords:
        kw_q = Q()
        for token in keywords.split():
            if len(token) >= 2:
                kw_q &= (
                    Q(name__icontains=token)
                    | Q(description__icontains=token)
                    | Q(sku__icontains=token)
                    | Q(brand__name__icontains=token)
                    | Q(category__name__icontains=token)
                )
        if kw_q:
            qs = qs.filter(kw_q)

    make_name = parsed.get('make')
    model_name = parsed.get('model')
    year = parsed.get('year')
    category_name = parsed.get('category')
    min_price = parsed.get('min_price')
    max_price = parsed.get('max_price')

    if make_name:
        qs = qs.filter(compatibilities__vehicle_make__name__icontains=make_name).distinct()
    if model_name:
        qs = qs.filter(compatibilities__vehicle_model__name__icontains=model_name).distinct()
    if year:
        try:
            yr = int(year)
            qs = qs.filter(compatibilities__year_from__lte=yr, compatibilities__year_to__gte=yr).distinct()
        except (ValueError, TypeError):
            pass
    if category_name:
        qs = qs.filter(category__name__icontains=category_name)
    if min_price is not None:
        qs = qs.filter(effective_price__gte=Decimal(str(min_price)))
    if max_price is not None:
        qs = qs.filter(effective_price__lte=Decimal(str(max_price)))

    results = list(qs.order_by('-is_featured', '-rating_avg', 'effective_price')[:30])

    SearchLog.objects.create(
        user=user if (user and user.is_authenticated) else None,
        query=query[:300],
        filters={k: parsed.get(k) for k in ('keywords', 'make', 'model', 'year', 'category', 'min_price', 'max_price')},
        results_count=len(results),
        used_ai=True,
    )

    return {
        'ai_labeled': True,
        'ai_mode': ai_mode,
        'original_query': query,
        'extracted_filters': {
            'keywords': keywords,
            'make': make_name,
            'model': model_name,
            'year': year,
            'category': category_name,
            'min_price': min_price,
            'max_price': max_price,
        },
        'corrections': parsed.get('corrections', []),
        'suggested_terms': parsed.get('suggested_terms', []),
        'suggested_categories': parsed.get('suggested_categories', []),
        'results_count': len(results),
        'results': ProductListSerializer(results, many=True, context={'request': request}).data,
    }


def run_vehicle_compatibility_assist(make: str, model: str, year: int | None = None, part_query: str = '', request=None) -> dict:
    """Returns verified DB compatibility matches separately from clearly-labeled inferred recommendations."""
    base_qs = _published_products()
    if part_query:
        base_qs = base_qs.filter(
            Q(name__icontains=part_query) | Q(category__name__icontains=part_query) | Q(description__icontains=part_query)
        )

    verified_qs = base_qs.filter(
        compatibilities__vehicle_make__name__icontains=make,
        compatibilities__vehicle_model__name__icontains=model,
        compatibilities__is_verified=True,
    )
    if year:
        verified_qs = verified_qs.filter(
            compatibilities__year_from__lte=year,
            compatibilities__year_to__gte=year,
        )
    verified_list = list(verified_qs.distinct()[:20])
    verified_ids = {p.id for p in verified_list}

    # Inferred recommendations: same make or adjacent model years (clearly labeled as unverified recommendations)
    inferred_qs = base_qs.exclude(id__in=verified_ids).filter(
        Q(compatibilities__vehicle_make__name__icontains=make)
        | Q(compatibilities__vehicle_model__name__icontains=model)
    ).distinct()[:10]

    return {
        'ai_labeled': True,
        'vehicle': {'make': make, 'model': model, 'year': year},
        'disclaimer': 'Verified matches come directly from seller-confirmed compatibility data. Recommended matches are inferred and must be verified before ordering.',
        'verified_matches': [
            {
                'match_type': 'verified',
                'verification_required': False,
                'product': item,
            }
            for item in ProductListSerializer(verified_list, many=True, context={'request': request}).data
        ],
        'inferred_recommendations': [
            {
                'match_type': 'ai_recommendation',
                'verification_required': True,
                'reason': f'Fits other {make} models or adjacent years; verify fitment before ordering.',
                'product': item,
            }
            for item in ProductListSerializer(inferred_qs, many=True, context={'request': request}).data
        ],
    }


def run_similar_products(product_id: int, request=None) -> dict:
    target = _published_products().get(pk=product_id)
    compat_model_ids = list(target.compatibilities.values_list('vehicle_model_id', flat=True))
    qs = _published_products().exclude(pk=target.pk).filter(
        Q(category=target.category)
        | Q(brand=target.brand)
        | (Q(compatibilities__vehicle_model_id__in=compat_model_ids) if compat_model_ids else Q())
    ).distinct().order_by('-rating_avg', 'effective_price')[:8]

    return {
        'ai_labeled': True,
        'source_product_id': target.id,
        'recommendations': ProductListSerializer(qs, many=True, context={'request': request}).data,
    }


def run_seller_listing_draft(specs: dict) -> dict:
    provider = get_ai_provider()
    ai_mode = provider.name
    try:
        draft = provider.draft_listing(specs)
    except Exception as exc:
        logger.warning('AI listing draft provider "%s" failed (%s); using fallback.', provider.name, type(exc).__name__)
        draft = HeuristicFallbackProvider().draft_listing(specs)
        ai_mode = 'fallback'

    return {
        'ai_labeled': True,
        'ai_mode': ai_mode,
        'requires_seller_review': True,
        'notice': 'AI-generated draft. Please review and verify accuracy before publishing.',
        'draft': draft,
    }


def run_admin_insights() -> dict:
    """Computes exact DB metrics first, then summarizes without exposing any PII."""
    sales_agg = SellerOrder.objects.exclude(status__in=['cancelled', 'refunded']).aggregate(
        gmv=Sum('subtotal'),
        commission=Sum('commission_amount'),
    )
    top_searches = list(SearchLog.objects.values('query').annotate(count=Count('id')).order_by('-count')[:5])
    metrics = {
        'users': {
            'total': User.objects.count(),
            'customers': User.objects.filter(role='user').count(),
            'dealers': User.objects.filter(role='dealer').count(),
            'workshops': User.objects.filter(role='workshop').count(),
            'pending_verification': SellerProfile.objects.filter(verification_status='pending').count(),
        },
        'catalog': {
            'total_products': Product.objects.count(),
            'published_products': Product.objects.filter(is_active=True, approval_status='approved').count(),
            'low_stock_products': Product.objects.filter(stock_quantity__lte=F('low_stock_threshold')).count(),
            'out_of_stock_products': Product.objects.filter(stock_quantity=0).count(),
        },
        'orders': {
            'total_orders': Order.objects.count(),
            'gross_sales': float(sales_agg['gmv'] or 0),
            'platform_commission': float(sales_agg['commission'] or 0),
            'open_disputes': Dispute.objects.filter(status__in=['open', 'investigating']).count(),
        },
        'support': {
            'open_tickets': SupportTicket.objects.filter(status__in=['open', 'in_progress']).count(),
            'flagged_reviews': Review.objects.filter(is_flagged=True).count(),
        },
        'top_searches': top_searches,
    }

    provider = get_ai_provider()
    ai_mode = provider.name
    try:
        summary = provider.summarize_admin_metrics(metrics)
    except Exception as exc:
        logger.warning('AI admin insights provider "%s" failed (%s); using fallback.', provider.name, type(exc).__name__)
        summary = HeuristicFallbackProvider().summarize_admin_metrics(metrics)
        ai_mode = 'fallback'

    return {
        'ai_labeled': True,
        'ai_mode': ai_mode,
        'summary': summary,
        'underlying_metrics': metrics,
    }
