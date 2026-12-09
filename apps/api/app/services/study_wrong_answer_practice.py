from __future__ import annotations

import uuid

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models import UserVocabProgress, Vocabulary
from app.schemas.quiz import QuizQuestion
from app.services.distractor import generate_distractors
from app.services.quiz_question_builder import build_options, build_vocab_question
from app.services.quiz_session import build_response_questions
from app.utils.constants import QUIZ_CONFIG


class WrongAnswerPracticeError(Exception):
    def __init__(self, status_code: int, detail: str) -> None:
        self.status_code = status_code
        self.detail = detail
        super().__init__(detail)


async def get_wrong_answer_practice_question(db: AsyncSession, *, user_id: uuid.UUID, vocabulary_id: uuid.UUID) -> QuizQuestion:
    vocabulary = await db.scalar(
        select(Vocabulary)
        .join(UserVocabProgress, UserVocabProgress.vocabulary_id == Vocabulary.id)
        .where(
            Vocabulary.id == vocabulary_id,
            UserVocabProgress.user_id == user_id,
            UserVocabProgress.incorrect_count > 0,
        )
    )
    if vocabulary is None:
        raise WrongAnswerPracticeError(404, "해당 단어의 오답 기록을 찾을 수 없어요")

    if not vocabulary.meaning_ko.strip():
        raise WrongAnswerPracticeError(409, "이 단어를 연습할 보기가 충분하지 않아요")

    distractors = await generate_distractors(
        db,
        correct_item_id=vocabulary.id,
        item_type="WORD",
        jlpt_level=vocabulary.jlpt_level.value,
        count=QUIZ_CONFIG.WRONG_OPTIONS_COUNT,
        user_id=user_id,
        unique_display_text=True,
    )
    if not distractors:
        raise WrongAnswerPracticeError(409, "이 단어를 연습할 보기가 충분하지 않아요")

    options, correct_id = build_options(vocabulary.meaning_ko, [distractor["text"] for distractor in distractors])
    return build_response_questions([build_vocab_question(vocabulary, "VOCABULARY", options, correct_id)])[0]
