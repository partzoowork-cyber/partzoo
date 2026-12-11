import uuid
from datetime import date, datetime, time, timedelta
from django.conf import settings
from django.core.validators import MaxValueValidator, MinValueValidator
from django.db import models
from django.utils import timezone
from sellers.models import SellerProfile

DEFAULT_SERVICES = [
    'General Service',
    'Brake & Clutch Service',
    'AC Repair & Recharge',
    'Engine Diagnostics',
    'Oil & Filter Change',
    'Wheel Alignment & Balancing',
    'Battery & Electrical Check',
    'Pre-Purchase Inspection',
]


class WorkshopBookingSetting(models.Model):
    """Per-workshop availability, live Open/Closed status, and appointment slot rules."""

    workshop = models.OneToOneField(
        SellerProfile,
        on_delete=models.CASCADE,
        related_name='booking_setting',
    )
    is_open_now = models.BooleanField(default=True, db_index=True)
    accepting_bookings = models.BooleanField(default=True)
    opening_time = models.TimeField(default=time(9, 0))
    closing_time = models.TimeField(default=time(19, 0))
    slot_duration_minutes = models.PositiveSmallIntegerField(
        default=60,
        validators=[MinValueValidator(15), MaxValueValidator(240)],
    )
    max_bookings_per_slot = models.PositiveSmallIntegerField(
        default=2,
        validators=[MinValueValidator(1), MaxValueValidator(20)],
    )
    closed_weekdays = models.JSONField(
        default=list,
        blank=True,
        help_text='Weekday integers 0=Mon .. 6=Sun when workshop is closed, e.g. [6]',
    )
    service_types = models.JSONField(default=list, blank=True)
    updated_at = models.DateTimeField(auto_now=True)

    @classmethod
    def get_for_workshop(cls, workshop: SellerProfile) -> 'WorkshopBookingSetting':
        obj, created = cls.objects.get_or_create(
            workshop=workshop,
            defaults={
                'is_open_now': True,
                'accepting_bookings': True,
                'closed_weekdays': [6],
                'service_types': list(DEFAULT_SERVICES),
            },
        )
        if not obj.service_types:
            obj.service_types = list(DEFAULT_SERVICES)
            obj.save(update_fields=['service_types'])
        return obj

    def get_open_status(self, now_dt: datetime | None = None) -> dict:
        now = timezone.localtime(now_dt) if now_dt else timezone.localtime(timezone.now())
        closed_days = set(self.closed_weekdays or [])
        if not self.is_open_now:
            return {'is_open': False, 'status_label': 'Closed Now'}
        if now.weekday() in closed_days:
            return {'is_open': False, 'status_label': 'Closed Today'}
        now_t = now.time()
        if self.opening_time <= now_t < self.closing_time:
            return {
                'is_open': True,
                'status_label': f'Open until {self.closing_time.strftime("%H:%M")}',
            }
        return {
            'is_open': False,
            'status_label': f'Closed • Opens {self.opening_time.strftime("%H:%M")}',
        }

    def generate_slots_for_date(self, target_date: date) -> list[dict]:
        if not self.accepting_bookings:
            return []
        if target_date.weekday() in set(self.closed_weekdays or []):
            return []

        active_bookings = WorkshopAppointment.objects.filter(
            workshop=self.workshop,
            appointment_date=target_date,
        ).exclude(status__in=[WorkshopAppointment.Status.CANCELLED, WorkshopAppointment.Status.NO_SHOW])

        booked_by_start: dict[time, int] = {}
        for start_t in active_bookings.values_list('start_time', flat=True):
            booked_by_start[start_t] = booked_by_start.get(start_t, 0) + 1

        slots = []
        cursor = datetime.combine(target_date, self.opening_time)
        closing_dt = datetime.combine(target_date, self.closing_time)
        step = timedelta(minutes=self.slot_duration_minutes)

        while cursor + step <= closing_dt:
            st = cursor.time()
            et = (cursor + step).time()
            booked = booked_by_start.get(st, 0)
            remaining = max(0, self.max_bookings_per_slot - booked)
            slots.append({
                'start_time': st.strftime('%H:%M'),
                'end_time': et.strftime('%H:%M'),
                'capacity': self.max_bookings_per_slot,
                'booked_count': booked,
                'remaining': remaining,
                'available': remaining > 0,
            })
            cursor += step
        return slots

    def __str__(self):
        return f'BookingSetting({self.workshop.business_name})'


class WorkshopAppointment(models.Model):
    """Automobile workshop service appointment (kept separate from spare-parts orders)."""

    class Status(models.TextChoices):
        PENDING = 'pending', 'Pending'
        CONFIRMED = 'confirmed', 'Confirmed'
        IN_PROGRESS = 'in_progress', 'In Progress'
        COMPLETED = 'completed', 'Completed'
        CANCELLED = 'cancelled', 'Cancelled'
        NO_SHOW = 'no_show', 'No Show'

    booking_number = models.CharField(max_length=40, unique=True, db_index=True)
    user = models.ForeignKey(settings.AUTH_USER_MODEL, on_delete=models.CASCADE, related_name='workshop_appointments')
    workshop = models.ForeignKey(SellerProfile, on_delete=models.CASCADE, related_name='appointments')

    appointment_date = models.DateField(db_index=True)
    start_time = models.TimeField()
    end_time = models.TimeField()
    service_type = models.CharField(max_length=120)

    vehicle_make = models.CharField(max_length=80)
    vehicle_model = models.CharField(max_length=100)
    vehicle_year = models.PositiveSmallIntegerField(null=True, blank=True)
    vehicle_registration = models.CharField(max_length=40, blank=True, default='')
    issue_notes = models.TextField(blank=True, default='')

    status = models.CharField(max_length=20, choices=Status.choices, default=Status.PENDING, db_index=True)
    workshop_notes = models.TextField(blank=True, default='')
    cancel_reason = models.TextField(blank=True, default='')

    created_at = models.DateTimeField(auto_now_add=True, db_index=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ['-appointment_date', '-start_time', '-created_at']
        indexes = [
            models.Index(fields=['workshop', 'appointment_date', 'start_time']),
            models.Index(fields=['user', 'status']),
        ]

    def save(self, *args, **kwargs):
        if not self.booking_number:
            self.booking_number = f'APT-{timezone.now().strftime("%Y%m%d")}-{uuid.uuid4().hex[:6].upper()}'
        super().save(*args, **kwargs)

    def __str__(self):
        return f'{self.booking_number} - {self.workshop.business_name} ({self.appointment_date} {self.start_time})'
