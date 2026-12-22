from __future__ import annotations

import uuid
from types import SimpleNamespace
from unittest.mock import AsyncMock, MagicMock

import pytest

from app.services.quiz_alternate_token_orders import resolve_sentence_arrange_review
from app.services.quiz_mode_questions import (
    load_cloze_questions,
    load_normal_questions,
    load_review_questions,
    load_sentence_arrange_questions,
)


def _scalars_result(items: list[object]) -> MagicMock:
    result = MagicMock()
    result.scalars.return_value.all.return_value = items
    return result


@pytest.mark.asyncio
async def test_load_cloze_questions_builds_payloads():
    item = SimpleNamespace(
        id=uuid.uuid4(),
        sentence="これは___です。",
        translation="이것은 책입니다.",
        correct_answer="本",
        options=["本", "水"],
        explanation="명사 보충 문제",
    )
    db = AsyncMock()
    db.execute = AsyncMock(return_value=_scalars_result([item]))

    questions = await load_cloze_questions(db, jlpt_level="N5", count=1, stage_content_ids=[])

    assert db.execute.await_count == 1
    assert questions[0]["type"] == "CLOZE"
    assert questions[0]["question"] == "これは___です。"
    assert questions[0]["translation"] == "이것은 책입니다."
    assert questions[0]["correctOptionId"] == questions[0]["options"][0]["id"]


@pytest.mark.asyncio
async def test_load_sentence_arrange_questions_builds_payloads():
    item = SimpleNamespace(
        id=uuid.uuid4(),
        order=1,
        korean_sentence="저는 학생입니다.",
        japanese_sentence="私は学生です。",
        tokens=[{"text": "私"}, "は", {"text": "学生"}, "です"],
        explanation="기본 문장 배열",
    )
    db = AsyncMock()
    pool = MagicMock()
    pool.all.return_value = [
        ("", ["から"]),
        ("は", ["は"]),
        ("生", ["せい", "なま"]),
        (" 学校 ", ["がっこう"]),
        ("病院", ["びょういん"]),
        ("店", ["みせ"]),
        ("電話", ["でんわ"]),
    ]
    db.execute = AsyncMock(
        side_effect=[
            _scalars_result([item]),
            pool,
        ]
    )

    questions = await load_sentence_arrange_questions(db, jlpt_level="N5", count=1, stage_content_ids=[])

    assert db.execute.await_count == 2
    distractors = questions[0].pop("distractors")
    assert len(set(distractors)) == len(distractors) == 3
    assert set(distractors) <= {"学校", "病院", "店", "電話"}
    assert questions == [
        {
            "id": str(item.id),
            "type": "SENTENCE_ARRANGE",
            "question": "저는 학생입니다.",
            "japaneseSentence": "私は学生です。",
            "tokens": ["私", "は", "学生", "です"],
            "explanation": "기본 문장 배열",
            "correctOptionId": "",
            "options": [],
        }
    ]


@pytest.mark.parametrize(("level", "order"), [("N5", 27), ("N4", 28), ("N3", 28)])
def test_n5_item_28_alternate_does_not_apply_to_another_level_or_order(level, order):
    assert (
        resolve_sentence_arrange_review(
            jlpt_level=level,
            order=order,
            korean_sentence="수영을 하러 바다에 갑니다",
            japanese_sentence="およぎにうみにいきます",
            tokens=["およぎ", "に", "うみ", "に", "いきます"],
        )
        is None
    )


@pytest.mark.asyncio
@pytest.mark.parametrize("supports_alternates", [False, True])
async def test_n5_item_28_explains_the_two_roles_of_ni(supports_alternates):
    tokens = ["およぎ", "に", "うみ", "に", "いきます"]
    item = SimpleNamespace(
        id=uuid.uuid4(),
        order=28,
        korean_sentence="수영을 하러 바다에 갑니다",
        japanese_sentence="およぎにうみにいきます",
        tokens=tokens,
        explanation="카탈로그 해설",
    )
    pool = MagicMock()
    pool.all.return_value = []
    db = AsyncMock()
    db.execute = AsyncMock(side_effect=[_scalars_result([item]), pool])

    [question] = await load_sentence_arrange_questions(
        db, jlpt_level="N5", count=1, stage_content_ids=[], supports_alternate_token_orders=supports_alternates
    )

    assert question["tokens"] == tokens
    assert question["explanation"] == (
        "‘およぎ’는 ‘およぎます’에서 ‘ます’를 뺀 형태예요. ‘およぎに’는 ‘수영하러’라는 목적을, "
        "‘うみに’는 ‘바다에’라는 목적지를 나타내요. 두 표현은 순서를 바꿔도 뜻이 같아요."
    )
    if supports_alternates:
        assert question["alternateTokenOrders"] == [["うみ", "に", "およぎ", "に", "いきます"]]
        assert question["wordOrderNote"] == "‘うみに’를 앞에 두면 목적지를, ‘およぎに’를 앞에 두면 이동 목적을 먼저 말해요."
    else:
        assert "alternateTokenOrders" not in question
        assert "wordOrderNote" not in question


@pytest.mark.asyncio
@pytest.mark.parametrize("supports_alternates", [False, True])
@pytest.mark.parametrize("split_tiles", [False, True])
async def test_n5_item_3_reviewed_explanation_matches_production_tiles(supports_alternates, split_tiles):
    tokens = ["まいにち", "にほんご", "を"] + (["べんきょう", "します"] if split_tiles else ["べんきょうします"])
    item = SimpleNamespace(
        id=uuid.uuid4(),
        order=3,
        korean_sentence="매일 일본어를 공부합니다",
        japanese_sentence="まいにちにほんごをべんきょうします",
        tokens=tokens,
        explanation="카탈로그 해설",
    )
    pool = MagicMock()
    pool.all.return_value = []
    db = AsyncMock()
    db.execute = AsyncMock(side_effect=[_scalars_result([item]), pool])

    [question] = await load_sentence_arrange_questions(
        db, jlpt_level="N5", count=1, stage_content_ids=[], supports_alternate_token_orders=supports_alternates
    )

    reviewed_explanation = (
        "‘まいにち(매일)’는 빈도를 나타내며 문장 앞이나 목적어 ‘にほんごを(일본어를)’ 뒤에 둘 수 있어요. "
        "‘べんきょう’와 ‘します’를 이어 쓰면 ‘べんきょうします(공부합니다)’가 됩니다."
    )
    assert question["tokens"] == tokens
    assert question["explanation"] == (reviewed_explanation if split_tiles else item.explanation)
    if supports_alternates and split_tiles:
        assert question["alternateTokenOrders"] == [["にほんご", "を", "まいにち", "べんきょう", "します"]]
    else:
        assert "alternateTokenOrders" not in question


@pytest.mark.asyncio
@pytest.mark.parametrize("supports_alternates", [False, True])
@pytest.mark.parametrize("catalog_prompt", ["과일 중에서 사과가 가장 좋아합니다", "과일 중에서 사과를 가장 좋아합니다"])
async def test_n5_item_52_corrects_either_catalog_prompt(supports_alternates, catalog_prompt):
    tokens = ["くだもの", "の", "なか", "で", "りんご", "が", "いちばん", "すきです"]
    item = SimpleNamespace(
        id=uuid.uuid4(),
        order=52,
        korean_sentence=catalog_prompt,
        japanese_sentence="".join(tokens),
        tokens=tokens,
        explanation="카탈로그 해설",
    )
    pool = MagicMock()
    pool.all.return_value = []
    db = AsyncMock()
    db.execute = AsyncMock(side_effect=[_scalars_result([item]), pool])

    [question] = await load_sentence_arrange_questions(
        db, jlpt_level="N5", count=1, stage_content_ids=[], supports_alternate_token_orders=supports_alternates
    )

    assert question["question"] == "과일 중에서 사과를 가장 좋아합니다"
    assert question["tokens"] == tokens
    assert question["explanation"] == item.explanation
    if supports_alternates:
        assert question["alternateTokenOrders"] == [
            ["りんご", "が", "くだもの", "の", "なか", "で", "いちばん", "すきです"],
            ["くだもの", "の", "なか", "で", "いちばん", "りんご", "が", "すきです"],
        ]
    else:
        assert "alternateTokenOrders" not in question


@pytest.mark.parametrize(
    ("field", "value"),
    [
        ("korean_sentence", "과일 중에서 사과를 가장 좋아합니다."),
        ("japanese_sentence", "くだもののなかでりんごがいちばんすきです。"),
        ("tokens", ["くだもの", "の", "なかで", "りんご", "が", "いちばん", "すきです"]),
    ],
)
def test_n5_item_52_previous_prompt_still_requires_the_reviewed_content(field, value):
    catalog_row = {
        "jlpt_level": "N5",
        "order": 52,
        "korean_sentence": "과일 중에서 사과가 가장 좋아합니다",
        "japanese_sentence": "くだもののなかでりんごがいちばんすきです",
        "tokens": ["くだもの", "の", "なか", "で", "りんご", "が", "いちばん", "すきです"],
    }
    catalog_row[field] = value

    assert resolve_sentence_arrange_review(**catalog_row) is None


@pytest.mark.asyncio
async def test_load_normal_questions_builds_vocab_payloads():
    item = SimpleNamespace(
        id=uuid.uuid4(),
        word="食べる",
        reading="たべる",
        meaning_ko="먹다",
    )
    db = AsyncMock()
    db.execute = AsyncMock(side_effect=[_scalars_result([item]), _scalars_result(["먹다", "마시다", "자다", "가다"])])

    questions = await load_normal_questions(db, quiz_type="VOCABULARY", jlpt_level="N5", count=1, stage_content_ids=[])

    assert db.execute.await_count == 2
    assert questions[0]["type"] == "VOCABULARY"
    assert questions[0]["question"] == "食べる"
    assert questions[0]["reading"] == "たべる"
    assert questions[0]["meaningKo"] == "먹다"


@pytest.mark.asyncio
async def test_load_review_questions_builds_grammar_payloads():
    item = SimpleNamespace(
        id=uuid.uuid4(),
        pattern="〜てもいい",
        meaning_ko="~해도 된다",
    )
    db = AsyncMock()
    db.execute = AsyncMock(side_effect=[_scalars_result([item]), _scalars_result(["~해도 된다", "~하면 안 된다", "~해야 한다"])])

    questions = await load_review_questions(
        db,
        user_id=uuid.uuid4(),
        quiz_type="GRAMMAR",
        jlpt_level="N5",
        count=1,
        stage_content_ids=[],
    )

    assert db.execute.await_count == 2
    assert questions[0]["type"] == "GRAMMAR"
    assert questions[0]["question"] == "〜てもいい"
    assert questions[0]["pattern"] == "〜てもいい"
    assert questions[0]["meaningKo"] == "~해도 된다"
