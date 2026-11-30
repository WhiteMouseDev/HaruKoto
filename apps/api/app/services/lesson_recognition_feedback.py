"""Grade a confirmed recognition choice without writing learning progress."""

from uuid import UUID

from sqlalchemy.ext.asyncio import AsyncSession

from app.models.user import User
from app.schemas.lesson import LessonRecognitionFeedbackRequest, LessonRecognitionFeedbackResponse
from app.services.lesson_command import LessonServiceError
from app.services.lesson_question_feedback import load_feedback_question
from app.services.lesson_submission import assert_submission_owner


async def grade_lesson_recognition(
    db: AsyncSession,
    user: User,
    *,
    lesson_id: UUID,
    question_order: int,
    request: LessonRecognitionFeedbackRequest,
) -> LessonRecognitionFeedbackResponse:
    assert_submission_owner(user, request.expected_user_id)
    question, version = await load_feedback_question(
        db, lesson_id=lesson_id, question_order=question_order, feedback_version=request.feedback_version
    )

    option_ids = {option.id for option in question.options or []}
    correct = question.correct_answer
    if question.type not in {"VOCAB_MCQ", "CONTEXT_CLOZE"} or not correct or correct not in option_ids:
        raise LessonServiceError(status_code=400, detail="이 문항은 이해 체크에서 채점할 수 없습니다")
    if request.selected_answer not in option_ids:
        raise LessonServiceError(status_code=400, detail="이 문항에 있는 답안을 선택해 주세요")

    return LessonRecognitionFeedbackResponse(
        feedback_version=version,
        question_order=question_order,
        selected_answer=request.selected_answer,
        correct_answer=correct,
        is_correct=request.selected_answer == correct,
        explanation=question.explanation,
    )
