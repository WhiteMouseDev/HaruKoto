"""Private, read-only feedback for one confirmed sentence arrangement."""

from typing import Annotated
from uuid import UUID

from fastapi import APIRouter, Depends, HTTPException, Path
from sqlalchemy.ext.asyncio import AsyncSession

from app.db.session import get_db
from app.dependencies import get_current_user
from app.models.user import User
from app.routers.lesson_submissions import PrivateSubmissionRoute
from app.schemas.lesson import LessonReorderFeedbackRequest, LessonReorderFeedbackResponse, LessonSubmissionErrorResponse
from app.services.lesson_command import LessonServiceError
from app.services.lesson_reorder_feedback import grade_lesson_reorder
from app.services.lesson_submission import NO_STORE_HEADERS

router = APIRouter(route_class=PrivateSubmissionRoute)

_PRIVATE_RESPONSE_HEADERS = {"Cache-Control": {"schema": {"type": "string"}, "description": "private, no-store"}}


@router.post(
    "/{lesson_id}/questions/{question_order}/reorder-feedback",
    response_model=LessonReorderFeedbackResponse,
    status_code=200,
    responses={
        200: {"headers": _PRIVATE_RESPONSE_HEADERS},
        **{
            status: {
                "model": LessonSubmissionErrorResponse,
                "description": description,
                "headers": _PRIVATE_RESPONSE_HEADERS,
            }
            for status, description in {
                400: "채점할 수 없는 배열 문항 또는 잘못된 배열 답안",
                401: "로그인 필요",
                403: "원래 계정과 인증 계정 불일치 또는 접근 불가",
                404: "공개 레슨 또는 문항을 찾을 수 없음",
                409: "현재 공개된 레슨과 채점 버전이 다름",
                422: "요청 구조 검증 실패",
            }.items()
        },
    },
)
async def get_reorder_feedback(
    lesson_id: UUID,
    question_order: Annotated[int, Path(ge=1)],
    body: LessonReorderFeedbackRequest,
    user: User = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
) -> LessonReorderFeedbackResponse:
    try:
        return await grade_lesson_reorder(db, user, lesson_id=lesson_id, question_order=question_order, request=body)
    except LessonServiceError as exc:
        raise HTTPException(status_code=exc.status_code, detail=exc.detail, headers=NO_STORE_HEADERS) from exc
