"""Shared version and published-question lookup for read-only feedback."""

from datetime import UTC, datetime
from uuid import UUID

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.lesson import Lesson
from app.schemas.lesson import LessonContent, Question
from app.services.lesson_command import LessonServiceError


def lesson_feedback_version(updated_at: datetime | None) -> str | None:
    if updated_at is None:
        return None
    if updated_at.tzinfo is None:
        updated_at = updated_at.replace(tzinfo=UTC)
    return updated_at.astimezone(UTC).isoformat()


async def load_feedback_question(db: AsyncSession, *, lesson_id: UUID, question_order: int, feedback_version: str) -> tuple[Question, str]:
    lesson = await db.scalar(select(Lesson).where(Lesson.id == lesson_id, Lesson.is_published.is_(True)))
    if lesson is None:
        raise LessonServiceError(status_code=404, detail="레슨을 찾을 수 없습니다")

    version = lesson_feedback_version(lesson.updated_at)
    if version is None or version != feedback_version:
        raise LessonServiceError(status_code=409, detail="레슨 내용이 변경됐어요. 최신 레슨에서 다시 확인해 주세요.")

    content = LessonContent.model_validate(lesson.content_jsonb or {})
    question = next((item for item in content.questions if item.order == question_order), None)
    if question is None:
        raise LessonServiceError(status_code=404, detail="레슨 문항을 찾을 수 없습니다")

    return question, version
