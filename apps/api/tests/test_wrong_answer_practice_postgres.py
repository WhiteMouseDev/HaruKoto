"""Exercise stateless wrong-answer practice through the real HTTP route and catalog."""

from __future__ import annotations

import uuid
from collections.abc import AsyncIterator
from unicodedata import normalize

import pytest
from fastapi import FastAPI
from httpx import ASGITransport, AsyncClient
from sqlalchemy import func, select, text
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from app.db.base import Base
from app.db.session import get_db
from app.dependencies import get_current_user
from app.models import QuizAnswer, QuizSession, UserVocabProgress, Vocabulary
from app.models.enums import JlptLevel, PartOfSpeech
from app.models.user import User
from app.routers.study import router
from tests.test_quiz_answer_persistence_postgres import isolated_postgres_url as isolated_postgres_url


@pytest.mark.asyncio
async def test_wrong_answer_practice_is_owned_and_read_only_with_safe_distinct_options(isolated_postgres_url: str) -> None:
    engine = create_async_engine(isolated_postgres_url)
    sessions = async_sessionmaker(engine, expire_on_commit=False)
    owner_id, other_id = uuid.uuid4(), uuid.uuid4()
    owner = User(id=owner_id, email=f"{owner_id}@example.test", jlpt_level=JlptLevel.N5, experience_points=34, daily_goal=15)
    other = User(id=other_id, email=f"{other_id}@example.test")
    path = "/api/v1/study/wrong-answers"

    async def test_db() -> AsyncIterator[AsyncSession]:
        async with sessions() as db:
            await db.execute(text("SET TRANSACTION READ ONLY"))
            yield db

    async def test_user() -> User:
        return owner

    app = FastAPI()
    app.include_router(router)
    app.dependency_overrides[get_db] = test_db

    try:
        async with engine.begin() as connection:
            await connection.run_sync(Base.metadata.create_all)
        async with sessions() as db:
            db.add_all([owner, other])

            def add_word(word: str, reading: str, meaning: str, level: JlptLevel, *, glosses: list[str] | None = None) -> uuid.UUID:
                item_id = uuid.uuid4()
                db.add(
                    Vocabulary(
                        id=item_id,
                        word=word,
                        reading=reading,
                        meaning_ko=meaning,
                        meaning_glosses_ko=glosses,
                        jlpt_level=level,
                        part_of_speech=PartOfSpeech.NOUN,
                    )
                )
                return item_id

            target = add_word("学校", "がっこう", "학교", JlptLevel.N4)
            add_word("山", "やま", "산", JlptLevel.N4)
            add_word("駅", "えき", "역", JlptLevel.N4)
            add_word("水", "みず", "물", JlptLevel.N4)
            # These glosses differ even though their visible options are duplicates.
            add_word("校舎", "こうしゃ", "　학교 ", JlptLevel.N4, glosses=["교사"])
            add_word("山道", "やまみち", " 산 ", JlptLevel.N4, glosses=["등산로"])
            short = add_word("春", "はる", "봄", JlptLevel.N3)
            add_word("冬", "ふゆ", "겨울", JlptLevel.N3)
            add_word("春日", "しゅんじつ", "　봄", JlptLevel.N3, glosses=["봄날"])
            unavailable = add_word("駅舎", "えきしゃ", "역사", JlptLevel.N2)
            other_only = add_word("鳥", "とり", "새", JlptLevel.N5)
            never_wrong = add_word("本", "ほん", "책", JlptLevel.N5)
            no_progress = add_word("花", "はな", "꽃", JlptLevel.N5)
            db.add_all(
                [
                    UserVocabProgress(user_id=owner_id, vocabulary_id=target, incorrect_count=3, correct_count=2, mastered=True),
                    UserVocabProgress(user_id=owner_id, vocabulary_id=short, incorrect_count=1),
                    UserVocabProgress(user_id=owner_id, vocabulary_id=unavailable, incorrect_count=1),
                    UserVocabProgress(user_id=owner_id, vocabulary_id=never_wrong, incorrect_count=0),
                    UserVocabProgress(user_id=other_id, vocabulary_id=other_only, incorrect_count=4),
                ]
            )
            await db.commit()

        async with AsyncClient(transport=ASGITransport(app=app), base_url="http://test") as client:
            assert (await client.get(f"{path}/{target}/practice")).status_code == 401
            app.dependency_overrides[get_current_user] = test_user

            for _ in range(2):
                response = await client.get(f"{path}/{target}/practice")
                assert response.status_code == 200
                assert response.headers["cache-control"] == "private, no-store"
                data = response.json()
                assert (data["questionId"], data["questionText"], data["questionSubText"]) == (str(target), "学校", "がっこう")
                options = data["options"]
                assert len(options) == len({option["id"] for option in options}) == 4
                assert {" ".join(normalize("NFKC", option["text"]).split()) for option in options} == {"학교", "산", "역", "물"}
                assert [option["text"] for option in options if option["id"] == data["correctOptionId"]] == ["학교"]

            short_response = await client.get(f"{path}/{short}/practice")
            assert short_response.status_code == 200
            short_data = short_response.json()
            assert {option["text"] for option in short_data["options"]} == {"봄", "겨울"}
            assert [option["text"] for option in short_data["options"] if option["id"] == short_data["correctOptionId"]] == ["봄"]

            for denied in (other_only, never_wrong, no_progress, uuid.uuid4()):
                missing = await client.get(f"{path}/{denied}/practice")
                assert missing.status_code == 404
                assert missing.json() == {"detail": "해당 단어의 오답 기록을 찾을 수 없어요"}

            empty = await client.get(f"{path}/{unavailable}/practice")
            assert empty.status_code == 409
            assert empty.json() == {"detail": "이 단어를 연습할 보기가 충분하지 않아요"}

        async with sessions() as db:
            assert (await db.execute(select(User.experience_points, User.daily_goal).where(User.id == owner_id))).one() == (34, 15)
            progress = (
                await db.execute(
                    select(UserVocabProgress.incorrect_count, UserVocabProgress.correct_count, UserVocabProgress.mastered).where(
                        UserVocabProgress.user_id == owner_id,
                        UserVocabProgress.vocabulary_id == target,
                    )
                )
            ).one()
            assert progress == (3, 2, True)
            assert await db.scalar(select(func.count()).select_from(QuizSession)) == 0
            assert await db.scalar(select(func.count()).select_from(QuizAnswer)) == 0
    finally:
        await engine.dispose()
