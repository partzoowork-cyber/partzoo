from django.conf import settings
from .base import AIProvider
from .fallback import HeuristicFallbackProvider
from .gemini import GeminiProvider
from .openai_provider import OpenAIProvider


def get_ai_provider() -> AIProvider:
    choice = getattr(settings, 'AI_PROVIDER', 'fallback').lower()
    if choice == 'gemini' and getattr(settings, 'GEMINI_API_KEY', ''):
        return GeminiProvider()
    if choice == 'openai' and getattr(settings, 'OPENAI_API_KEY', ''):
        return OpenAIProvider()
    return HeuristicFallbackProvider()
