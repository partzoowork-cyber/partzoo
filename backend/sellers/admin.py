from django.contrib import admin
from .models import SellerDocument, SellerProfile

admin.site.register(SellerProfile)
admin.site.register(SellerDocument)
