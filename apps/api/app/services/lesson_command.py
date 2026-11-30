from __future__ import annotations

import logging
from dataclasses import dataclass
from datetime import UTC, datetime
from typing import Any
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.exc import InvalidRequestError
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from app.models.lesson import Lesson, LessonItemLink, UserLessonProgress
from app.models.user import User
from app.schemas.lesson import AnswerSubmission
from app.services.gamification import calculate_level
from app.services.srs import AnswerResult, process_answer, register_items_from_lesson
from app.services.study_day_recording import lock_study_user
from app.utils.constants import REWARDS

logger = logging.getLogger(__name__)

SRS_ANSWER_FAILURE_DETAIL = "레슨 복습 상태 업데이트에 실패했습니다. 잠시 후 다시 시도해주세요"
SRS_REGISTRATION_FAILURE_DETAIL = "레슨 복습 카드 등록에 실패했습니다. 잠시 후 다시 시도해주세요"
SRS_MAPPING_FAILURE_DETAIL = "레슨의 복습 항목 연결을 확인할 수 없습니다. 잠시 후 다시 시도해주세요"


class LessonServiceError(Exception):
    def __init__(self, status_code: int, detail: str) -> None:
        self.status_code = status_code
        self.detail = detail
        super().__init__(detail)


@dataclass(slots=True)
class LessonProgressResult:
    status: str
    attempts: int
    score_correct: int
    score_total: int
    started_at: datetime | None
    completed_at: datetime | None
    srs_registered_at: datetime | None


@dataclass(slots=True)
class LessonQuestionResult:
    order: int
    is_correct: bool
    correct_answer: str | None
    correct_order: list[str] | None
    explanation: str | None
    state_before: str | None
    state_after: str | None
    next_review_at: str | None
    is_provisional_phase: bool


@dataclass(slots=True)
class LessonSubmitResult:
    score_correct: int
    score_total: int
    results: list[LessonQuestionResult]
    status: str
    srs_items_registered: int
    xp_earned: int


async def lock_lesson_user(db: AsyncSession, user_id: UUID) -> None:
    """Serialize lesson start with submits that lock the same user through lock_study_user.

    NO KEY UPDATE is compatible with FK KEY SHARE locks. Do not replace this
    with FOR UPDATE, which can deadlock against in-flight lesson child inserts.
    """
    found = await db.scalar(select(User.id).where(User.id == user_id).with_for_update(key_share=True))
    if found is None:
        raise LessonServiceError(status_code=403, detail="학습 계정을 확인할 수 없습니다")


async def start_lesson_progress(
    db: AsyncSession,
    user: User,
    *,
    lesson_id: UUID,
) -> LessonProgressResult:
    await lock_lesson_user(db, user.id)
    lesson = await db.get(Lesson, lesson_id)
    if lesson is None or not lesson.is_published:
        raise LessonServiceError(status_code=404, detail="레슨을 찾을 수 없습니다")

    result = await db.execute(
        select(UserLessonProgress).where(
            UserLessonProgress.user_id == user.id,
            UserLessonProgress.lesson_id == lesson_id,
        )
    )
    progress = result.scalar_one_or_none()

    now = datetime.now(UTC)
    if progress is None:
        progress = UserLessonProgress(
            user_id=user.id,
            lesson_id=lesson_id,
            status="IN_PROGRESS",
            started_at=now,
        )
        db.add(progress)
    elif progress.status == "NOT_STARTED":
        progress.status = "IN_PROGRESS"
        progress.started_at = now

    await db.commit()
    await db.refresh(progress)

    return LessonProgressResult(
        status=progress.status,
        attempts=progress.attempts,
        score_correct=progress.score_correct,
        score_total=progress.score_total,
        started_at=progress.started_at,
        completed_at=progress.completed_at,
        srs_registered_at=getattr(progress, "srs_registered_at", None),
    )


def _grade_answer(answer: AnswerSubmission, question_data: dict[str, Any]) -> bool:
    question_type = question_data.get("type", "")
    if question_type == "SENTENCE_REORDER":
        return bool(answer.submitted_order == question_data.get("correct_order", []))
    return bool(answer.selected_answer == question_data.get("correct_answer", ""))


def _validate_answers_payload(
    *,
    questions_raw: list[dict[str, Any]],
    answers: list[AnswerSubmission],
) -> None:
    expected_orders = [question["order"] for question in questions_raw]
    submitted_orders = [answer.order for answer in answers]

    if len(submitted_orders) != len(expected_orders):
        raise LessonServiceError(
            status_code=400,
            detail="모든 레슨 문항에 답변해야 제출할 수 있습니다",
        )

    if len(set(submitted_orders)) != len(submitted_orders):
        raise LessonServiceError(
            status_code=400,
            detail="중복된 문항 답변은 제출할 수 없습니다",
        )

    if set(submitted_orders) != set(expected_orders):
        raise LessonServiceError(
            status_code=400,
            detail="제출한 답변 문항이 레슨 구성과 일치하지 않습니다",
        )

    answer_by_order = {answer.order: answer for answer in answers}
    for question in questions_raw:
        order = question["order"]
        question_type = question.get("type", "")
        answer = answer_by_order[order]

        if question_type == "SENTENCE_REORDER":
            if not answer.submitted_order:
                raise LessonServiceError(
                    status_code=400,
                    detail=f"{order}번 문항의 배열 답안이 필요합니다",
                )
            if answer.selected_answer is not None:
                raise LessonServiceError(
                    status_code=400,
                    detail=f"{order}번 문항은 선택형 답안을 제출할 수 없습니다",
                )
            continue

        if answer.selected_answer is None or answer.selected_answer.strip() == "":
            raise LessonServiceError(
                status_code=400,
                detail=f"{order}번 문항의 선택 답안이 필요합니다",
            )
        if answer.submitted_order is not None:
            raise LessonServiceError(
                status_code=400,
                detail=f"{order}번 문항은 배열 답안을 제출할 수 없습니다",
            )


def _map_questions_to_links(lesson: Lesson, questions_raw: list[dict[str, Any]]) -> dict[int, LessonItemLink]:
    """Validate every assessment target before any SRS or progress writes.

    Question display order and lesson item display order are unrelated. Only an
    explicit, unambiguous linked UUID (or a reviewed exclusion) is accepted.
    """
    question_to_link: dict[int, LessonItemLink] = {}

    for question in questions_raw:
        order = question["order"]
        reference_fields = [field for field in ("vocabulary_id", "grammar_id") if field in question]
        if "srs_skip_reason" in question:
            reason = question["srs_skip_reason"]
            if not reference_fields and isinstance(reason, str) and reason.strip():
                continue
            raise LessonServiceError(status_code=409, detail=SRS_MAPPING_FAILURE_DETAIL)

        if len(reference_fields) != 1:
            raise LessonServiceError(status_code=409, detail=SRS_MAPPING_FAILURE_DETAIL)
        field = reference_fields[0]
        raw_id = question[field]
        if not isinstance(raw_id, (str, UUID)):
            raise LessonServiceError(status_code=409, detail=SRS_MAPPING_FAILURE_DETAIL)
        try:
            item_id = UUID(str(raw_id))
        except ValueError as exc:
            raise LessonServiceError(status_code=409, detail=SRS_MAPPING_FAILURE_DETAIL) from exc

        item_type = "WORD" if field == "vocabulary_id" else "GRAMMAR"
        matching_links = [link for link in lesson.item_links if link.item_type == item_type and getattr(link, field) == item_id]
        if len(matching_links) != 1:
            raise LessonServiceError(status_code=409, detail=SRS_MAPPING_FAILURE_DETAIL)
        question_to_link[order] = matching_links[0]

    return question_to_link


async def submit_lesson_attempt(
    db: AsyncSession,
    user: User,
    *,
    lesson_id: UUID,
    answers: list[AnswerSubmission],
) -> LessonSubmitResult:
    try:
        try:
            await lock_study_user(db, user)
        except InvalidRequestError as exc:
            raise LessonServiceError(status_code=403, detail="학습 계정을 확인할 수 없습니다") from exc
        result = await apply_lesson_attempt(db, user, lesson_id=lesson_id, answers=answers)
        await db.commit()
        return result
    except Exception:
        await db.rollback()
        raise


def award_lesson_xp(user: User, amount: int) -> None:
    # DailyProgress.xp_earned also feeds the existing daily quiz goal.
    user.experience_points += amount
    user.level = calculate_level(user.experience_points)["level"]


async def apply_lesson_attempt(
    db: AsyncSession,
    user: User,
    *,
    lesson_id: UUID,
    answers: list[AnswerSubmission],
) -> LessonSubmitResult:
    """Grade and reward a lesson attempt inside the caller's locked transaction."""
    result = await db.execute(select(Lesson).where(Lesson.id == lesson_id).options(selectinload(Lesson.item_links)))
    lesson = result.scalar_one_or_none()
    if lesson is None:
        raise LessonServiceError(status_code=404, detail="레슨을 찾을 수 없습니다")

    questions_raw = (lesson.content_jsonb or {}).get("questions", [])
    _validate_answers_payload(
        questions_raw=questions_raw,
        answers=answers,
    )
    answer_key = {question["order"]: question for question in questions_raw}
    question_to_link = _map_questions_to_links(lesson, questions_raw)

    srs_items_registered = 0
    has_srs_items = any(link.item_type in ("WORD", "GRAMMAR") for link in lesson.item_links)
    try:
        async with db.begin_nested():
            srs_items_registered = await register_items_from_lesson(
                db=db,
                user_id=user.id,
                lesson_id=lesson_id,
                item_links=list(lesson.item_links),
            )
    except Exception as exc:
        logger.warning(
            "SRS register_items_from_lesson failed for lesson %s",
            lesson_id,
            exc_info=True,
        )
        raise LessonServiceError(
            status_code=500,
            detail=SRS_REGISTRATION_FAILURE_DETAIL,
        ) from exc

    results: list[LessonQuestionResult] = []
    correct_count = 0

    for answer in answers:
        question_data = answer_key.get(answer.order)
        if question_data is None:
            continue

        is_correct = _grade_answer(answer, question_data)
        if is_correct:
            correct_count += 1

        srs_result: AnswerResult | None = None
        link = question_to_link.get(answer.order)
        if link is not None:
            item_id = link.vocabulary_id if link.item_type == "WORD" else link.grammar_id
            if item_id is not None:
                try:
                    async with db.begin_nested():
                        srs_result = await process_answer(
                            db=db,
                            user_id=user.id,
                            item_type=link.item_type,
                            item_id=item_id,
                            is_correct=is_correct,
                            direction="JP_KR",
                            response_ms=answer.response_ms,
                            session_id=None,
                            lesson_id=lesson_id,
                        )
                except Exception as exc:
                    logger.warning(
                        "SRS process_answer failed for item %s in lesson %s",
                        item_id,
                        lesson_id,
                        exc_info=True,
                    )
                    raise LessonServiceError(
                        status_code=500,
                        detail=SRS_ANSWER_FAILURE_DETAIL,
                    ) from exc

        results.append(
            LessonQuestionResult(
                order=answer.order,
                is_correct=is_correct,
                correct_answer=question_data.get("correct_answer"),
                correct_order=question_data.get("correct_order"),
                explanation=question_data.get("explanation"),
                state_before=srs_result["state_before"] if srs_result else None,
                state_after=srs_result["state_after"] if srs_result else None,
                next_review_at=srs_result["next_review_at"] if srs_result else None,
                is_provisional_phase=srs_result["is_provisional_phase"] if srs_result else False,
            )
        )

    total = len(questions_raw)
    progress_result = await db.execute(
        select(UserLessonProgress).where(
            UserLessonProgress.user_id == user.id,
            UserLessonProgress.lesson_id == lesson_id,
        )
    )
    progress = progress_result.scalar_one_or_none()
    first_completion = progress is None or progress.status != "COMPLETED"
    now = datetime.now(UTC)

    if progress is None:
        progress = UserLessonProgress(
            user_id=user.id,
            lesson_id=lesson_id,
            status="COMPLETED",
            attempts=1,
            score_correct=correct_count,
            score_total=total,
            started_at=now,
            completed_at=now,
            srs_registered_at=now if has_srs_items else None,
        )
        db.add(progress)
    else:
        progress.attempts += 1
        progress.score_correct = correct_count
        progress.score_total = total
        progress.status = "COMPLETED"
        progress.completed_at = now
        if has_srs_items and progress.srs_registered_at is None:
            progress.srs_registered_at = now

    xp_earned = REWARDS.LESSON_FIRST_COMPLETION_XP if first_completion else 0
    if xp_earned:
        award_lesson_xp(user, xp_earned)

    return LessonSubmitResult(
        score_correct=correct_count,
        score_total=total,
        results=results,
        status=progress.status,
        srs_items_registered=srs_items_registered,
        xp_earned=xp_earned,
    )
