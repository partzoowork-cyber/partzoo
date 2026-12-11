from abc import ABC, abstractmethod


class AIProvider(ABC):
    """Abstract interface so Partzzo can swap AI providers without touching business logic."""

    name: str = 'base'

    @abstractmethod
    def parse_search_query(self, query: str, known_makes: list[str], known_models: list[str], known_categories: list[str]) -> dict:
        """Convert natural language into structured filter intent (never invents products)."""

    @abstractmethod
    def draft_listing(self, specs: dict) -> dict:
        """Draft a spare-part title, description, and bullet highlights from seller-provided facts."""

    @abstractmethod
    def summarize_admin_metrics(self, metrics: dict) -> str:
        """Summarize verified database aggregate metrics into an executive brief."""
