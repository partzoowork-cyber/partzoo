from django.contrib import admin
from .models import Announcement, Banner, CMSPage, FAQ, PlatformSetting

for m in (Banner, CMSPage, FAQ, Announcement, PlatformSetting):
    admin.site.register(m)
