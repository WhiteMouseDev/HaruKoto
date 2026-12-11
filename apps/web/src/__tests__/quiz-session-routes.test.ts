import { beforeEach, describe, expect, it, vi } from 'vitest';
import { POST as resume } from '@/app/api/v1/quiz/resume/route';
import { POST as start } from '@/app/api/v1/quiz/start/route';
import { POST as answer } from '@/app/api/v1/quiz/answer/route';
import { POST as complete } from '@/app/api/v1/quiz/complete/route';
import {
  QUIZ_ALTERNATE_ORDERS_REFRESH_MESSAGE,
  QUIZ_SNAPSHOT_INVALID_MESSAGE,
  QUIZ_WEB_UNSUPPORTED_MESSAGE,
} from '@/lib/quiz-session-snapshot';

const mocks = vi.hoisted(() => {
  const tx = {
    $queryRaw: vi.fn(),
    user: { findUniqueOrThrow: vi.fn(), update: vi.fn() },
    dailyProgress: { upsert: vi.fn(), findUnique: vi.fn() },
  };
  return {
    getUser: vi.fn(),
    tx,
    prisma: {
      quizSession: { create: vi.fn(), findUnique: vi.fn(), update: vi.fn(), count: vi.fn() },
      sentenceArrangeQuestion: { findMany: vi.fn() },
      quizAnswer: { create: vi.fn(), findFirst: vi.fn(), findMany: vi.fn(), findUnique: vi.fn() },
      vocabulary: { findMany: vi.fn() },
      grammar: { findMany: vi.fn() },
      userVocabProgress: { findUnique: vi.fn(), upsert: vi.fn() },
      userGrammarProgress: { findUnique: vi.fn(), upsert: vi.fn() },
      user: { findUnique: vi.fn(), update: vi.fn() },
      dailyProgress: { aggregate: vi.fn(), upsert: vi.fn() },
      notification: { createMany: vi.fn() },
      $transaction: vi.fn(),
    },
    achievements: vi.fn(),
  };
});
vi.mock('@/lib/supabase/server', () => ({
  createClient: async () => ({ auth: { getUser: mocks.getUser } }),
}));
vi.mock('@harukoto/database', () => ({
  prisma: mocks.prisma,
  n4AlternateTokenOrders: [reviewedOrder],
  n5AlternateTokenOrders: [n5FrequencyOrder, n5ReviewedOrder, n5FruitOrder],
}));
vi.mock('@/lib/gamification', () => ({
  calculateLevel: () => ({ level: 1, currentXp: 10, xpForNext: 100 }),
  updateStreak: () => ({ streakCount: 1, longestStreak: 1 }),
  checkAndGrantAchievements: mocks.achievements,
}));

const userId = '10000000-0000-4000-8000-000000000001';
const sessionId = '10000000-0000-4000-8000-000000000002';
const questionId = '10000000-0000-4000-8000-000000000003';
const otherId = '10000000-0000-4000-8000-000000000004';
const thirdId = '10000000-0000-4000-8000-000000000005';
const pairId = '10000000-0000-4000-8000-000000000006';
const reviewedOrder = vi.hoisted(() => ({
  order: 21,
  koreanSentence: '친구에게 길을 가르쳐 주었습니다',
  japaneseSentence: 'ともだちにみちをおしえてあげました',
  tokens: ['ともだち', 'に', 'みち', 'を', 'おしえて', 'あげました'],
  alternateTokenOrders: [
    ['みち', 'を', 'ともだち', 'に', 'おしえて', 'あげました'],
  ],
}));
const n5ReviewedOrder = vi.hoisted(() => ({
  order: 28,
  koreanSentence: '수영을 하러 바다에 갑니다',
  japaneseSentence: 'およぎにうみにいきます',
  tokens: ['およぎ', 'に', 'うみ', 'に', 'いきます'],
  alternateTokenOrders: [['うみ', 'に', 'およぎ', 'に', 'いきます']],
}));
const n5FrequencyOrder = vi.hoisted(() => ({
  order: 3,
  koreanSentence: '매일 일본어를 공부합니다',
  japaneseSentence: 'まいにちにほんごをべんきょうします',
  tokens: ['まいにち', 'にほんご', 'を', 'べんきょう', 'します'],
  alternateTokenOrders: [['にほんご', 'を', 'まいにち', 'べんきょう', 'します']],
  explanation: '빈도 표현을 문장 앞이나 목적어 뒤에 둘 수 있어요.',
}));
const n5FruitOrder = vi.hoisted(() => ({
  order: 52,
  koreanSentence: '과일 중에서 사과를 가장 좋아합니다',
  previousKoreanSentence: '과일 중에서 사과가 가장 좋아합니다',
  japaneseSentence: 'くだもののなかでりんごがいちばんすきです',
  tokens: [
    'くだもの',
    'の',
    'なか',
    'で',
    'りんご',
    'が',
    'いちばん',
    'すきです',
  ],
  alternateTokenOrders: [
    ['りんご', 'が', 'くだもの', 'の', 'なか', 'で', 'いちばん', 'すきです'],
    ['くだもの', 'の', 'なか', 'で', 'いちばん', 'りんご', 'が', 'すきです'],
  ],
}));
const arrangeRecord = (jlptLevel = 'N4', reviewed = reviewedOrder) => ({
  id: questionId,
  jlptLevel,
  order: reviewed.order,
  koreanSentence: reviewed.koreanSentence,
  japaneseSentence: reviewed.japaneseSentence,
  explanation: '설명',
  tokens: reviewed.tokens.map((text, order) => ({
    text,
    order,
    type: 'noun',
    meaning: '',
  })),
});
const nativeQuestion = (id = questionId) => ({
  questionId: id,
  questionText: '映画',
  questionSubText: 'えいが',
  hint: null,
  options: [
    { id: 'right', text: '영화' },
    { id: 'wrong', text: '음악' },
  ],
  correctOptionId: 'right',
});
const apiQuestion = () => ({
  id: questionId,
  type: 'VOCABULARY',
  question: '映画',
  options: [
    { id: pairId, text: '영화' },
    { id: otherId, text: '음악' },
  ],
  correctOptionId: pairId,
});
const nativeSession = () => ({
  id: sessionId,
  userId,
  quizType: 'VOCABULARY',
  totalQuestions: 1,
  correctCount: 0,
  completedAt: null,
  questionsData: [nativeQuestion()],
  answers: [],
});
const request = (body: Record<string, unknown>) =>
  new Request('http://localhost/api/v1/quiz', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(body),
  });
const answerBody = (
  questionType = 'VOCABULARY',
  selectedOptionId = 'right'
) => ({
  sessionId,
  attemptId: '10000000-0000-4000-8000-000000000090',
  previousAttemptId: null,
  questionId,
  selectedOptionId,
  questionType,
  timeSpentSeconds: 2,
});
const writes = () => [
  mocks.prisma.quizSession.create,
  mocks.prisma.quizSession.update,
  mocks.prisma.quizAnswer.create,
  mocks.prisma.userVocabProgress.upsert,
  mocks.prisma.userGrammarProgress.upsert,
  mocks.prisma.user.update,
  mocks.prisma.dailyProgress.upsert,
  mocks.prisma.notification.createMany,
  mocks.prisma.$transaction,
  mocks.tx.user.update,
  mocks.tx.dailyProgress.upsert,
];
const noWrites = () =>
  writes().forEach((write) => expect(write).not.toHaveBeenCalled());

beforeEach(() => {
  vi.resetAllMocks();
  mocks.getUser.mockResolvedValue({ data: { user: { id: userId } } });
  Object.assign(mocks.tx, {
    quizSession: mocks.prisma.quizSession,
    quizAnswer: mocks.prisma.quizAnswer,
    userVocabProgress: mocks.prisma.userVocabProgress,
    vocabulary: mocks.prisma.vocabulary,
    grammar: mocks.prisma.grammar,
    userGrammarProgress: mocks.prisma.userGrammarProgress,
    notification: mocks.prisma.notification,
  });
  Object.assign(mocks.tx.dailyProgress, { aggregate: mocks.prisma.dailyProgress.aggregate });
  mocks.prisma.quizAnswer.findFirst.mockResolvedValue(null);
  mocks.prisma.quizAnswer.findUnique.mockResolvedValue(null);
  for (const reader of [mocks.prisma.vocabulary, mocks.prisma.grammar]) reader.findMany.mockImplementation(async ({ where }) => where.id.in.map((id: string) => ({ id })));
  mocks.prisma.quizAnswer.findMany.mockResolvedValue([{ questionId, timeSpentSeconds: 2, answeredAt: new Date() }]);
  mocks.tx.dailyProgress.findUnique.mockResolvedValue(null);
  mocks.prisma.quizSession.findUnique.mockResolvedValue(nativeSession());
  mocks.prisma.userVocabProgress.findUnique.mockResolvedValue(null);
  mocks.prisma.userGrammarProgress.findUnique.mockResolvedValue(null);
  mocks.prisma.quizSession.count.mockResolvedValue(1);
  mocks.prisma.dailyProgress.aggregate.mockResolvedValue({
    _sum: { wordsStudied: 1 },
  });
  mocks.tx.user.findUniqueOrThrow.mockResolvedValue({
    experiencePoints: 0,
    level: 1,
    lastStudyDate: null,
    streakCount: 0,
    longestStreak: 0,
  });
  mocks.tx.$queryRaw.mockResolvedValue([
    {
      id: userId,
      experiencePoints: 0,
      level: 1,
      lastStudyDate: null,
      streakCount: 0,
      longestStreak: 0,
    },
  ]);
  mocks.prisma.$transaction.mockImplementation(
    async (execute: (tx: typeof mocks.tx) => Promise<unknown>) =>
      execute(mocks.tx)
  );
  mocks.achievements.mockResolvedValue([]);
});

const apiCases = [
  ['API multiple choice array', [apiQuestion()]],
  ['API normal envelope', { mode: 'normal', questions: [apiQuestion()] }],
  ['API smart envelope', { mode: 'smart', questions: [apiQuestion()] }],
  [
    'API wrong-review envelope',
    {
      mode: 'wrong_answer_review',
      source_session_id: thirdId,
      questions: [apiQuestion()],
    },
  ],
  [
    'API legacy matching',
    [{ ...apiQuestion(), options: [], word: '映画', meaningKo: '영화' }],
  ],
  [
    'API new matching',
    {
      mode: 'matching',
      questions: [{ ...apiQuestion(), options: [] }],
      matchingPairs: [{ id: pairId, word: '映画', meaning: '영화' }],
    },
  ],
  [
    'API legacy arrange',
    [
      {
        ...apiQuestion(),
        type: 'SENTENCE_ARRANGE',
        options: [],
        correctOptionId: '',
        japaneseSentence: '映画を見ます',
        tokens: ['映画', 'を', '見ます'],
      },
    ],
  ],
  [
    'API new arrange',
    {
      mode: 'arrange',
      questions: [
        {
          ...apiQuestion(),
          type: 'SENTENCE_ARRANGE',
          options: [],
          correctOptionId: '',
          japaneseSentence: '映画を見ます',
          tokens: ['映画', 'を', '見ます'],
        },
      ],
    },
  ],
] as const;

describe.each([
  ['resume', resume],
  ['answer', answer],
  ['complete', complete],
] as const)('%s BFF preservation guard', (name, handler) => {
  it.each(apiCases)(
    'refuses %s before any session, answer, SRS or XP write',
    async (_, questionsData) => {
      const session = { ...nativeSession(), questionsData };
      const before = JSON.stringify(session);
      mocks.prisma.quizSession.findUnique.mockResolvedValue(session);
      const response = await handler(
        request(name === 'answer' ? answerBody() : { sessionId })
      );
      expect(response.status).toBe(409);
      expect(await response.json()).toEqual({
        error: QUIZ_WEB_UNSUPPORTED_MESSAGE,
      });
      noWrites();
      expect(JSON.stringify(session)).toBe(before);
    }
  );

  it('refuses a full-length mixed serializer without changing the stored rows', async () => {
    mocks.prisma.quizSession.findUnique.mockResolvedValue({
      ...nativeSession(),
      totalQuestions: 2,
      questionsData: [nativeQuestion(), { ...apiQuestion(), id: otherId }],
    });
    const response = await handler(
      request(name === 'answer' ? answerBody() : { sessionId })
    );
    expect(response.status).toBe(409);
    expect(await response.json()).toEqual({
      error: QUIZ_SNAPSHOT_INVALID_MESSAGE,
    });
    noWrites();
  });

  it('keeps authentication before the snapshot/record lookup', async () => {
    mocks.getUser.mockResolvedValue({ data: { user: null } });
    expect(
      (await handler(request(name === 'answer' ? answerBody() : { sessionId })))
        .status
    ).toBe(401);
    expect(mocks.prisma.quizSession.findUnique).not.toHaveBeenCalled();
    noWrites();
  });
});

describe('native web resume', () => {
  it('returns the native envelope as an array with original IDs and canonical first saved answers', async () => {
    const session = {
      ...nativeSession(),
      totalQuestions: 3,
      questionsData: {
        mode: 'review',
        questions: [
          nativeQuestion(),
          nativeQuestion(otherId),
          nativeQuestion(thirdId),
        ],
      },
      answers: [
        { questionId: thirdId, isCorrect: true },
        { questionId: thirdId, isCorrect: false },
        { questionId, isCorrect: false },
      ],
    };
    const before = JSON.stringify(session);
    mocks.prisma.quizSession.findUnique.mockResolvedValue(session);
    const response = await resume(request({ sessionId }));
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({
      questions: session.questionsData.questions,
      mode: 'review',
      answeredQuestionIds: [thirdId, questionId],
      correctCount: 1,
      totalQuestions: 3,
    });
    expect(JSON.stringify(session)).toBe(before);
    noWrites();
  });

  it('rejects a saved answer for a different snapshot', async () => {
    mocks.prisma.quizSession.findUnique.mockResolvedValue({
      ...nativeSession(),
      answers: [{ questionId: otherId, isCorrect: true }],
    });
    expect((await resume(request({ sessionId }))).status).toBe(409);
    noWrites();
  });

  it('keeps missing/completed session statuses without a write', async () => {
    mocks.prisma.quizSession.findUnique.mockResolvedValueOnce(null);
    expect((await resume(request({ sessionId }))).status).toBe(404);
    mocks.prisma.quizSession.findUnique.mockResolvedValueOnce({
      ...nativeSession(),
      completedAt: new Date(),
    });
    expect((await resume(request({ sessionId }))).status).toBe(400);
    noWrites();
  });
});

describe('reviewed sentence order snapshot', () => {
  const startRequest = (params: Record<string, unknown> = {}) =>
    request({
      quizType: 'SENTENCE_ARRANGE',
      jlptLevel: 'N4',
      mode: 'arrange',
      ...params,
    });

  it.each([
    ['N4', reviewedOrder],
    ['N5', n5ReviewedOrder],
    ['N5', n5FrequencyOrder],
    ['N5', n5FruitOrder],
  ])(
    'stores %s reviewed orders and the token bank, and requires capability to resume without changing saved answers',
    async (jlptLevel, reviewed) => {
      mocks.prisma.sentenceArrangeQuestion.findMany.mockResolvedValue([
        arrangeRecord(jlptLevel, reviewed),
      ]);
      mocks.prisma.quizSession.create.mockResolvedValue({ id: sessionId });
      const started = await start(
        startRequest({ jlptLevel, supportsAlternateTokenOrders: true })
      );
      expect(started.status).toBe(200);
      const { questions } = await started.json();
      expect(questions[0]).toMatchObject({
        questionText: reviewed.koreanSentence,
        koreanSentence: reviewed.koreanSentence,
        alternateTokenOrders: reviewed.alternateTokenOrders,
      });
      expect(questions[0].explanation).toBe(
        'explanation' in reviewed ? reviewed.explanation : '설명'
      );
      expect(mocks.prisma.quizSession.create).toHaveBeenCalledWith({
        data: expect.objectContaining({ questionsData: questions }),
      });

      const stored = {
        ...nativeSession(),
        quizType: 'SENTENCE_ARRANGE',
        totalQuestions: 2,
        questionsData: [
          questions[0],
          { ...questions[0], questionId: otherId, correctOptionId: otherId },
        ],
        answers: [{ questionId: otherId, isCorrect: true }],
      };
      const before = JSON.stringify(stored);
      mocks.prisma.quizSession.findUnique.mockResolvedValue(stored);
      writes().forEach((write) => write.mockClear());
      const incompatible = await resume(
        request({ sessionId, supportsAlternateTokenOrders: 'true' })
      );
      expect(incompatible.status).toBe(409);
      expect(await incompatible.json()).toEqual({
        error: QUIZ_ALTERNATE_ORDERS_REFRESH_MESSAGE,
      });
      const resumed = await resume(
        request({ sessionId, supportsAlternateTokenOrders: true })
      );
      expect(resumed.status).toBe(200);
      expect(await resumed.json()).toMatchObject({
        questions: stored.questionsData,
        answeredQuestionIds: [otherId],
        correctCount: 1,
      });
      expect(JSON.stringify(stored)).toBe(before);
      noWrites();
    }
  );

  it.each([
    {
      name: 'without alternate-order capability',
      supportsAlternateTokenOrders: false,
      tokens: n5FrequencyOrder.tokens,
      explanation: n5FrequencyOrder.explanation,
    },
    {
      name: 'with a different token split',
      supportsAlternateTokenOrders: true,
      tokens: ['まいにち', 'にほんご', 'を', 'べんきょうします'],
      explanation: '설명',
    },
  ])(
    'returns the appropriate N5 explanation $name',
    async ({ supportsAlternateTokenOrders, tokens, explanation }) => {
      const record = arrangeRecord('N5', { ...n5FrequencyOrder, tokens });
      mocks.prisma.sentenceArrangeQuestion.findMany.mockResolvedValue([record]);
      mocks.prisma.quizSession.create.mockResolvedValue({ id: sessionId });

      const response = await start(
        startRequest({ jlptLevel: 'N5', supportsAlternateTokenOrders })
      );

      expect(response.status).toBe(200);
      const { questions } = await response.json();
      expect(questions[0].explanation).toBe(explanation);
      expect(questions[0].tokens).toEqual(record.tokens);
      expect(questions[0]).not.toHaveProperty('alternateTokenOrders');
      expect(mocks.prisma.quizSession.create).toHaveBeenCalledWith({
        data: expect.objectContaining({ questionsData: questions }),
      });
    }
  );

  const previousFruitRecord = {
    ...arrangeRecord('N5', n5FruitOrder),
    koreanSentence: n5FruitOrder.previousKoreanSentence,
  };

  it.each([false, true])(
    'corrects the former N5 #52 Korean prompt with alternate capability %s',
    async (supportsAlternateTokenOrders) => {
      mocks.prisma.sentenceArrangeQuestion.findMany.mockResolvedValue([
        previousFruitRecord,
      ]);
      mocks.prisma.quizSession.create.mockResolvedValue({ id: sessionId });
      const response = await start(
        startRequest({ jlptLevel: 'N5', supportsAlternateTokenOrders })
      );

      expect(response.status).toBe(200);
      const { questions } = await response.json();
      expect(questions[0]).toMatchObject({
        questionText: n5FruitOrder.koreanSentence,
        koreanSentence: n5FruitOrder.koreanSentence,
      });
      if (supportsAlternateTokenOrders) {
        expect(questions[0].alternateTokenOrders).toEqual(
          n5FruitOrder.alternateTokenOrders
        );
      } else {
        expect(questions[0]).not.toHaveProperty('alternateTokenOrders');
      }
      expect(mocks.prisma.quizSession.create).toHaveBeenCalledWith({
        data: expect.objectContaining({ questionsData: questions }),
      });
    }
  );

  it.each([
    ['old client', { quizType: 'VOCABULARY' }, arrangeRecord()],
    ['N5 old client', { jlptLevel: 'N5' }, arrangeRecord('N5', n5ReviewedOrder)],
    [
      'inconsistent quiz type',
      { supportsAlternateTokenOrders: true, quizType: 'GRAMMAR' },
      arrangeRecord(),
    ],
    [
      'different level',
      { supportsAlternateTokenOrders: true, jlptLevel: 'N5' },
      { ...arrangeRecord(), jlptLevel: 'N5' },
    ],
    [
      'changed sentence',
      { supportsAlternateTokenOrders: true },
      { ...arrangeRecord(), japaneseSentence: '別の文。' },
    ],
    [
      'changed canonical order',
      { supportsAlternateTokenOrders: true },
      { ...arrangeRecord(), tokens: [...arrangeRecord().tokens].reverse() },
    ],
    [
      'former fruit prompt with a different Japanese sentence',
      { supportsAlternateTokenOrders: true, jlptLevel: 'N5' },
      { ...previousFruitRecord, japaneseSentence: 'くだものがすきです' },
    ],
    [
      'former fruit prompt with a different tile order',
      { supportsAlternateTokenOrders: true, jlptLevel: 'N5' },
      {
        ...previousFruitRecord,
        tokens: [...previousFruitRecord.tokens].reverse(),
      },
    ],
    [
      'a different Korean fruit prompt',
      { supportsAlternateTokenOrders: true, jlptLevel: 'N5' },
      {
        ...previousFruitRecord,
        koreanSentence: '과일 중에서 사과가 가장 좋습니다',
      },
    ],
  ])(
    'keeps the legacy question representation for %s',
    async (_, params, record) => {
      mocks.prisma.sentenceArrangeQuestion.findMany.mockResolvedValue([record]);
      mocks.prisma.quizSession.create.mockResolvedValue({ id: sessionId });
      const response = await start(startRequest(params));
      expect(response.status).toBe(200);
      const { questions } = await response.json();
      expect(questions[0]).toMatchObject({
        questionText: record.koreanSentence,
        koreanSentence: record.koreanSentence,
      });
      expect(questions[0]).not.toHaveProperty('alternateTokenOrders');
      expect(questions[0].tokens).toEqual(record.tokens);
    }
  );
});

describe('native web answers', () => {
  it.each(['VOCABULARY', 'GRAMMAR', 'CLOZE'])(
    'keeps the existing %s grading and SRS branch',
    async (questionType) => {
      mocks.prisma.quizSession.findUnique.mockResolvedValue({
        ...nativeSession(),
        quizType: questionType,
      });
      const response = await answer(request(answerBody(questionType)));
      expect(response.status).toBe(200);
      expect(mocks.prisma.quizAnswer.create).toHaveBeenCalledWith({
        data: expect.objectContaining({
          questionId,
          selectedOptionId: 'right',
          isCorrect: true,
          questionType,
        }),
      });
      expect(mocks.prisma.quizSession.update).toHaveBeenCalledWith({
        where: { id: sessionId },
        data: { correctCount: { increment: 1 } },
      });
      expect(mocks.prisma.userVocabProgress.upsert).toHaveBeenCalledTimes(
        questionType === 'VOCABULARY' ? 1 : 0
      );
      expect(mocks.prisma.userGrammarProgress.upsert).toHaveBeenCalledTimes(
        questionType === 'GRAMMAR' ? 1 : 0
      );
    }
  );

  it('keeps native typing answers', async () => {
    const question = {
      ...nativeQuestion(),
      options: [],
      correctOptionId: questionId,
      prompt: '영화',
      answer: 'えいが',
      distractors: ['か'],
    };
    mocks.prisma.quizSession.findUnique.mockResolvedValue({
      ...nativeSession(),
      questionsData: [question],
    });
    expect(
      (await answer(request(answerBody('VOCABULARY', questionId)))).status
    ).toBe(200);
    expect(mocks.prisma.quizAnswer.create).toHaveBeenCalledWith({
      data: expect.objectContaining({ isCorrect: true }),
    });
    expect(mocks.prisma.userVocabProgress.upsert).toHaveBeenCalledTimes(1);
  });

  it('keeps native arrange answers and does not create a vocabulary SRS row', async () => {
    const question = {
      ...nativeQuestion(),
      options: [],
      correctOptionId: questionId,
      koreanSentence: '영화를 봅니다',
      japaneseSentence: '映画を見ます',
      tokens: [{ text: '映画', type: 'noun', meaning: '영화', order: 0 }],
    };
    mocks.prisma.quizSession.findUnique.mockResolvedValue({
      ...nativeSession(),
      quizType: 'SENTENCE_ARRANGE',
      questionsData: [question],
    });
    expect(
      (await answer(request(answerBody('SENTENCE_ARRANGE', questionId)))).status
    ).toBe(200);
    expect(mocks.prisma.quizAnswer.create).toHaveBeenCalledWith({
      data: expect.objectContaining({ isCorrect: true }),
    });
    expect(mocks.prisma.userVocabProgress.upsert).not.toHaveBeenCalled();
    expect(mocks.prisma.userGrammarProgress.upsert).not.toHaveBeenCalled();
  });

  it('refuses another user before revealing or parsing their snapshot', async () => {
    mocks.prisma.quizSession.findUnique.mockResolvedValue({
      ...nativeSession(),
      userId: otherId,
    });
    expect((await answer(request(answerBody()))).status).toBe(403);
    noWrites();
  });

  it('does not store a fabricated question ID as a wrong answer', async () => {
    expect(
      (await answer(request({ ...answerBody(), questionId: otherId }))).status
    ).toBe(409);
    noWrites();
  });
});

describe('native web completion', () => {
  it('keeps the existing completion transaction for a supported native snapshot', async () => {
    mocks.prisma.quizSession.findUnique.mockResolvedValue({
      ...nativeSession(),
      correctCount: 1,
    });
    mocks.prisma.quizSession.update.mockResolvedValue({
      ...nativeSession(),
      correctCount: 1,
      answers: [{ timeSpentSeconds: 2 }],
    });
    const response = await complete(request({ sessionId }));
    expect(response.status).toBe(200);
    expect(await response.json()).toMatchObject({
      totalQuestions: 1,
      correctCount: 1,
      xpEarned: 10,
    });
    expect(mocks.prisma.$transaction).toHaveBeenCalledTimes(1);
    expect(mocks.tx.dailyProgress.upsert).toHaveBeenCalledTimes(1);
    expect(mocks.tx.user.update).toHaveBeenCalledTimes(1);
  });

  it('keeps the cached result for old completed native records without a snapshot', async () => {
    mocks.prisma.quizSession.findUnique.mockResolvedValue({
      ...nativeSession(),
      correctCount: 1,
      completedAt: new Date(),
      questionsData: null,
    });
    mocks.prisma.user.findUnique.mockResolvedValue({ experiencePoints: 100 });
    const response = await complete(request({ sessionId }));
    expect(response.status).toBe(200);
    noWrites();
  });
});
