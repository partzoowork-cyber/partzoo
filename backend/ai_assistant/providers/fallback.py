import re
from difflib import get_close_matches
from .base import AIProvider


PART_SYNONYMS = {
    'break': 'brake',
    'brakes': 'brake',
    'breke': 'brake',
    'pad': 'brake pad',
    'pads': 'brake pad',
    'disc': 'rotor',
    'rotors': 'brake rotor',
    'clutch plate': 'clutch',
    'shocker': 'shock absorber',
    'shockers': 'shock absorber',
    'headlamp': 'headlight',
    'head light': 'headlight',
    'wiper': 'wiper blade',
    'oilfilter': 'oil filter',
    'airfilter': 'air filter',
    'sparkplug': 'spark plug',
    'plug': 'spark plug',
    'batt': 'battery',
    'batry': 'battery',
}

STOP_WORDS = {
    'find', 'search', 'show', 'me', 'for', 'a', 'an', 'the', 'of', 'my',
    'under', 'below', 'less', 'than', 'above', 'over', 'rs', 'inr', 'rupees',
    'price', 'cheap', 'best', 'good', 'need', 'want', 'buy', 'part', 'parts', 'spare',
}


class HeuristicFallbackProvider(AIProvider):
    """Deterministic, zero-dependency fallback when external AI providers are disabled or unavailable."""

    name = 'fallback'

    def parse_search_query(self, query: str, known_makes: list[str], known_models: list[str], known_categories: list[str]) -> dict:
        raw = query.strip()
        lower = raw.lower()
        corrections = []

        # Spelling / synonym normalization
        normalized = lower
        for typo, canon in PART_SYNONYMS.items():
            if re.search(rf'\b{re.escape(typo)}\b', normalized):
                if typo != canon:
                    corrections.append({'from': typo, 'to': canon})
                normalized = re.sub(rf'\b{re.escape(typo)}\b', canon, normalized)

        # Extract price ceiling ("under 3000", "under ₹3,000", "below rs 2500")
        max_price = None
        min_price = None
        m_max = re.search(r'(?:under|below|less than|max|upto|up to)\s*(?:₹|rs\.?|inr)?\s*([\d,]+)', normalized)
        if m_max:
            max_price = int(m_max.group(1).replace(',', ''))
        m_min = re.search(r'(?:above|over|more than|min)\s*(?:₹|rs\.?|inr)?\s*([\d,]+)', normalized)
        if m_min:
            min_price = int(m_min.group(1).replace(',', ''))

        # Extract 4-digit vehicle year (1990-2030)
        year = None
        m_year = re.search(r'\b(199\d|20[0-2]\d|2030)\b', normalized)
        if m_year:
            year = int(m_year.group(1))

        # Match known vehicle make & model
        matched_make = None
        for mk in known_makes:
            if mk.lower() in normalized:
                matched_make = mk
                break

        matched_model = None
        for md in known_models:
            if md.lower() in normalized:
                matched_model = md
                break

        # Fuzzy fallback for misspelled make/model
        words = re.findall(r'[a-z0-9]+', normalized)
        if not matched_make and known_makes:
            lower_makes = {m.lower(): m for m in known_makes}
            for w in words:
                if len(w) >= 4:
                    hit = get_close_matches(w, list(lower_makes.keys()), n=1, cutoff=0.82)
                    if hit:
                        matched_make = lower_makes[hit[0]]
                        if w != hit[0]:
                            corrections.append({'from': w, 'to': matched_make})
                        break

        if not matched_model and known_models:
            lower_models = {m.lower(): m for m in known_models}
            for w in words:
                if len(w) >= 4:
                    hit = get_close_matches(w, list(lower_models.keys()), n=1, cutoff=0.82)
                    if hit:
                        matched_model = lower_models[hit[0]]
                        if w != hit[0]:
                            corrections.append({'from': w, 'to': matched_model})
                        break

        # Match category
        matched_category = None
        for cat in known_categories:
            cat_tokens = [t for t in re.findall(r'[a-z]+', cat.lower()) if len(t) > 2]
            if cat.lower() in normalized or any(t in normalized for t in cat_tokens):
                matched_category = cat
                break

        # Build clean part keyword string
        remove_tokens = set(STOP_WORDS)
        if matched_make:
            remove_tokens.update(matched_make.lower().split())
        if matched_model:
            remove_tokens.update(matched_model.lower().split())
        if year:
            remove_tokens.add(str(year))
        if max_price is not None:
            remove_tokens.add(str(max_price))
        if min_price is not None:
            remove_tokens.add(str(min_price))

        clean_words = [w for w in re.findall(r'[a-z0-9]+', normalized) if w not in remove_tokens and not w.isdigit()]
        keywords = ' '.join(clean_words).strip()

        suggested_terms = []
        if matched_make and matched_model:
            suggested_terms.append(f'{matched_make} {matched_model} brake pads')
            suggested_terms.append(f'{matched_make} {matched_model} oil filter')
        if not keywords and known_categories:
            suggested_terms.extend(known_categories[:4])

        return {
            'keywords': keywords,
            'make': matched_make,
            'model': matched_model,
            'year': year,
            'category': matched_category,
            'min_price': min_price,
            'max_price': max_price,
            'corrections': corrections,
            'suggested_terms': suggested_terms[:5],
            'suggested_categories': ([matched_category] if matched_category else known_categories[:4]),
        }

    def draft_listing(self, specs: dict) -> dict:
        part_name = specs.get('part_name', 'Spare Part').strip()
        brand = specs.get('brand', '').strip()
        condition = specs.get('condition', 'OEM').upper()
        vehicles = specs.get('compatible_vehicles', '').strip()
        key_features = specs.get('notes', '').strip()
        sku = specs.get('sku', '').strip()

        title_parts = [p for p in [brand, part_name] if p]
        if vehicles:
            title_parts.append(f'for {vehicles}')
        title = ' '.join(title_parts)[:200]

        desc_lines = [
            f'High-quality {condition} {brand + " " if brand else ""}{part_name} engineered for reliable performance and durability.',
        ]
        if vehicles:
            desc_lines.append(f'Compatible Vehicles: {vehicles}. Please verify fitment with your vehicle model and year before ordering.')
        if sku:
            desc_lines.append(f'Part Number / SKU: {sku}.')
        if key_features:
            desc_lines.append(f'Additional Details: {key_features}.')
        desc_lines.append('Carefully inspected and packaged for safe delivery.')

        return {
            'title': title,
            'description': '\n\n'.join(desc_lines),
            'highlights': [
                f'Condition: {condition}',
                f'Brand: {brand or "Standard"}',
                f'Fitment: {vehicles or "Check compatibility chart"}',
            ],
        }

    def summarize_admin_metrics(self, metrics: dict) -> str:
        u = metrics.get('users', {})
        c = metrics.get('catalog', {})
        o = metrics.get('orders', {})
        s = metrics.get('support', {})
        parts = [
            f"Platform currently has {u.get('total', 0)} accounts ({u.get('customers', 0)} customers, "
            f"{u.get('dealers', 0)} dealers, {u.get('workshops', 0)} workshops) with "
            f"{u.get('pending_verification', 0)} seller verifications awaiting review.",
            f"Catalog holds {c.get('published_products', 0)} published parts out of {c.get('total_products', 0)} total, "
            f"with {c.get('low_stock_products', 0)} low-stock and {c.get('out_of_stock_products', 0)} out-of-stock listings.",
            f"Orders total {o.get('total_orders', 0)} generating {o.get('gross_sales', 0):.2f} in gross sales "
            f"and {o.get('platform_commission', 0):.2f} in platform commission.",
        ]
        if o.get('open_disputes', 0) or s.get('open_tickets', 0):
            parts.append(
                f"Action items: {o.get('open_disputes', 0)} open disputes and {s.get('open_tickets', 0)} open support tickets."
            )
        return ' '.join(parts)
