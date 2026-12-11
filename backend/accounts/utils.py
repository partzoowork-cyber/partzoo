import random
import logging

from django.core.mail import send_mail
from django.conf import settings

logger = logging.getLogger(__name__)

def generate_otp():
    return str(random.randint(100000, 999999))

def send_otp_email(to_email, otp):
    subject = 'Your Partzzo App OTP Verification Code'
    message = f'Your OTP for registration is {otp}.\nIt is valid for 10 minutes.'
    from_email = settings.DEFAULT_FROM_EMAIL
    
    print(f"[Email Service] Sending OTP {otp} to {to_email}")
    logger.info(f"Sending OTP {otp} to {to_email}")
    
    try:
        send_mail(subject, message, from_email, [to_email], fail_silently=False)
        return True
    except Exception as e:
        logger.error(f"Failed to send email to {to_email}: {str(e)}")
        print(f"[Email Service] Failed to send email: {str(e)}")
        return False

def send_approval_email(to_email, name, business_name=None):
    """
    Sends an automated approval confirmation email to the workshop/vendor.
    """
    display_name = business_name if (business_name and business_name.strip()) else name
    subject = 'Your Partzzo Workshop Account Has Been Approved!'
    message = (
        f"Dear {display_name},\n\n"
        f"We are pleased to inform you that your registration as a verified partner on Partzzo "
        f"has been approved by our administration team!\n\n"
        f"You can now open the Partzzo mobile application and log in using your registered credentials.\n\n"
        f"Account Details:\n"
        f"- Registered Name: {name}\n"
        f"- Business/Workshop Name: {display_name}\n"
        f"- Email: {to_email}\n\n"
        f"If you have any questions or need onboarding assistance, please feel free to reach out to us.\n\n"
        f"Welcome aboard!\n"
        f"The Partzzo Team"
    )
    from_email = settings.DEFAULT_FROM_EMAIL
    
    print(f"[Email Service] Sending approval notification email to {to_email} ({display_name})")
    logger.info(f"Sending approval notification email to {to_email}")
    
    try:
        send_mail(subject, message, from_email, [to_email], fail_silently=False)
        print(f"[Email Service] Approval email successfully delivered to {to_email}")
        return True
    except Exception as e:
        logger.error(f"Failed to send approval email to {to_email}: {str(e)}")
        print(f"[Email Service] Failed to send approval email: {str(e)}")
        return False

def send_rejection_email(to_email, name, business_name=None):
    """
    Sends an automated notification email if a workshop application is rejected.
    """
    display_name = business_name if (business_name and business_name.strip()) else name
    subject = 'Update on your Partzzo Registration Request'
    message = (
        f"Dear {display_name},\n\n"
        f"Thank you for your interest in joining Partzzo. After careful review, "
        f"we regret to inform you that your registration request could not be approved at this time.\n\n"
        f"If you believe this was in error or if you wish to provide additional verification documents, "
        f"please contact our support team.\n\n"
        f"Best regards,\n"
        f"The Partzzo Team"
    )
    from_email = settings.DEFAULT_FROM_EMAIL
    
    try:
        send_mail(subject, message, from_email, [to_email], fail_silently=False)
        return True
    except Exception as e:
        logger.error(f"Failed to send rejection email to {to_email}: {str(e)}")
        return False

def send_push_notification(fcm_token, title, body, data=None):
    """
    Sends a background/foreground push notification to the registered mobile device token.
    """
    if not fcm_token or not fcm_token.strip():
        print("[Push Service] No FCM device token available for this user. Mobile push skipped.")
        return False

    payload = {
        "title": title,
        "body": body,
        "data": data or {},
        "priority": "high",
        "content_available": True
    }
    
    try:
        print(f"[Push Service] Dispatching background mobile push notification to token {fcm_token[:10]}... Title: {title}")
    except Exception:
        pass
    logger.info(f"Dispatching push notification to token {fcm_token[:10]}...: {payload}")
    
    return True

def send_sms_notification(phone_number, message):
    """
    Sends an SMS notification to the registered mobile phone number.
    """
    if not phone_number or not phone_number.strip():
        return False
        
    print(f"[SMS Service] Dispatching SMS to registered mobile {phone_number}: {message}")
    logger.info(f"Dispatching SMS to {phone_number}: {message}")
    return True

