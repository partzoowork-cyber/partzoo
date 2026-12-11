from rest_framework.views import exception_handler


def custom_exception_handler(exc, context):
    response = exception_handler(exc, context)
    if response is not None:
        if isinstance(response.data, dict) and 'detail' not in response.data:
            # Provide a consistent top-level 'detail' alongside field errors
            first_key = next(iter(response.data), None)
            first_val = response.data.get(first_key) if first_key else None
            if isinstance(first_val, list) and first_val:
                detail_msg = f'{first_key}: {first_val[0]}'
            elif isinstance(first_val, str):
                detail_msg = f'{first_key}: {first_val}'
            else:
                detail_msg = 'Validation error.'
            response.data = {
                'detail': detail_msg,
                'errors': response.data,
            }
    return response
