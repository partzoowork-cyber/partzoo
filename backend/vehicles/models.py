from django.db import models
from django.utils.text import slugify
from core.validators import validate_image_file


class VehicleMake(models.Model):
    name = models.CharField(max_length=100, unique=True, db_index=True)
    slug = models.SlugField(max_length=120, unique=True, blank=True)
    logo = models.ImageField(upload_to='vehicles/makes/', null=True, blank=True, validators=[validate_image_file])
    is_active = models.BooleanField(default=True, db_index=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ['name']

    def save(self, *args, **kwargs):
        if not self.slug:
            self.slug = slugify(self.name)
        super().save(*args, **kwargs)

    def __str__(self):
        return self.name


class VehicleModel(models.Model):
    make = models.ForeignKey(VehicleMake, on_delete=models.CASCADE, related_name='models')
    name = models.CharField(max_length=120, db_index=True)
    slug = models.SlugField(max_length=160, blank=True)
    body_type = models.CharField(max_length=60, blank=True, default='')
    year_from = models.PositiveSmallIntegerField(default=2000)
    year_to = models.PositiveSmallIntegerField(default=2026)
    is_active = models.BooleanField(default=True, db_index=True)

    class Meta:
        unique_together = ('make', 'name')
        ordering = ['make__name', 'name']

    def save(self, *args, **kwargs):
        if not self.slug:
            self.slug = slugify(f'{self.make.name}-{self.name}')
        super().save(*args, **kwargs)

    def __str__(self):
        return f'{self.make.name} {self.name} ({self.year_from}-{self.year_to})'
