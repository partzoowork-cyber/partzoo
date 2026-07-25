import os
import django

os.environ.setdefault('DJANGO_SETTINGS_MODULE', 'partzzo_backend.settings')
django.setup()

from accounts.models import User

def create_admin():
    email = 'admin@partzoo.in'
    password = 'admin123'
    
    if User.objects.filter(email=email).exists():
        print(f"User {email} already exists.")
        user = User.objects.get(email=email)
        user.is_staff = True
        user.is_superuser = True
        user.role = 'Admin'
        user.status = 'active'
        user.set_password(password)
        user.save()
        print(f"Updated existing user {email} to superuser.")
    else:
        user = User.objects.create_superuser(
            email=email,
            password=password,
            name='Admin',
            role='Admin',
            status='active',
            phone_number='0000000000'
        )
        print(f"Successfully created superuser {email}.")

if __name__ == '__main__':
    create_admin()
