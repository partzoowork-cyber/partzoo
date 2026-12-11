from rest_framework import serializers
from .models import WorkshopAppointment, WorkshopBookingSetting


class WorkshopBookingSettingSerializer(serializers.ModelSerializer):
    open_status = serializers.SerializerMethodField()

    class Meta:
        model = WorkshopBookingSetting
        fields = [
            'is_open_now', 'accepting_bookings', 'opening_time', 'closing_time',
            'slot_duration_minutes', 'max_bookings_per_slot', 'closed_weekdays',
            'service_types', 'open_status', 'updated_at',
        ]
        read_only_fields = ['open_status', 'updated_at']

    def get_open_status(self, obj) -> dict:
        return obj.get_open_status()


class WorkshopAppointmentSerializer(serializers.ModelSerializer):
    workshop_name = serializers.CharField(source='workshop.business_name', read_only=True)
    workshop_city = serializers.CharField(source='workshop.city', read_only=True)
    workshop_phone = serializers.CharField(source='workshop.contact_phone', read_only=True)
    customer_name = serializers.CharField(source='user.name', read_only=True)
    customer_phone = serializers.CharField(source='user.phone_number', read_only=True)
    customer_email = serializers.EmailField(source='user.email', read_only=True)

    class Meta:
        model = WorkshopAppointment
        fields = [
            'id', 'booking_number', 'user', 'customer_name', 'customer_phone', 'customer_email',
            'workshop', 'workshop_name', 'workshop_city', 'workshop_phone',
            'appointment_date', 'start_time', 'end_time', 'service_type',
            'vehicle_make', 'vehicle_model', 'vehicle_year', 'vehicle_registration',
            'issue_notes', 'status', 'workshop_notes', 'cancel_reason',
            'created_at', 'updated_at',
        ]
        read_only_fields = ['id', 'booking_number', 'user', 'end_time', 'status', 'workshop_notes', 'cancel_reason', 'created_at', 'updated_at']
