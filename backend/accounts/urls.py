from django.urls import path
from . import views

urlpatterns = [
    path('auth/signup', views.signup, name='signup'),
    path('auth/verify-otp', views.verify_otp, name='verify_otp'),
    path('auth/login', views.login, name='login'),
]
