"""Resolve approved alternate orders for exact N4 content revisions."""

from __future__ import annotations

from collections import Counter
from functools import cache
from pathlib import Path

from pydantic import TypeAdapter

from app.schemas.common import CamelModel

_MANIFEST = Path(__file__).resolve().parents[1] / "data" / "sentence_arrange_alternatives" / "n4.json"


class _AlternateTokenOrdersRule(CamelModel):
    order: int
    korean_sentence: str
    japanese_sentence: str
    tokens: list[str]
    alternate_token_orders: list[list[str]]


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
def _load_rules() -> dict[int, _AlternateTokenOrdersRule]:
    rules = TypeAdapter(list[_AlternateTokenOrdersRule]).validate_json(_MANIFEST.read_bytes(), strict=True)
    by_order: dict[int, _AlternateTokenOrdersRule] = {}
    for rule in rules:
        if rule.order in by_order or not valid_alternate_token_orders(rule.tokens, rule.alternate_token_orders):
            raise ValueError(f"Invalid N4 alternate token orders for item {rule.order}")
        by_order[rule.order] = rule
    return by_order


def n4_alternate_token_orders(*, order: int, korean_sentence: str, japanese_sentence: str, tokens: list[str]) -> list[list[str]] | None:
    rule = _load_rules().get(order)
    if rule is None or (rule.korean_sentence, rule.japanese_sentence, rule.tokens) != (korean_sentence, japanese_sentence, tokens):
        return None
    return [order.copy() for order in rule.alternate_token_orders]
