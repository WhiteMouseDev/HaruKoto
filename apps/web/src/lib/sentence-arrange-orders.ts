export function sameTokenOrder(
  actual: readonly string[],
  expected: readonly string[]
): boolean {
  return (
    actual.length === expected.length &&
    actual.every((token, index) => token === expected[index])
  );
}

export function validAlternateTokenOrders(
  canonical: string[],
  alternatives: string[][]
): boolean {
  const sortedCanonical = [...canonical].sort();
  return (
    new Set(alternatives.map((order) => JSON.stringify(order))).size ===
      alternatives.length &&
    alternatives.every(
      (order) =>
        !sameTokenOrder(order, canonical) &&
        sameTokenOrder([...order].sort(), sortedCanonical)
    )
  );
}
