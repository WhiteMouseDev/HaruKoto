import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import {
  cleanup,
  fireEvent,
  render,
  screen,
  waitFor,
} from '@testing-library/react';
import QuizPage from '@/app/(app)/study/quiz/page';
import { QUIZ_ALTERNATE_ORDERS_REFRESH_MESSAGE, QUIZ_WEB_UNSUPPORTED_MESSAGE } from '@/lib/quiz-session-snapshot';

const mocks = vi.hoisted(() => ({
  resume: vi.fn(),
  start: vi.fn(),
  answer: vi.fn(),
  complete: vi.fn(),
  push: vi.fn(),
  replace: vi.fn(),
}));
vi.mock('next/navigation', () => ({
  useRouter: () => ({ push: mocks.push, replace: mocks.replace }),
  useSearchParams: () => new URLSearchParams('resume=saved-session'),
}));
vi.mock('@/hooks/use-quiz', () => ({
  useResumeQuiz: () => ({ mutateAsync: mocks.resume }),
  useStartQuiz: () => ({ mutateAsync: mocks.start }),
  useAnswerQuestion: () => ({ mutateAsync: mocks.answer }),
  useCompleteQuiz: () => ({ mutateAsync: mocks.complete, isPending: false }),
}));
vi.mock('@/lib/supabase/client', () => ({
  createClient: () => ({ auth: {
    getSession: async () => ({ data: { session: { user: { id: 'qa-user' } } } }),
    onAuthStateChange: () => ({ data: { subscription: { unsubscribe: vi.fn() } } }),
  } }),
}));
vi.mock('@/hooks/use-wordbook', () => ({
  useAddWord: () => ({ isPending: false, mutate: vi.fn() }),
}));
vi.mock('@/lib/show-events', () => ({ showGameEvents: vi.fn() }));
vi.mock('@/lib/sounds', () => ({ playSound: vi.fn() }));

const firstId = '10000000-0000-4000-8000-000000000001';
const secondId = '10000000-0000-4000-8000-000000000002';
const question = (id = firstId, word = '映画') => ({
  questionId: id,
  questionText: word,
  questionSubText: null,
  hint: null,
  options: [
    { id: 'correct', text: '영화' },
    { id: 'other', text: '음악' },
  ],
  correctOptionId: 'correct',
});
const response = () => ({
  sessionId: 'saved-session',
  questions: [question()],
  answeredQuestionIds: [],
  correctCount: 0,
  quizType: 'VOCABULARY',
  totalQuestions: 1,
  mode: 'normal',
});

beforeEach(() => {
  vi.resetAllMocks();
  mocks.resume.mockResolvedValue(response());
  mocks.complete.mockResolvedValue({
    correctCount: 1,
    totalQuestions: 1,
    xpEarned: 10,
    accuracy: 100,
    events: [],
  });
});
afterEach(cleanup);

describe('web resume UI', () => {
  it.each([
    QUIZ_WEB_UNSUPPORTED_MESSAGE,
    QUIZ_ALTERNATE_ORDERS_REFRESH_MESSAGE,
  ])(
    'shows incompatibility guidance without starting or writing a quiz: %s',
    async (message) => {
      mocks.resume.mockRejectedValue(new Error(message));
      render(<QuizPage />);
      expect(await screen.findByRole('alert')).toHaveTextContent(message);
      expect(
        screen.queryByRole('button', { name: '다시 시도' })
      ).not.toBeInTheDocument();
      fireEvent.click(
        screen.getByRole('button', { name: '학습으로 돌아가기' })
      );
      expect(mocks.push).toHaveBeenCalledWith('/study');
      expect(mocks.resume).toHaveBeenCalledTimes(1);
      expect(mocks.start).not.toHaveBeenCalled();
      expect(mocks.answer).not.toHaveBeenCalled();
      expect(mocks.complete).not.toHaveBeenCalled();
    }
  );

  it.each([
    [
      'reviewed alternate',
      ['みち', 'を', 'ともだち', 'に', 'おしえて', 'あげました'],
      true,
    ],
    [
      'canonical order',
      ['ともだち', 'に', 'みち', 'を', 'おしえて', 'あげました'],
      true,
    ],
    [
      'swapped roles',
      ['ともだち', 'を', 'みち', 'に', 'おしえて', 'あげました'],
      false,
    ],
  ] as const)(
    'submits %s using the existing arrange receipt',
    async (_, picked, isCorrect) => {
      const canonical = [
        'ともだち',
        'に',
        'みち',
        'を',
        'おしえて',
        'あげました',
      ];
      const tokens = canonical
        .map((text, order) => ({ text, order, type: 'noun', meaning: '' }))
        .reverse();
      mocks.answer.mockImplementation(async ({ attemptId }) => ({
        answerId: attemptId,
      }));
      mocks.resume.mockResolvedValue({
        ...response(),
        mode: 'arrange',
        quizType: 'SENTENCE_ARRANGE',
        questions: [
          {
            ...question(),
            questionText: '친구에게 길을 가르쳐 주었습니다',
            koreanSentence: '친구에게 길을 가르쳐 주었습니다',
            japaneseSentence: canonical.join(''),
            options: [],
            correctOptionId: firstId,
            tokens,
            alternateTokenOrders: [
              ['みち', 'を', 'ともだち', 'に', 'おしえて', 'あげました'],
            ],
          },
        ],
      });
      render(<QuizPage />);
      await screen.findByRole('button', { name: canonical[0] });
      expect(
        screen
          .getAllByRole('button')
          .filter((button) =>
            tokens.some((token) => token.text === button.textContent)
          )
          .map((button) => button.textContent)
      ).toEqual(tokens.map((token) => token.text));
      for (const token of picked)
        fireEvent.click(screen.getByRole('button', { name: token }));
      fireEvent.click(screen.getByRole('button', { name: '확인하기' }));
      await waitFor(() =>
        expect(mocks.answer).toHaveBeenCalledWith(
          expect.objectContaining({
            questionId: firstId,
            questionType: 'SENTENCE_ARRANGE',
            selectedOptionId: isCorrect ? firstId : 'wrong',
          })
        )
      );
      expect(screen.getByRole('alert')).toHaveTextContent(
        isCorrect ? '정답이에요!' : '아쉬워요!'
      );
      fireEvent.click(screen.getByRole('button', { name: '결과 보기' }));
      await waitFor(() =>
        expect(mocks.complete).toHaveBeenCalledWith({
          sessionId: 'saved-session',
        })
      );
    }
  );

  it('retries only the same saved session after a transient load error', async () => {
    mocks.resume
      .mockRejectedValueOnce(new Error('Network unavailable'))
      .mockResolvedValueOnce(response());
    render(<QuizPage />);
    fireEvent.click(await screen.findByRole('button', { name: '다시 시도' }));
    expect(await screen.findByText('映画')).toBeInTheDocument();
    expect(mocks.resume.mock.calls).toEqual([
      [{ sessionId: 'saved-session' }],
      [{ sessionId: 'saved-session' }],
    ]);
    expect(mocks.start).not.toHaveBeenCalled();
    expect(mocks.answer).not.toHaveBeenCalled();
    expect(mocks.complete).not.toHaveBeenCalled();
  });

  it('uses answered IDs rather than slicing that many entries from the original list', async () => {
    mocks.resume.mockResolvedValue({
      ...response(),
      questions: [question(firstId, '未回答'), question(secondId, '保存済み')],
      answeredQuestionIds: [secondId],
      totalQuestions: 2,
    });
    render(<QuizPage />);
    expect(await screen.findByText('未回答')).toBeInTheDocument();
    expect(screen.queryByText('保存済み')).not.toBeInTheDocument();
    expect(screen.getByText('2/2')).toBeInTheDocument();
    expect(mocks.answer).not.toHaveBeenCalled();
  });

  it('keeps an all-saved native arrange session on an explicit result action', async () => {
    mocks.resume.mockResolvedValue({
      ...response(),
      quizType: 'SENTENCE_ARRANGE',
      mode: 'arrange',
      answeredQuestionIds: [firstId],
      correctCount: 1,
      questions: [
        {
          ...question(),
          options: [],
          correctOptionId: firstId,
          koreanSentence: '영화를 봅니다',
          japaneseSentence: '映画を見ます',
          tokens: [{ text: '映画', type: 'noun', meaning: '영화', order: 0 }],
        },
      ],
    });
    render(<QuizPage />);
    expect(
      await screen.findByText('모든 답안이 저장됐어요')
    ).toBeInTheDocument();
    expect(mocks.complete).not.toHaveBeenCalled();
    expect(mocks.start).not.toHaveBeenCalled();
    expect(mocks.answer).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole('button', { name: '결과 확인하기' }));
    await waitFor(() =>
      expect(mocks.complete).toHaveBeenCalledWith({
        sessionId: 'saved-session',
      })
    );
    await waitFor(() => expect(mocks.replace).toHaveBeenCalledTimes(1));
  });

  it('does not infer a playable empty-options question from an old server response', async () => {
    mocks.resume.mockResolvedValue({
      ...response(),
      mode: undefined,
      questions: [{ ...question(), options: [] }],
    });
    render(<QuizPage />);
    expect(await screen.findByRole('alert')).toHaveTextContent(
      '저장된 학습 기록은 유지됩니다.'
    );
    expect(
      screen.queryByRole('button', { name: '다시 시도' })
    ).not.toBeInTheDocument();
    expect(mocks.answer).not.toHaveBeenCalled();
    expect(mocks.complete).not.toHaveBeenCalled();
    expect(mocks.start).not.toHaveBeenCalled();
  });
});
