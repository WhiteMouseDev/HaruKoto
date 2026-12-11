import { describe, expect, it } from 'vitest';
import apiOrders from '../../../../apps/api/app/data/sentence_arrange_alternatives/n5.json';
import canonicalQuestions from '../../../../packages/database/data/sentence-arrange/n5-arrange.json';
import webOrders from '../../../../packages/database/src/n5-alternate-token-orders.json';
import { validAlternateTokenOrders } from '@/lib/sentence-arrange-orders';

describe('approved N5 sentence orders', () => {
  it('ships the same reviewed order for question 28 in Web and FastAPI', () => {
    expect(webOrders).toEqual(apiOrders);
    expect(webOrders.map(({ order }) => order)).toEqual([28]);
    const [reviewed] = webOrders;
    const canonical = canonicalQuestions.find(
      (question) => question.order === reviewed.order
    );
    expect(canonical).toMatchObject({
      koreanSentence: reviewed.koreanSentence,
      japaneseSentence: reviewed.japaneseSentence,
      jlptLevel: 'N5',
      tokens: reviewed.tokens.map((text, order) => ({ text, order })),
    });
    expect(reviewed.alternateTokenOrders).toEqual([
      ['うみ', 'に', 'およぎ', 'に', 'いきます'],
    ]);
    expect(
      validAlternateTokenOrders(reviewed.tokens, reviewed.alternateTokenOrders)
    ).toBe(true);
  });
});
