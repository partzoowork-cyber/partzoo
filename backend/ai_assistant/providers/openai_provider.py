import json
import requests
from django.conf import settings
from .base import AIProvider


class OpenAIProvider(AIProvider):
    """OpenAI Chat Completions adapter (API key stays strictly on Django backend)."""

    name = 'openai'

    def __init__(self):
        self.api_key = getattr(settings, 'OPENAI_API_KEY', '')
        self.model = getattr(settings, 'OPENAI_MODEL', 'gpt-4o-mini')
        self.timeout = getattr(settings, 'AI_TIMEOUT_SECONDS', 12)

    def _call(self, prompt: str, expect_json: bool = False) -> str:
        if not self.api_key:
            raise RuntimeError('OPENAI_API_KEY is not configured.')
        headers = {'Authorization': f'Bearer {self.api_key}', 'Content-Type': 'application/json'}
        body = {
            'model': self.model,
            'temperature': 0.2,
            'messages': [
                {'role': 'system', 'content': 'You are a grounded automotive spare-parts assistant. Never fabricate facts.'},
                {'role': 'user', 'content': prompt},
            ],
        }
        if expect_json:
            body['response_format'] = {'type': 'json_object'}
        resp = requests.post('https://api.openai.com/v1/chat/completions', headers=headers, json=body, timeout=self.timeout)
        resp.raise_for_status()
        return resp.json()['choices'][0]['message']['content']

    def parse_search_query(self, query: str, known_makes: list[str], known_models: list[str], known_categories: list[str]) -> dict:
        prompt = (
            'Return JSON with keys: keywords, make, model, year, category, min_price, max_price, '
            'corrections (list of {from, to}), suggested_terms (list), suggested_categories (list). '
            f'Known makes: {known_makes[:50]}. Known models: {known_models[:80]}. Known categories: {known_categories[:40]}. '
            f'Query: "{query}"'
        )
        return json.loads(self._call(prompt, expect_json=True))

    def draft_listing(self, specs: dict) -> dict:
        prompt = (
            'Return JSON with keys title, description, highlights (list) strictly from these seller specs: '
            f'{json.dumps(specs)}'
        )
        return json.loads(self._call(prompt, expect_json=True))

    def summarize_admin_metrics(self, metrics: dict) -> str:
        prompt = f'Summarize these verified aggregate metrics in 3 concise sentences without inventing numbers: {json.dumps(metrics)}'
        return self._call(prompt, expect_json=False).strip()
