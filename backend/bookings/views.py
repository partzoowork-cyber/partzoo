from datetime import date, datetime, timedelta
from django.db import transaction
from django.utils import timezone
from rest_framework import generics, status
from rest_framework.decorators import api_view, permission_classes
from rest_framework.permissions import AllowAny
from rest_framework.response import Response

from core.permissions import IsCustomer, IsWorkshop
from notifications.services import notify_user
from reports.services import log_audit
from sellers.models import SellerProfile
from sellers.serializers import PublicSellerSerializer

from .models import WorkshopAppointment, WorkshopBookingSetting
from .serializers import WorkshopAppointmentSerializer, WorkshopBookingSettingSerializer


@api_view(['GET'])
@permission_classes([AllowAny])
def workshop_slots(request, workshop_id):
    """Public endpoint returning workshop Open/Closed live status, services, and available time slots for a date."""
    try:
        workshop = SellerProfile.objects.get(
            id=workshop_id,
            seller_type=SellerProfile.SellerType.WORKSHOP,
            verification_status=SellerProfile.VerificationStatus.APPROVED,
            user__is_active=True,
        )
    except SellerProfile.DoesNotExist:
        return Response({'detail': 'Verified workshop not found.'}, status=status.HTTP_404_NOT_FOUND)

    date_str = request.query_params.get('date')
    if date_str:
        try:
            target_date = date.fromisoformat(date_str)
        except ValueError:
            return Response({'detail': 'Invalid date format. Use YYYY-MM-DD.'}, status=status.HTTP_400_BAD_REQUEST)
    else:
        target_date = timezone.localdate()

    setting = WorkshopBookingSetting.get_for_workshop(workshop)
    slots = setting.generate_slots_for_date(target_date)
    is_closed_day = target_date.weekday() in set(setting.closed_weekdays or [])

    return Response({
        'workshop': PublicSellerSerializer(workshop, context={'request': request}).data,
        'open_status': setting.get_open_status(),
        'is_open_now': setting.is_open_now,
        'accepting_bookings': setting.accepting_bookings,
        'opening_time': setting.opening_time.strftime('%H:%M'),
        'closing_time': setting.closing_time.strftime('%H:%M'),
        'slot_duration_minutes': setting.slot_duration_minutes,
        'service_types': setting.service_types,
        'date': target_date.isoformat(),
        'is_closed_day': is_closed_day,
        'slots': slots,
    })


@api_view(['GET', 'POST'])
@permission_classes([IsCustomer])
def customer_appointments(request):
    if request.method == 'GET':
        qs = WorkshopAppointment.objects.filter(user=request.user).select_related('workshop', 'user')
        return Response(WorkshopAppointmentSerializer(qs, many=True).data)

    # POST: Book an appointment with transactional slot capacity verification
    workshop_id = request.data.get('workshop')
    date_str = request.data.get('appointment_date')
    start_str = request.data.get('start_time')
    service_type = str(request.data.get('service_type', '')).strip()
    vehicle_make = str(request.data.get('vehicle_make', '')).strip()
    vehicle_model = str(request.data.get('vehicle_model', '')).strip()

    if not all([workshop_id, date_str, start_str, service_type, vehicle_make, vehicle_model]):
        return Response(
            {'detail': 'workshop, appointment_date, start_time, service_type, vehicle_make, and vehicle_model are required.'},
            status=status.HTTP_400_BAD_REQUEST,
        )

    try:
        target_date = date.fromisoformat(str(date_str))
    except ValueError:
        return Response({'detail': 'Invalid appointment_date. Use YYYY-MM-DD.'}, status=status.HTTP_400_BAD_REQUEST)

    if target_date < timezone.localdate():
        return Response({'detail': 'Cannot book an appointment in the past.'}, status=status.HTTP_400_BAD_REQUEST)

    try:
        start_time = datetime.strptime(str(start_str)[:5], '%H:%M').time()
    except ValueError:
        return Response({'detail': 'Invalid start_time. Use HH:MM.'}, status=status.HTTP_400_BAD_REQUEST)

    try:
        workshop = SellerProfile.objects.select_related('user').get(
            id=workshop_id,
            seller_type=SellerProfile.SellerType.WORKSHOP,
            verification_status=SellerProfile.VerificationStatus.APPROVED,
            user__is_active=True,
        )
    except SellerProfile.DoesNotExist:
        return Response({'detail': 'Verified workshop not found.'}, status=status.HTTP_404_NOT_FOUND)

    with transaction.atomic():
        setting = WorkshopBookingSetting.get_for_workshop(workshop)
        setting = WorkshopBookingSetting.objects.select_for_update().get(pk=setting.pk)

        if not setting.accepting_bookings:
            return Response({'detail': 'This workshop is currently not accepting new appointments.'}, status=status.HTTP_400_BAD_REQUEST)
        if target_date.weekday() in set(setting.closed_weekdays or []):
            return Response({'detail': 'Workshop is closed on the selected day.'}, status=status.HTTP_400_BAD_REQUEST)

        valid_slots = {s['start_time']: s for s in setting.generate_slots_for_date(target_date)}
        slot_key = start_time.strftime('%H:%M')
        slot_info = valid_slots.get(slot_key)
        if not slot_info:
            return Response({'detail': 'Selected time slot is outside workshop hours.'}, status=status.HTTP_400_BAD_REQUEST)
        if not slot_info['available']:
            return Response({'detail': 'Selected time slot is already full. Please choose another slot.'}, status=status.HTTP_400_BAD_REQUEST)

        end_dt = datetime.combine(target_date, start_time) + timedelta(minutes=setting.slot_duration_minutes)
        year_val = request.data.get('vehicle_year')
        try:
            year_int = int(year_val) if year_val else None
        except (ValueError, TypeError):
            year_int = None

        appt = WorkshopAppointment.objects.create(
            user=request.user,
            workshop=workshop,
            appointment_date=target_date,
            start_time=start_time,
            end_time=end_dt.time(),
            service_type=service_type,
            vehicle_make=vehicle_make,
            vehicle_model=vehicle_model,
            vehicle_year=year_int,
            vehicle_registration=str(request.data.get('vehicle_registration', '')).strip().upper(),
            issue_notes=str(request.data.get('issue_notes', '')).strip(),
            status=WorkshopAppointment.Status.PENDING,
        )

    notify_user(
        workshop.user,
        f'New Workshop Appointment {appt.booking_number}',
        f'{request.user.name} booked {service_type} on {target_date} at {slot_key} ({vehicle_make} {vehicle_model}).',
        'system',
        {'appointment_id': appt.id},
    )
    notify_user(
        request.user,
        f'Appointment Requested: {appt.booking_number}',
        f'Your booking at {workshop.business_name} for {target_date} at {slot_key} has been submitted.',
        'system',
        {'appointment_id': appt.id},
    )
    log_audit(request.user, 'workshop_appointment_booked', 'WorkshopAppointment', appt.id, {'workshop_id': workshop.id}, request)
    return Response(WorkshopAppointmentSerializer(appt).data, status=status.HTTP_201_CREATED)


@api_view(['POST'])
@permission_classes([IsCustomer])
def customer_cancel_appointment(request, appointment_id):
    try:
        appt = WorkshopAppointment.objects.select_related('workshop__user').get(id=appointment_id, user=request.user)
    except WorkshopAppointment.DoesNotExist:
        return Response({'detail': 'Appointment not found.'}, status=status.HTTP_404_NOT_FOUND)

    if appt.status not in (WorkshopAppointment.Status.PENDING, WorkshopAppointment.Status.CONFIRMED):
        return Response({'detail': 'This appointment can no longer be cancelled.'}, status=status.HTTP_400_BAD_REQUEST)

    appt.status = WorkshopAppointment.Status.CANCELLED
    appt.cancel_reason = str(request.data.get('reason', 'Cancelled by customer')).strip()
    appt.save(update_fields=['status', 'cancel_reason', 'updated_at'])
    notify_user(
        appt.workshop.user,
        f'Appointment {appt.booking_number} Cancelled',
        f'{request.user.name} cancelled their {appt.appointment_date} {appt.start_time.strftime("%H:%M")} slot.',
        'system',
        {'appointment_id': appt.id},
    )
    return Response(WorkshopAppointmentSerializer(appt).data)


# ---- Workshop Management Endpoints ----

@api_view(['GET', 'PATCH'])
@permission_classes([IsWorkshop])
def workshop_booking_settings(request):
    workshop = request.user.seller_profile
    setting = WorkshopBookingSetting.get_for_workshop(workshop)
    if request.method == 'GET':
        return Response(WorkshopBookingSettingSerializer(setting).data)
    serializer = WorkshopBookingSettingSerializer(setting, data=request.data, partial=True)
    serializer.is_valid(raise_exception=True)
    serializer.save()
    return Response(serializer.data)


class WorkshopAppointmentListView(generics.ListAPIView):
    permission_classes = [IsWorkshop]
    serializer_class = WorkshopAppointmentSerializer

    def get_queryset(self):
        qs = WorkshopAppointment.objects.filter(
            workshop=self.request.user.seller_profile
        ).select_related('user', 'workshop')
        st = self.request.query_params.get('status')
        dt = self.request.query_params.get('date')
        if st and st != 'all':
            qs = qs.filter(status=st)
        if dt:
            qs = qs.filter(appointment_date=dt)
        return qs


@api_view(['PATCH'])
@permission_classes([IsWorkshop])
def workshop_update_appointment_status(request, appointment_id):
    try:
        appt = WorkshopAppointment.objects.select_related('user', 'workshop').get(
            id=appointment_id, workshop=request.user.seller_profile
        )
    except WorkshopAppointment.DoesNotExist:
        return Response({'detail': 'Appointment not found.'}, status=status.HTTP_404_NOT_FOUND)

    new_status = str(request.data.get('status', '')).strip()
    if new_status not in WorkshopAppointment.Status.values:
        return Response({'detail': f'Invalid status "{new_status}".'}, status=status.HTTP_400_BAD_REQUEST)

    appt.status = new_status
    if 'workshop_notes' in request.data:
        appt.workshop_notes = str(request.data['workshop_notes'])
    appt.save(update_fields=['status', 'workshop_notes', 'updated_at'])

    notify_user(
        appt.user,
        f'Appointment {appt.booking_number} {new_status.replace("_", " ").title()}',
        appt.workshop_notes or f'{appt.workshop.business_name} updated your appointment status to {new_status}.',
        'system',
        {'appointment_id': appt.id},
    )
    return Response(WorkshopAppointmentSerializer(appt).data)
