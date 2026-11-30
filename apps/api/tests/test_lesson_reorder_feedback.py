from copy import deepcopy
from datetime import UTC, datetime, timedelta
from unittest.mock import ANY, AsyncMock, call
from uuid import uuid4

import pytest

from app.db.session import get_db
from app.dependencies import get_current_user
from app.models.lesson import Lesson

UPDATED_AT = datetime(2026, 11, 27, 1, 30, tzinfo=UTC)
VERSION = UPDATED_AT.isoformat()
CANONICAL_ORDER = ["私", "も", "私", "です", "。"]


@pytest.fixture
def reorder_lesson():
    return Lesson(
        id=uuid4(),
        is_published=True,
        updated_at=UPDATED_AT,
        content_jsonb={
            "reading": {"script": []},
            "questions": [
                {
                    "order": 2,
                    "type": "SENTENCE_REORDER",
                    "prompt": "문장을 배열하세요.",
                    "tokens": ["です", "私", "。", "も", "私"],
                    "correct_order": list(CANONICAL_ORDER),
                },
                {"order": 4, "type": "CONTEXT_CLOZE", "prompt": "프롬프트"},
                {"order": 5, "type": "SENTENCE_REORDER", "prompt": "불완전한 문항", "tokens": ["私", "です"], "correct_order": ["です"]},
            ],
        },
    )


@pytest.fixture
def reorder_session(client, reorder_lesson):
    from app.main import app

    db = AsyncMock()
    db.scalar.return_value = reorder_lesson
    db.scalars.return_value = ("駅", "店", "朝", "夜")

    async def override_get_db():
        yield db

    app.dependency_overrides[get_db] = override_get_db
    return db


def _endpoint(lesson: Lesson, question_order: int = 2) -> str:
    return f"/api/v1/lessons/{lesson.id}/questions/{question_order}/reorder-feedback"


@pytest.mark.parametrize(
    ("submitted", "positions", "uses_distractors"),
    [
        (CANONICAL_ORDER, [True, True, True, True, True], False),
        (["も", "私", "私", "です", "。"], [False, False, True, True, True], False),
        (["駅", "店", "私", "朝", "。"], [False, False, True, False, True], True),
    ],
)
async def test_reorder_grades_only_submitted_positions_without_writes(
    client, mock_user, reorder_lesson, reorder_session, submitted, positions, uses_distractors
):
    original = deepcopy(reorder_lesson.content_jsonb)
    response = await client.post(
        _endpoint(reorder_lesson),
        json={"expectedUserId": str(mock_user.id), "feedbackVersion": VERSION, "submittedOrder": submitted},
    )

    assert response.status_code == 200
    assert response.headers["Cache-Control"] == "private, no-store"
    assert response.json() == {
        "feedbackVersion": VERSION,
        "questionOrder": 2,
        "submittedOrder": submitted,
        "correctPositions": positions,
        "isCorrect": all(positions),
    }
    assert "lessons.is_published IS true" in str(reorder_session.scalar.await_args.args[0])
    assert reorder_session.mock_calls == [call.scalar(ANY)] + ([call.scalars(ANY)] if uses_distractors else [])
    if uses_distractors:
        statement = reorder_session.scalars.await_args.args[0]
        assert "JOIN lesson_item_links ON lesson_item_links.vocabulary_id = vocabularies.id" in str(statement)
        assert "lesson_item_links.lesson_id" in str(statement)
        assert reorder_lesson.id in statement.compile().params.values()
        assert "WORD" in statement.compile().params.values()
    assert reorder_lesson.content_jsonb == original


@pytest.mark.parametrize(
    ("submitted", "queries_words"),
    [
        (["私", "も", "私", "です"], False),
        (["私", "私", "私", "です", "。"], False),
        (["私", "駅", "私", "駅", "。"], True),
        (["私", "場外", "私", "です", "。"], True),
        (["駅", "店", "朝", "夜", "。"], False),
    ],
)
async def test_reorder_rejects_invalid_multiplicity_length_or_distractors(
    client, mock_user, reorder_lesson, reorder_session, submitted, queries_words
):
    response = await client.post(
        _endpoint(reorder_lesson), json={"expectedUserId": str(mock_user.id), "feedbackVersion": VERSION, "submittedOrder": submitted}
    )

    assert response.status_code == 400
    assert response.headers["Cache-Control"] == "private, no-store"
    assert not {"correctPositions", "correctOrder"} & response.json().keys()
    assert reorder_session.mock_calls == [call.scalar(ANY)] + ([call.scalars(ANY)] if queries_words else [])


@pytest.mark.parametrize(
    ("order", "change", "status"),
    [
        (2, "unauthenticated", 401),
        (2, "owner", 403),
        (2, "unpublished", 404),
        (3, None, 404),
        (2, "stale", 409),
        (2, "no_timestamp", 409),
        (4, None, 400),
        (5, None, 400),
        (0, None, 422),
        (2, "empty", 422),
        (2, "wrong_type", 422),
        (2, "too_long", 422),
        (2, "extra", 422),
    ],
)
async def test_reorder_rejects_unavailable_or_invalid_requests_without_disclosing_positions(
    client, mock_user, reorder_lesson, reorder_session, order, change, status
):
    from app.main import app

    body = {"expectedUserId": str(mock_user.id), "feedbackVersion": VERSION, "submittedOrder": list(CANONICAL_ORDER)}
    if change == "unauthenticated":
        app.dependency_overrides.pop(get_current_user)
    if change == "owner":
        body["expectedUserId"] = str(uuid4())
    if change == "unpublished":
        reorder_session.scalar.return_value = None
    if change == "stale":
        reorder_lesson.updated_at += timedelta(seconds=1)
    if change == "no_timestamp":
        reorder_lesson.updated_at = None
    if change == "empty":
        body["submittedOrder"] = []
    if change == "wrong_type":
        body["submittedOrder"] = [123]
    if change == "too_long":
        body["submittedOrder"] = ["私"] * 257
    if change == "extra":
        body["correctOrder"] = list(CANONICAL_ORDER)

    response = await client.post(_endpoint(reorder_lesson, order), json=body)

    assert response.status_code == status
    assert response.headers["Cache-Control"] == "private, no-store"
    assert not {"correctPositions", "correctOrder"} & response.json().keys()
    assert reorder_session.mock_calls == ([] if status in {401, 403, 422} else [call.scalar(ANY)])


async def test_new_answer_key_rejects_feedback_from_the_old_revision(client, mock_user, reorder_lesson, reorder_session):
    question = reorder_lesson.content_jsonb["questions"][0]
    question["correct_order"] = ["私", "です", "私", "も", "。"]
    reorder_lesson.updated_at += timedelta(seconds=1)

    body = {"expectedUserId": str(mock_user.id), "feedbackVersion": VERSION, "submittedOrder": CANONICAL_ORDER}
    stale = await client.post(_endpoint(reorder_lesson), json=body)
    assert stale.status_code == 409
    assert "correctPositions" not in stale.json()

    body["feedbackVersion"] = reorder_lesson.updated_at.isoformat()
    current = await client.post(_endpoint(reorder_lesson), json=body)
    assert current.status_code == 200
    assert current.json()["correctPositions"] == [True, False, True, False, True]
    assert reorder_session.mock_calls == [call.scalar(ANY), call.scalar(ANY)]
