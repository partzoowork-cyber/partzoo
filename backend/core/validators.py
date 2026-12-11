import os
from django.conf import settings
from django.core.exceptions import ValidationError


ALLOWED_IMAGE_EXTENSIONS = {'.jpg', '.jpeg', '.png', '.webp'}
ALLOWED_DOC_EXTENSIONS = {'.pdf', '.jpg', '.jpeg', '.png', '.webp'}


def validate_image_file(file_obj):
    ext = os.path.splitext(file_obj.name)[1].lower()
    if ext not in ALLOWED_IMAGE_EXTENSIONS:
        raise ValidationError(
            f'Unsupported image format "{ext}". Allowed: {", ".join(sorted(ALLOWED_IMAGE_EXTENSIONS))}.'
        )
    max_bytes = getattr(settings, 'MAX_IMAGE_UPLOAD_MB', 5) * 1024 * 1024
    if file_obj.size > max_bytes:
        raise ValidationError(f'Image exceeds maximum size of {getattr(settings, "MAX_IMAGE_UPLOAD_MB", 5)} MB.')


def validate_document_file(file_obj):
    ext = os.path.splitext(file_obj.name)[1].lower()
    if ext not in ALLOWED_DOC_EXTENSIONS:
        raise ValidationError(
            f'Unsupported document format "{ext}". Allowed: {", ".join(sorted(ALLOWED_DOC_EXTENSIONS))}.'
        )
    max_bytes = getattr(settings, 'MAX_DOC_UPLOAD_MB', 10) * 1024 * 1024
    if file_obj.size > max_bytes:
        raise ValidationError(f'Document exceeds maximum size of {getattr(settings, "MAX_DOC_UPLOAD_MB", 10)} MB.')
