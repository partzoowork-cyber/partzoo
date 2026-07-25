from django.contrib import admin
from .models import User

@admin.register(User)
class UserAdmin(admin.ModelAdmin):
    list_display = ('email', 'name', 'role', 'status', 'is_active', 'is_staff')  # type: ignore
    list_filter = ('role', 'status', 'is_active', 'is_staff')  # type: ignore
    search_fields = ('email', 'name', 'phone_number')  # type: ignore
    ordering = ('-created_at',)  # type: ignore
