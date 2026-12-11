from django.conf import settings
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models
from django.db.models import Avg, Count
from catalog.models import Product
from orders.models import OrderItem, SellerOrder
from sellers.models import SellerProfile


def recalculate_seller_rating(seller: SellerProfile):
    p_agg = Review.objects.filter(product__seller=seller, is_approved=True).aggregate(
        count=Count('id'), avg=Avg('rating')
    )
    s_agg = SellerReview.objects.filter(seller=seller, is_approved=True).aggregate(
        count=Count('id'), avg=Avg('rating')
    )
    p_count = p_agg['count'] or 0
    s_count = s_agg['count'] or 0
    total_count = p_count + s_count
    if total_count > 0:
        total_sum = (p_agg['avg'] or 0) * p_count + (s_agg['avg'] or 0) * s_count
        seller.rating_avg = round(total_sum / total_count, 2)
    else:
        seller.rating_avg = 0
    seller.rating_count = total_count
    seller.save(update_fields=['rating_avg', 'rating_count'])


class Review(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='reviews')
    product = models.ForeignKey(Product, on_delete=models.CASCADE, related_name='reviews')
    order_item = models.ForeignKey(OrderItem, on_delete=models.SET_NULL, null=True, blank=True, related_name='reviews')
    rating = models.PositiveSmallIntegerField(validators=[MinValueValidator(1), MaxValueValidator(5)])
    title = models.CharField(max_length=150, blank=True, default='')
    comment = models.TextField(blank=True, default='')
    seller_reply = models.TextField(blank=True, default='')
    seller_replied_at = models.DateTimeField(null=True, blank=True)
    is_approved = models.BooleanField(default=True, db_index=True)
    is_flagged = models.BooleanField(default=False)
    moderation_note = models.TextField(blank=True, default='')
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        unique_together = ('user', 'product')
        ordering = ['-created_at']

    def save(self, *args, **kwargs):
        super().save(*args, **kwargs)
        self._recalculate_for_product(self.product)

    def delete(self, *args, **kwargs):
        product = self.product
        super().delete(*args, **kwargs)
        self._recalculate_for_product(product)

    @staticmethod
    def _recalculate_for_product(product: Product):
        agg = Review.objects.filter(product=product, is_approved=True).aggregate(
            avg=Avg('rating'), count=Count('id')
        )
        product.rating_avg = round(agg['avg'] or 0, 2)
        product.rating_count = agg['count'] or 0
        product.save(update_fields=['rating_avg', 'rating_count'])
        recalculate_seller_rating(product.seller)


class SellerReview(models.Model):
    """Direct customer/buyer review for a Dealer or Workshop."""

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='seller_reviews')
    seller = models.ForeignKey(SellerProfile, on_delete=models.CASCADE, related_name='seller_reviews')
    seller_order = models.ForeignKey(SellerOrder, on_delete=models.SET_NULL, null=True, blank=True, related_name='seller_reviews')
    rating = models.PositiveSmallIntegerField(validators=[MinValueValidator(1), MaxValueValidator(5)])
    title = models.CharField(max_length=150, blank=True, default='')
    comment = models.TextField(blank=True, default='')
    seller_reply = models.TextField(blank=True, default='')
    seller_replied_at = models.DateTimeField(null=True, blank=True)
    is_approved = models.BooleanField(default=True, db_index=True)
    is_flagged = models.BooleanField(default=False)
    moderation_note = models.TextField(blank=True, default='')
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        unique_together = ('user', 'seller')
        ordering = ['-created_at']

    def save(self, *args, **kwargs):
        super().save(*args, **kwargs)
        recalculate_seller_rating(self.seller)

    def delete(self, *args, **kwargs):
        seller = self.seller
        super().delete(*args, **kwargs)
        recalculate_seller_rating(seller)


class WishlistItem(models.Model):
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='wishlist_items')
    product = models.ForeignKey(Product, on_delete=models.CASCADE, related_name='wishlisted_by')
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        unique_together = ('user', 'product')
        ordering = ['-created_at']


class SupportTicket(models.Model):
    class Status(models.TextChoices):
        OPEN = 'open', 'Open'
        IN_PROGRESS = 'in_progress', 'In Progress'
        RESOLVED = 'resolved', 'Resolved'
        CLOSED = 'closed', 'Closed'

    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='support_tickets')
    subject = models.CharField(max_length=200)
    category = models.CharField(max_length=60, default='general')
    message = models.TextField()
    status = models.CharField(max_length=20, choices=Status.choices, default=Status.OPEN, db_index=True)
    admin_reply = models.TextField(blank=True, default='')
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['-created_at']
