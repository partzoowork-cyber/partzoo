from django.contrib import admin
from .models import Review, SellerReview, SupportTicket, WishlistItem

for m in (Review, SellerReview, SupportTicket, WishlistItem):
    admin.site.register(m)
