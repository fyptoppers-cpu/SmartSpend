"""Abstract AI service interface (SRDS FR-19, FR-18). Every model sits behind an adapter so the
active model can be swapped by configuration without touching business logic."""
from abc import ABC, abstractmethod
from dataclasses import dataclass


class AIServiceAdapter(ABC):
    name: str = "base"

    @abstractmethod
    def health(self) -> dict:
        """Return {"adapter": name, "ready": bool, ...} for the admin AI-health view (FR-18)."""


@dataclass(frozen=True)
class CategoryPrediction:
    category: str        # one of the category names, "Other" when falling back
    confidence: float    # 0..1
    model_name: str
    is_fallback: bool    # True → below threshold or no rule matched; user must confirm


class CategorizationAdapter(AIServiceAdapter):
    @abstractmethod
    def predict(self, merchant: str) -> CategoryPrediction:
        ...
