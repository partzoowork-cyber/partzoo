import json
import logging
import requests
from django.conf import settings
from .base import AIProvider

logger = logging.getLogger('ai_assistant')


class GeminiProvider(AIProvider):
    """Google Gemini REST adapter (API key stays strictly on Django backend)."""

    name = 'gemini'

    def __init__(self):
        self.api_key = getattr(settings, 'GEMINI_API_KEY', '')
        self.model = getattr(settings, 'GEMINI_MODEL', 'gemini-2.0-flash')
        self.timeout = getattr(settings, 'AI_TIMEOUT_SECONDS', 12)

    def _call(self, prompt: str, expect_json: bool = False) -> str:
        if not self.api_key:
            raise RuntimeError('GEMINI_API_KEY is not configured.')
        url = f'https://generativelanguage.googleapis.com/v1beta/models/{self.model}:generateContent?key={self.api_key}'
        payload = {
            'contents': [{'parts': [{'text': prompt}]}],
            'generationConfig': {'temperature': 0.2},
        }
        if expect_json:
            payload['generationConfig']['responseMimeType'] = 'application/json'
        resp = requests.post(url, json=payload, timeout=self.timeout)
        resp.raise_for_status()
        data = resp.json()
        return data['candidates'][0]['content']['parts'][0]['text']

    def parse_search_query(self, query: str, known_makes: list[str], known_models: list[str], known_categories: list[str]) -> dict:
        prompt = (
            'Extract structured spare-parts search filters as JSON with keys: '
            'keywords (string), make (string|null), model (string|null), year (int|null), '
            'category (string|null), min_price (number|null), max_price (number|null), '
            'corrections (list of {from, to}), suggested_terms (list of strings), suggested_categories (list of strings). '
            f'Known makes: {known_makes[:50]}. Known models: {known_models[:80]}. Known categories: {known_categories[:40]}. '
            f'User query: "{query}"'
        )
        return json.loads(self._call(prompt, expect_json=True))

    def draft_listing(self, specs: dict) -> dict:
        prompt = (
            'Draft a spare-parts marketplace listing strictly using the seller-provided specs. '
            'Do not invent compatibility, warranty, or prices. Return JSON with keys: '
            'title (string), description (string), highlights (list of strings). '
            f'Specs: {json.dumps(specs)}'
        )
        return json.loads(self._call(prompt, expect_json=True))

    def summarize_admin_metrics(self, metrics: dict) -> str:
        prompt = (
            'Summarize these verified marketplace aggregate metrics in 3 concise sentences for an Admin. '
            'Only cite numbers present in the JSON; never invent figures.\n'
            f'{json.dumps(metrics)}'
        )
        return self._call(prompt, expect_json=False).strip()
