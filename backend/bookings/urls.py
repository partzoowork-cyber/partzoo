from django.urls import path
from . import views

urlpatterns = [
    path('workshops/<int:workshop_id>/slots', views.workshop_slots, name='workshop_slots'),
    path('appointments', views.customer_appointments, name='customer_appointments'),
    path('appointments/<int:appointment_id>/cancel', views.customer_cancel_appointment, name='customer_cancel_appointment'),
    path('workshop/booking-settings', views.workshop_booking_settings, name='workshop_booking_settings'),
    path('workshop/appointments', views.WorkshopAppointmentListView.as_view(), name='workshop_appointments'),
    path('workshop/appointments/<int:appointment_id>/status', views.workshop_update_appointment_status, name='workshop_appointment_status'),
]
