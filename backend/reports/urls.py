from django.urls import path
from . import views

urlpatterns = [
    path('admin/dashboard', views.admin_dashboard_stats, name='admin_dashboard'),
    path('admin/audit-logs', views.AdminAuditLogListView.as_view(), name='admin_audit_logs'),
    path('admin/reports/export', views.admin_export_report, name='admin_export_report'),
]
