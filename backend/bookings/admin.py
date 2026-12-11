from django.contrib import admin
from .models import WorkshopAppointment, WorkshopBookingSetting

admin.site.register(WorkshopBookingSetting)
admin.site.register(WorkshopAppointment)
