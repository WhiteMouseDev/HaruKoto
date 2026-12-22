from __future__ import annotations

import contextlib
import uuid
from typing import Any

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import Grammar, SentenceArrangeQuestion, StudyStage, Vocabulary
from app.schemas.quiz import MatchingPair, QuizOption, QuizQuestion


def extract_questions_data(raw_data: Any) -> list[dict[str, Any]]:
    """Normalize session question payloads into the canonical question list."""
    raw_questions = raw_data.get("questions") if isinstance(raw_data, dict) else raw_data
    if not isinstance(raw_questions, list):
        return []
    seen: set[str] = set()
    for question in raw_questions:
        if not isinstance(question, dict) or not isinstance(question.get("id"), str):
            return []
        question_id = question["id"]
        try:
            if str(uuid.UUID(question_id)) != question_id or question_id in seen:
                return []
        except ValueError:
            return []
        seen.add(question_id)
    # Never translate an unknown legacy serializer or silently drop a bad item.
    return list(raw_questions)


def build_response_questions(questions: list[dict[str, Any]]) -> list[QuizQuestion]:
    """Convert stored quiz question payloads into API response schemas."""
    response_questions: list[QuizQuestion] = []
    for question in questions:
        response_questions.append(
            QuizQuestion(
                question_id=question["id"],
                question_text=question["question"],
                question_sub_text=question.get("questionSubText"),
                hint=question.get("hint"),
                options=[QuizOption(**option) for option in question["options"]],
                correct_option_id=question.get("correctOptionId"),
                translation=question.get("translation"),
                tokens=question.get("tokens"),
                alternate_token_orders=question.get("alternateTokenOrders"),
                word_order_note=question.get("wordOrderNote"),
                distractors=question.get("distractors"),
                japanese_sentence=question.get("japaneseSentence"),
                explanation=question.get("explanation"),
            )
        )
    return response_questions


def build_session_questions_data(
    questions: list[dict[str, Any]],
    *,
    stage_id: uuid.UUID | None = None,
    mode: str | None = None,
    matching_pairs: list[MatchingPair] | None = None,
) -> dict[str, Any] | list[dict[str, Any]]:
    """Persist question payloads in the existing shape while attaching metadata when needed."""
    metadata: dict[str, Any] = {}
    if stage_id is not None:
        metadata["stage_id"] = str(stage_id)
    if mode is not None:
        metadata["mode"] = mode
    if matching_pairs is not None:
        metadata["matchingPairs"] = [pair.model_dump() for pair in matching_pairs]

    if not metadata:
        return questions

    return {**metadata, "questions": questions}


async def fetch_stage_content_ids(db: AsyncSession, stage_id: uuid.UUID) -> tuple[StudyStage | None, list[uuid.UUID]]:
    """Fetch a stage and coerce its content ids into UUID values."""
    stage = await db.get(StudyStage, stage_id)
    if not stage:
        return None, []

    raw_ids = stage.content_ids if isinstance(stage.content_ids, list) else []
    content_uuids: list[uuid.UUID] = []
    for content_id in raw_ids:
        with contextlib.suppress(ValueError):
            content_uuids.append(uuid.UUID(str(content_id)))
    return stage, content_uuids


async def generate_matching_pairs(
    db: AsyncSession,
    stage: StudyStage | None,
    content_uuids: list[uuid.UUID],
    count: int,
    *,
    quiz_type: str,
    jlpt_level: str,
) -> tuple[list[dict[str, Any]], list[MatchingPair]]:
    """Generate question payloads and pair data for matching mode."""
    questions: list[dict[str, Any]] = []
    matching_pairs: list[MatchingPair] = []
    category = stage.category if stage is not None else quiz_type

    if category == "VOCABULARY":
        vocab_query = select(Vocabulary).where(
            Vocabulary.id.in_(content_uuids) if stage is not None else Vocabulary.jlpt_level == jlpt_level
        )
        vocab_result = await db.execute(vocab_query.order_by(func.random()).limit(count))
        vocab_items = vocab_result.scalars().all()
        for vocab in vocab_items:
            pair_id = str(uuid.uuid4())
            matching_pairs.append(MatchingPair(id=pair_id, word=vocab.word, meaning=vocab.meaning_ko))
            questions.append(
                {
                    "id": str(vocab.id),
                    "type": "VOCABULARY",
                    "question": vocab.word,
                    "questionSubText": vocab.reading,
                    "options": [],
                    "correctOptionId": pair_id,
                    "word": vocab.word,
                    "meaningKo": vocab.meaning_ko,
                }
            )
    elif category == "GRAMMAR":
        grammar_query = select(Grammar).where(Grammar.id.in_(content_uuids) if stage is not None else Grammar.jlpt_level == jlpt_level)
        grammar_result = await db.execute(grammar_query.order_by(func.random()).limit(count))
        grammar_items = grammar_result.scalars().all()
        for grammar in grammar_items:
            pair_id = str(uuid.uuid4())
            matching_pairs.append(MatchingPair(id=pair_id, word=grammar.pattern, meaning=grammar.meaning_ko))
            questions.append(
                {
                    "id": str(grammar.id),
                    "type": "GRAMMAR",
                    "question": grammar.pattern,
                    "options": [],
                    "correctOptionId": pair_id,
                    "pattern": grammar.pattern,
                    "meaningKo": grammar.meaning_ko,
                }
            )
    elif category == "SENTENCE":
        sentence_result = await db.execute(
            select(SentenceArrangeQuestion).where(SentenceArrangeQuestion.id.in_(content_uuids)).order_by(func.random()).limit(count)
        )
        sentence_items = sentence_result.scalars().all()
        for item in sentence_items:
            pair_id = str(uuid.uuid4())
            matching_pairs.append(MatchingPair(id=pair_id, word=item.korean_sentence, meaning=item.japanese_sentence))
            questions.append(
                {
                    "id": str(item.id),
                    "type": "SENTENCE_ARRANGE",
                    "question": item.korean_sentence,
                    "japaneseSentence": item.japanese_sentence,
                    "options": [],
                    "correctOptionId": pair_id,
                }
            )

    return questions, matching_pairs
