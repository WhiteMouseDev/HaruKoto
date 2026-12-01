from __future__ import annotations

import random
import re
import unicodedata
import uuid
from collections.abc import Sequence
from typing import Any, Protocol

from app.schemas.quiz import QuizOption
from app.utils.constants import QUIZ_CONFIG

OptionPayload = dict[str, str]
QuestionPayload = dict[str, Any]
type ArrangeDistractorCandidate = tuple[str, Sequence[str]]

_HIRAGANA_READING = re.compile(r"[ぁ-ゖゝゞ][ぁ-ゖゝゞー]*")
_KATAKANA_WORD = re.compile(r"[ァ-ヺヽヾ][ァ-ヺヽヾー]*")
_HAS_HIRAGANA = re.compile(r"[ぁ-ゖゝゞ]")
_HAS_KATAKANA = re.compile(r"[ァ-ヺヽヾ]")
_HAS_KANJI = re.compile(r"[㐀-䶿一-鿿々〆\U00020000-\U000323af]")
_KATAKANA_TO_HIRAGANA = str.maketrans({code: code - 0x60 for code in (*range(0x30A1, 0x30F7), 0x30FD, 0x30FE)})


class VocabularyQuestionSource(Protocol):
    @property
    def id(self) -> object: ...

    @property
    def word(self) -> str: ...

    @property
    def reading(self) -> str: ...

    @property
    def meaning_ko(self) -> str: ...


class GrammarQuestionSource(Protocol):
    @property
    def id(self) -> object: ...

    @property
    def pattern(self) -> str: ...

    @property
    def meaning_ko(self) -> str: ...


class ClozeQuestionSource(Protocol):
    @property
    def id(self) -> object: ...

    @property
    def sentence(self) -> str: ...

    @property
    def translation(self) -> str: ...

    @property
    def correct_answer(self) -> str: ...

    @property
    def options(self) -> Any: ...

    @property
    def explanation(self) -> str: ...


class SentenceArrangeQuestionSource(Protocol):
    @property
    def id(self) -> object: ...

    @property
    def korean_sentence(self) -> str: ...

    @property
    def japanese_sentence(self) -> str: ...

    @property
    def tokens(self) -> Any: ...

    @property
    def explanation(self) -> str: ...


def build_options(correct_text: str, wrong_texts: list[str]) -> tuple[list[OptionPayload], str]:
    correct_id = str(uuid.uuid4())
    options = [_build_option_payload(correct_id, correct_text)]
    for wrong_text in wrong_texts:
        options.append(_build_option_payload(str(uuid.uuid4()), wrong_text))
    random.shuffle(options)
    return options, correct_id


def build_vocab_question(
    vocab: VocabularyQuestionSource,
    quiz_type: str,
    options: list[OptionPayload],
    correct_id: str,
) -> QuestionPayload:
    return {
        "id": str(vocab.id),
        "type": quiz_type,
        "question": vocab.word,
        "reading": vocab.reading,
        "questionSubText": vocab.reading,
        "options": options,
        "correctOptionId": correct_id,
        "word": vocab.word,
        "meaningKo": vocab.meaning_ko,
    }


def build_grammar_question(
    grammar: GrammarQuestionSource,
    quiz_type: str,
    options: list[OptionPayload],
    correct_id: str,
) -> QuestionPayload:
    return {
        "id": str(grammar.id),
        "type": quiz_type,
        "question": grammar.pattern,
        "options": options,
        "correctOptionId": correct_id,
        "pattern": grammar.pattern,
        "meaningKo": grammar.meaning_ko,
    }


def build_cloze_question(item: ClozeQuestionSource) -> QuestionPayload:
    correct_id = str(uuid.uuid4())
    options: list[dict[str, Any]] = []
    for option_text in item.options if isinstance(item.options, list) else []:
        option_id = correct_id if option_text == item.correct_answer else str(uuid.uuid4())
        options.append({"id": option_id, "text": option_text})
    return {
        "id": str(item.id),
        "type": "CLOZE",
        "question": item.sentence,
        "translation": item.translation,
        "options": options,
        "correctOptionId": correct_id,
        "explanation": item.explanation,
    }


def build_sentence_arrange_question(
    item: SentenceArrangeQuestionSource, distractor_candidates: Sequence[ArrangeDistractorCandidate] = ()
) -> QuestionPayload:
    tokens = [token["text"] if isinstance(token, dict) else token for token in (item.tokens or [])]
    distractors = _sentence_arrange_distractors(tokens, item.japanese_sentence, distractor_candidates)
    payload: QuestionPayload = {
        "id": str(item.id),
        "type": "SENTENCE_ARRANGE",
        "question": item.korean_sentence,
        "japaneseSentence": item.japanese_sentence,
        "tokens": tokens,
        "explanation": item.explanation,
        "correctOptionId": "",
        "options": [],
    }
    if distractors:
        payload["distractors"] = random.sample(distractors, min(QUIZ_CONFIG.WRONG_OPTIONS_COUNT, len(distractors)))
    return payload


def _sentence_arrange_distractors(tokens: list[Any], sentence: str, candidates: Sequence[ArrangeDistractorCandidate]) -> list[str]:
    canonical_text = "".join(unicodedata.normalize("NFKC", token).strip() for token in tokens if isinstance(token, str))
    # The written reference can use kanji even when the learner sees only kana tiles.
    folded_tiles = canonical_text.translate(_KATAKANA_TO_HIRAGANA)
    folded_reference = _fold_kana(sentence)
    has_hiragana = bool(_HAS_HIRAGANA.search(canonical_text))
    has_katakana = bool(_HAS_KATAKANA.search(canonical_text))
    kana_only = (has_hiragana or has_katakana) and not _HAS_KANJI.search(canonical_text)
    distractors: dict[str, str] = {}

    for word, readings in candidates:
        word = word.strip()
        if not word:
            continue
        normalized_word = unicodedata.normalize("NFKC", word)
        kana_readings = {reading for reading in map(_fold_kana, readings) if _HIRAGANA_READING.fullmatch(reading)}
        spellings = kana_readings | {normalized_word.translate(_KATAKANA_TO_HIRAGANA)}
        if any(spelling in folded_tiles or spelling in folded_reference for spelling in spellings):
            continue
        if kana_only:
            if _KATAKANA_WORD.fullmatch(normalized_word):
                # Loanwords keep their usual spelling and fit only where katakana is already in use.
                if not has_katakana:
                    continue
            elif not has_hiragana or len(kana_readings) != 1:
                continue
            else:
                word = next(iter(kana_readings))
        distractors.setdefault(_fold_kana(word), word)

    return list(distractors.values())


def _fold_kana(value: str) -> str:
    return unicodedata.normalize("NFKC", value).strip().translate(_KATAKANA_TO_HIRAGANA)


def _build_option_payload(option_id: str, text: str) -> OptionPayload:
    option = QuizOption(id=option_id, text=text)
    return {"id": option.id, "text": option.text}
