"""Lesson API schemas (request/response)."""

from __future__ import annotations

from datetime import datetime
from typing import Annotated
from uuid import UUID

from pydantic import UUID4, ConfigDict, Field, StrictInt, StrictStr

from app.exceptions import ErrorDetails
from app.schemas.common import CamelModel

# ── Response: 챕터 목록 ──


class LessonSummary(CamelModel):
    id: UUID
    lesson_no: int
    chapter_lesson_no: int
    title: str
    topic: str
    estimated_minutes: int
    status: str = "NOT_STARTED"  # NOT_STARTED | IN_PROGRESS | COMPLETED
    score_correct: int = 0
    score_total: int = 0


class ChapterResponse(CamelModel):
    id: UUID
    jlpt_level: str
    part_no: int
    chapter_no: int
    title: str
    topic: str | None = None
    lessons: list[LessonSummary]
    completed_lessons: int = 0
    total_lessons: int = 0


class ChapterListResponse(CamelModel):
    chapters: list[ChapterResponse]


# ── Response: 레슨 상세 ──


class ScriptLine(CamelModel):
    speaker: str
    voice_id: str
    text: str
    translation: str | None = None


class Reading(CamelModel):
    type: str = "dialogue"
    scene: str | None = None
    script: list[ScriptLine]
    highlights: list[str] = []
    audio_url: str | None = None


class QuestionOption(CamelModel):
    id: str
    text: str


class Question(CamelModel):
    order: int
    type: str  # VOCAB_MCQ | CONTEXT_CLOZE | SENTENCE_REORDER
    cognitive_level: str | None = None
    prompt: str
    options: list[QuestionOption] | None = None  # MCQ/CLOZE
    tokens: list[str] | None = None  # SENTENCE_REORDER
    correct_order: list[str] | None = None  # SENTENCE_REORDER (stripped for client)
    correct_answer: str | None = None  # MCQ/CLOZE (stripped for client)
    explanation: str | None = None  # shown after answer


class LessonContent(CamelModel):
    reading: Reading
    questions: list[Question]


class VocabItem(CamelModel):
    id: UUID
    word: str
    reading: str
    meaning_ko: str
    part_of_speech: str


class GrammarItem(CamelModel):
    id: UUID
    pattern: str
    meaning_ko: str
    explanation: str


class LessonDetailResponse(CamelModel):
    activity_content_version: str | None = None
    recognition_feedback_version: str | None = None
    reorder_feedback_version: str | None = None
    id: UUID
    lesson_no: int
    chapter_lesson_no: int
    title: str
    subtitle: str | None = None
    topic: str
    estimated_minutes: int
    content: LessonContent
    vocab_items: list[VocabItem]
    grammar_items: list[GrammarItem]
    progress: LessonProgressResponse | None = None


class LessonRecognitionFeedbackRequest(CamelModel):
    model_config = ConfigDict(extra="forbid")

    expected_user_id: UUID
    feedback_version: Annotated[StrictStr, Field(min_length=1, max_length=64)]
    selected_answer: Annotated[StrictStr, Field(min_length=1, max_length=4096)]


class LessonRecognitionFeedbackResponse(CamelModel):
    feedback_version: str
    question_order: int
    selected_answer: str
    correct_answer: Annotated[str, Field(min_length=1)]
    is_correct: bool
    explanation: str | None


class LessonReorderFeedbackRequest(CamelModel):
    model_config = ConfigDict(extra="forbid")

    expected_user_id: UUID
    feedback_version: Annotated[StrictStr, Field(min_length=1, max_length=64)]
    submitted_order: Annotated[list[Annotated[StrictStr, Field(min_length=1, max_length=4096)]], Field(min_length=1, max_length=256)]


class LessonReorderFeedbackResponse(CamelModel):
    feedback_version: str
    question_order: int
    submitted_order: list[str]
    correct_positions: list[bool]
    is_correct: bool


# ── Response: 레슨 진도 ──


class LessonProgressResponse(CamelModel):
    status: str
    attempts: int
    score_correct: int
    score_total: int
    started_at: datetime | None = None
    completed_at: datetime | None = None
    srs_registered_at: datetime | None = None


# ── Request: 퀴즈 제출 ──


class AnswerSubmission(CamelModel):
    order: int
    selected_answer: str | None = None  # MCQ/CLOZE: option id
    submitted_order: list[str] | None = None  # SENTENCE_REORDER: token order
    response_ms: int = 0


class LessonSubmitRequest(CamelModel):
    answers: list[AnswerSubmission]


class QuestionResult(CamelModel):
    order: int
    is_correct: bool
    correct_answer: str | None = None
    correct_order: list[str] | None = None
    explanation: str | None = None
    # SRS feedback
    state_before: str | None = None
    state_after: str | None = None
    next_review_at: str | None = None
    is_provisional_phase: bool = False


class LessonSubmitResponse(CamelModel):
    score_correct: int
    score_total: int
    results: list[QuestionResult]
    status: str  # IN_PROGRESS | COMPLETED
    srs_items_registered: int = 0
    xp_earned: int = 0
    is_review_reward: bool = False


class LessonSubmissionAnswer(AnswerSubmission):
    """Strict new-protocol input; legacy answer coercion remains unchanged."""

    model_config = ConfigDict(extra="forbid")

    order: StrictInt
    selected_answer: StrictStr | None = None
    submitted_order: list[StrictStr] | None = None
    response_ms: StrictInt = 0


class LessonSubmissionRequest(CamelModel):
    model_config = ConfigDict(extra="forbid")

    submission_id: UUID4
    expected_user_id: UUID
    answers: list[LessonSubmissionAnswer]


class LessonSubmissionResponse(CamelModel):
    model_config = ConfigDict(extra="forbid")

    submission_id: UUID4
    processed_at: datetime
    result: LessonSubmitResponse


class LessonSubmissionError(CamelModel):
    code: str
    message: str
    details: ErrorDetails | None = None


class LessonSubmissionErrorResponse(CamelModel):
    error: LessonSubmissionError


# ── Response: SRS 복습 요약 ──


class ReviewSummaryResponse(CamelModel):
    word_due: int = 0
    grammar_due: int = 0
    total_due: int = 0
    word_new: int = 0
    grammar_new: int = 0
