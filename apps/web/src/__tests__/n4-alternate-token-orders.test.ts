import { describe, expect, it } from 'vitest';
import apiOrders from '../../../../apps/api/app/data/sentence_arrange_alternatives/n4.json';
import canonicalQuestions from '../../../../packages/database/data/sentence-arrange/n4-arrange.json';
import webOrders from '../../../../packages/database/src/n4-alternate-token-orders.json';
import { validAlternateTokenOrders } from '@/lib/sentence-arrange-orders';

describe('approved N4 sentence orders', () => {
  it('ships the same reviewed questions in Web and FastAPI', () => {
    expect(webOrders).toEqual(apiOrders);
    expect(webOrders.map(({ order }) => order)).toEqual([
      2, 4, 5, 21, 27, 39, 40, 49, 50, 55, 59,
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
});
