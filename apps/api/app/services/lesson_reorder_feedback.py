"""Grade one confirmed sentence arrangement without writing learning progress."""

from collections import Counter
from collections.abc import Iterable
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.content import Vocabulary
from app.models.lesson import LessonItemLink
from app.models.user import User
from app.schemas.lesson import LessonReorderFeedbackRequest, LessonReorderFeedbackResponse, Question
from app.services.lesson_command import LessonServiceError
from app.services.lesson_question_feedback import load_feedback_question
from app.services.lesson_submission import assert_submission_owner


def reorder_answer_key(question: Question) -> list[str] | None:
    tokens = question.tokens
    correct_order = question.correct_order
    if (
        question.type != "SENTENCE_REORDER"
        or question.order < 1
        or not tokens
        or not correct_order
        or len(tokens) > 256
        or not all(1 <= len(token) <= 4096 for token in tokens)
        or Counter(tokens) != Counter(correct_order)
    ):
        return None
    return correct_order


def is_valid_reorder_submission(question: Question, submitted_order: list[str], vocabulary_words: Iterable[str]) -> bool:
    tokens = question.tokens or []
    if question.type != "SENTENCE_REORDER" or not tokens or len(submitted_order) != len(tokens):
        return False

    distractors = {word for word in vocabulary_words if word.strip() and word not in tokens}
    submitted = Counter(submitted_order)
    allowed = Counter(tokens) + Counter(dict.fromkeys(distractors, 1))
    return submitted <= allowed and len(submitted.keys() & distractors) <= 3


async def grade_lesson_reorder(
    db: AsyncSession,
    user: User,
    *,
    lesson_id: UUID,
    question_order: int,
    request: LessonReorderFeedbackRequest,
) -> LessonReorderFeedbackResponse:
    assert_submission_owner(user, request.expected_user_id)
    question, version = await load_feedback_question(
        db, lesson_id=lesson_id, question_order=question_order, feedback_version=request.feedback_version
    )
    correct_order = reorder_answer_key(question)
    if correct_order is None:
        raise LessonServiceError(status_code=400, detail="이 문항은 문장 배열에서 채점할 수 없습니다")

    submitted = request.submitted_order
    distractors = set(submitted).difference(correct_order)
    if len(submitted) != len(correct_order) or len(distractors) > 3:
        raise LessonServiceError(status_code=400, detail="이 문항에 있는 단어로 문장을 배열해 주세요")

    linked_words: Iterable[str] = ()
    if distractors:
        linked_words = await db.scalars(
            select(Vocabulary.word)
            .join(LessonItemLink, LessonItemLink.vocabulary_id == Vocabulary.id)
            .where(
                LessonItemLink.lesson_id == lesson_id,
                LessonItemLink.item_type == "WORD",
                Vocabulary.word.in_(distractors),
            )
        )
    if not is_valid_reorder_submission(question, submitted, linked_words):
        raise LessonServiceError(status_code=400, detail="이 문항에 있는 단어로 문장을 배열해 주세요")

    correct_positions = [token == expected for token, expected in zip(submitted, correct_order, strict=True)]
    return LessonReorderFeedbackResponse(
        feedback_version=version,
        question_order=question_order,
        submitted_order=submitted,
        correct_positions=correct_positions,
        is_correct=all(correct_positions),
    )
