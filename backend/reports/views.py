import csv
from django.db.models import Count, F, Sum
from django.http import HttpResponse
from rest_framework import generics, status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.response import Response

from accounts.models import User
from catalog.models import Product
from core.permissions import IsActiveAdmin
from orders.models import Dispute, Order, SellerOrder
from reviews.models import Review, SupportTicket
from sellers.models import SellerProfile

from .models import AuditLog, SearchLog
from .serializers import AuditLogSerializer


@api_view(['GET'])
@permission_classes([IsActiveAdmin])
def admin_dashboard_stats(request):
    """Comprehensive platform KPIs for Admin dashboard."""
    sales_agg = SellerOrder.objects.exclude(status__in=['cancelled', 'refunded']).aggregate(
        gmv=Sum('subtotal'),
        commission=Sum('commission_amount'),
    )
    order_status_counts = {
        row['overall_status']: row['count']
        for row in Order.objects.values('overall_status').annotate(count=Count('id'))
    }
    top_searches = list(
        SearchLog.objects.values('query').annotate(count=Count('id')).order_by('-count')[:8]
    )
    recent_audit = AuditLogSerializer(AuditLog.objects.select_related('actor')[:10], many=True).data

    return Response({
        'users': {
            'total': User.objects.count(),
            'customers': User.objects.filter(role='user').count(),
            'dealers': User.objects.filter(role='dealer').count(),
            'workshops': User.objects.filter(role='workshop').count(),
            'pending_verification': SellerProfile.objects.filter(verification_status='pending').count(),
            'active': User.objects.filter(status='active').count(),
        },
        'catalog': {
            'total_products': Product.objects.count(),
            'published_products': Product.objects.filter(is_active=True, approval_status='approved').count(),
            'pending_approval': Product.objects.filter(approval_status='pending').count(),
            'low_stock_products': Product.objects.filter(stock_quantity__lte=F('low_stock_threshold')).count(),
            'out_of_stock_products': Product.objects.filter(stock_quantity=0).count(),
        },
        'orders': {
            'total_orders': Order.objects.count(),
            'total_seller_orders': SellerOrder.objects.count(),
            'gross_sales': float(sales_agg['gmv'] or 0),
            'platform_commission': float(sales_agg['commission'] or 0),
            'by_status': order_status_counts,
            'open_disputes': Dispute.objects.filter(status__in=['open', 'investigating']).count(),
        },
        'support': {
            'open_tickets': SupportTicket.objects.filter(status__in=['open', 'in_progress']).count(),
            'flagged_reviews': Review.objects.filter(is_flagged=True).count(),
        },
        'top_searches': top_searches,
        'recent_activity': recent_audit,
    })


class AdminAuditLogListView(generics.ListAPIView):
    permission_classes = [IsActiveAdmin]
    serializer_class = AuditLogSerializer

    def get_queryset(self):
        qs = AuditLog.objects.select_related('actor').all()
        action = self.request.query_params.get('action')
        if action:
            qs = qs.filter(action__icontains=action)
        return qs


@api_view(['GET'])
@permission_classes([IsActiveAdmin])
def admin_export_report(request):
    """Export sales, orders, stock, sellers, or accounts as CSV."""
    report_type = (request.query_params.get('type') or 'orders').lower()
    response = HttpResponse(content_type='text/csv')
    response['Content-Disposition'] = f'attachment; filename="partzzo_{report_type}_report.csv"'
    writer = csv.writer(response)

    if report_type == 'orders':
        writer.writerow(['Order Number', 'Customer Email', 'Overall Status', 'Payment Method', 'Payment Status', 'Subtotal', 'Discount', 'Delivery', 'Tax', 'Grand Total', 'Created At'])
        for o in Order.objects.select_related('user').all()[:5000]:
            writer.writerow([o.order_number, o.user.email, o.overall_status, o.payment_method, o.payment_status, o.subtotal, o.discount_total, o.delivery_total, o.tax_total, o.grand_total, o.created_at.isoformat()])
    elif report_type == 'sales':
        writer.writerow(['Sub-Order', 'Seller', 'Seller Type', 'Status', 'Subtotal', 'Commission', 'Seller Payout', 'Created At'])
        for so in SellerOrder.objects.select_related('seller').all()[:5000]:
            writer.writerow([so.sub_order_number, so.seller.business_name, so.seller.seller_type, so.status, so.subtotal, so.commission_amount, so.seller_payout, so.created_at.isoformat()])
    elif report_type == 'stock':
        writer.writerow(['SKU', 'Product Name', 'Seller', 'Category', 'Brand', 'Effective Price', 'Stock Qty', 'Low Stock Threshold', 'Approval Status'])
        for p in Product.objects.select_related('seller', 'category', 'brand').all()[:5000]:
            writer.writerow([p.sku, p.name, p.seller.business_name, p.category.name, p.brand.name, p.effective_price, p.stock_quantity, p.low_stock_threshold, p.approval_status])
    elif report_type == 'sellers':
        writer.writerow(['ID', 'Business Name', 'Type', 'Email', 'City', 'Verification Status', 'Rating', 'Featured', 'Created At'])
        for s in SellerProfile.objects.select_related('user').all()[:5000]:
            writer.writerow([s.id, s.business_name, s.seller_type, s.user.email, s.city, s.verification_status, s.rating_avg, s.is_featured, s.created_at.isoformat()])
    elif report_type == 'accounts':
        writer.writerow(['ID', 'Name', 'Email', 'Phone', 'Role', 'Status', 'Active', 'Created At'])
        for u in User.objects.all()[:5000]:
            writer.writerow([u.id, u.name, u.email, u.phone_number, u.role, u.status, u.is_active, u.created_at.isoformat()])
    else:
        return Response({'detail': 'Invalid report type. Use sales, orders, stock, sellers, or accounts.'}, status=status.HTTP_400_BAD_REQUEST)

    return response
