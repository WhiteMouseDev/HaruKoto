"""Resolve reviewed content for exact sentence-arrangement revisions."""

from __future__ import annotations

from collections import Counter
from functools import cache
from pathlib import Path

from pydantic import TypeAdapter

from app.schemas.common import CamelModel

_MANIFEST_DIR = Path(__file__).resolve().parents[1] / "data" / "sentence_arrange_alternatives"
_MANIFEST_BY_LEVEL = {"N4": _MANIFEST_DIR / "n4.json", "N5": _MANIFEST_DIR / "n5.json"}


class _AlternateTokenOrdersRule(CamelModel):
    order: int
    korean_sentence: str
    japanese_sentence: str
    tokens: list[str]
    alternate_token_orders: list[list[str]]
    previous_korean_sentence: str | None = None
    explanation: str | None = None
    word_order_note: str | None = None


def valid_alternate_token_orders(tokens: list[str], alternatives: object) -> bool:
    if not isinstance(alternatives, list) or not alternatives:
        return False

    token_counts = Counter(tokens)
    seen = {tuple(tokens)}
    for order in alternatives:
        if not isinstance(order, list) or not all(isinstance(token, str) for token in order):
            return False
        if Counter(order) != token_counts or tuple(order) in seen:
            return False
        seen.add(tuple(order))
    return True


@cache
def _load_rules(jlpt_level: str) -> dict[int, _AlternateTokenOrdersRule]:
    rules = TypeAdapter(list[_AlternateTokenOrdersRule]).validate_json(_MANIFEST_BY_LEVEL[jlpt_level].read_bytes(), strict=True)
    by_order: dict[int, _AlternateTokenOrdersRule] = {}
    for rule in rules:
        if rule.order in by_order or not valid_alternate_token_orders(rule.tokens, rule.alternate_token_orders):
            raise ValueError(f"Invalid {jlpt_level} alternate token orders for item {rule.order}")
        by_order[rule.order] = rule
    return by_order


def resolve_sentence_arrange_review(
    *, jlpt_level: str, order: int, korean_sentence: str, japanese_sentence: str, tokens: list[str]
) -> _AlternateTokenOrdersRule | None:
    if jlpt_level not in _MANIFEST_BY_LEVEL:
        return None

    rule = _load_rules(jlpt_level).get(order)
    if (
        rule is None
        or korean_sentence not in (rule.korean_sentence, rule.previous_korean_sentence)
        or (rule.japanese_sentence, rule.tokens) != (japanese_sentence, tokens)
    ):
        return None
    return rule.model_copy(deep=True)
