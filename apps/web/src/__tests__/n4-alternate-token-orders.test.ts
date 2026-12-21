import { describe, expect, it } from 'vitest';
import apiOrders from '../../../../apps/api/app/data/sentence_arrange_alternatives/n4.json';
import canonicalQuestions from '../../../../packages/database/data/sentence-arrange/n4-arrange.json';
import webOrders from '../../../../packages/database/src/n4-alternate-token-orders.json';
import { validAlternateTokenOrders } from '@/lib/sentence-arrange-orders';

describe('approved N4 sentence orders', () => {
  it('ships the same reviewed questions in Web and FastAPI', () => {
    expect(webOrders).toEqual(apiOrders);
    expect(webOrders.map(({ order }) => order)).toEqual([
      2, 3, 4, 5, 7, 21, 27, 32, 39, 40, 44, 45, 49, 50, 55, 57, 59,
    ]);
  });

  it.each(webOrders)('matches canonical N4 question $order', (reviewed) => {
    const canonical = canonicalQuestions.find(
      (question) => question.order === reviewed.order
    );
    expect(canonical).toMatchObject({
      koreanSentence: reviewed.koreanSentence,
      japaneseSentence: reviewed.japaneseSentence,
      jlptLevel: 'N4',
      tokens: reviewed.tokens.map((text, order) => ({ text, order })),
    });
    expect(reviewed.alternateTokenOrders.length).toBeGreaterThan(0);
    expect(
      validAlternateTokenOrders(reviewed.tokens, reviewed.alternateTokenOrders)
    ).toBe(true);
  });

  it('keeps the calendar as the pasted item in N4 question 2', () => {
    const calendarQuestion = webOrders.find(({ order }) => order === 2)!;
    expect(calendarQuestion.alternateTokenOrders).toEqual([
      ['カレンダー', 'が', 'かべ', 'に', 'はって', 'あります'],
    ]);
  });

  it.each([
    [3, [['しりょう', 'を', 'あした', 'の', 'ために', 'よんで', 'おきました']]],
    [7, [['もう', 'かれ', 'は', 'かえった', 'はずです']]],
    [
      32,
      [
        [
          'きょうしつ',
          'に',
          'せんせい',
          'が',
          'はいると',
          'みんな',
          'しずかに',
          'なりました',
        ],
      ],
    ],
    [44, [['もう', 'その', 'みせ', 'は', 'しまっている', 'はずです']]],
    [
      45,
      [
        ['ごはん', 'を', 'いま', 'ちょうど', 'たべた', 'ところです'],
        ['ちょうど', 'いま', 'ごはん', 'を', 'たべた', 'ところです'],
        ['ごはん', 'を', 'ちょうど', 'いま', 'たべた', 'ところです'],
      ],
    ],
    [57, [['うんどうかい', 'は', 'あめ', 'が', 'ふっても', 'します']]],
  ] as const)(
    'ships exactly the approved orders for N4 question %i',
    (order, alternatives) => {
      expect(
        webOrders.find((question) => question.order === order)
          ?.alternateTokenOrders
      ).toEqual(alternatives);
    }
  );

  it('rejects duplicate, repeated-tile and unknown-tile alternatives for question 45', () => {
    const { tokens, alternateTokenOrders } = webOrders.find(
      ({ order }) => order === 45
    )!;
    const alternate = alternateTokenOrders[0];
    expect(validAlternateTokenOrders(tokens, [alternate, alternate])).toBe(
      false
    );
    expect(
      validAlternateTokenOrders(tokens, [
        alternate.map((token) => (token === 'いま' ? 'ごはん' : token)),
      ])
    ).toBe(false);
    expect(
      validAlternateTokenOrders(tokens, [
        alternate.map((token) => (token === 'いま' ? 'きのう' : token)),
      ])
    ).toBe(false);
  });
});
