import { describe, expect, it } from 'vitest';
import apiOrders from '../../../../apps/api/app/data/sentence_arrange_alternatives/n5.json';
import canonicalQuestions from '../../../../packages/database/data/sentence-arrange/n5-arrange.json';
import n4Orders from '../../../../packages/database/src/n4-alternate-token-orders.json';
import webOrders from '../../../../packages/database/src/n5-alternate-token-orders.json';
import { validAlternateTokenOrders } from '@/lib/sentence-arrange-orders';

describe('approved N5 sentence orders', () => {
  it('ships the same reviewed N5 orders in Web and FastAPI', () => {
    expect(webOrders).toEqual(apiOrders);
    expect(webOrders.map(({ order }) => order)).toEqual([
      3, 5, 6, 7, 12, 14, 15, 16, 19, 23, 24, 25, 28, 30, 36, 40, 41, 42, 43,
      44, 47, 48, 49, 50, 51, 52, 57, 58,
    ]);
    expect(
      webOrders
        .filter(({ explanation }) => explanation)
        .map(({ order }) => order)
    ).toEqual([3, 7, 14, 19, 41, 42, 43]);
  });

  it.each(webOrders)(
    'matches the N5 prompt and tiles for question $order',
    (reviewed) => {
      const canonical = canonicalQuestions.find(
        (question) => question.order === reviewed.order
      );
      expect(canonical).toMatchObject({
        koreanSentence: reviewed.koreanSentence,
        japaneseSentence: reviewed.japaneseSentence,
        jlptLevel: 'N5',
        tokens: reviewed.tokens.map((text, order) => ({ text, order })),
        ...(reviewed.explanation !== undefined && {
          explanation: reviewed.explanation,
        }),
      });
      expect(
        validAlternateTokenOrders(
          reviewed.tokens,
          reviewed.alternateTokenOrders
        )
      ).toBe(true);
    }
  );

  it('keeps the reviewed purpose and destination order for question 28', () => {
    expect(
      webOrders.find(({ order }) => order === 28)?.alternateTokenOrders
    ).toEqual([['うみ', 'に', 'およぎ', 'に', 'いきます']]);
  });

  it.each([
    { n5Order: 57, n4Order: 4 },
    { n5Order: 58, n4Order: 5 },
  ])(
    'accepts the same Japanese order for N5 $n5Order and N4 $n4Order',
    ({ n5Order, n4Order }) => {
      const n5 = webOrders.find(({ order }) => order === n5Order);
      const n4 = n4Orders.find(({ order }) => order === n4Order);

      expect(n4).toBeDefined();
      expect(n5).toMatchObject({
        japaneseSentence: n4?.japaneseSentence,
        tokens: n4?.tokens,
        alternateTokenOrders: n4?.alternateTokenOrders,
      });
    }
  );
});
