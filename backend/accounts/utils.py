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
    
    print(f"Sending OTP {otp} to {to_email}")
    logger.info(f"Sending OTP {otp} to {to_email}")
    
    try:
        send_mail(subject, message, from_email, [to_email], fail_silently=False)
    except Exception as e:
        logger.error(f"Failed to send email to {to_email}: {str(e)}")
        print(f"Failed to send email: {str(e)}")
