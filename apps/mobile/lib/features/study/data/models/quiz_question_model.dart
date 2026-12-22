class QuizOption {
  final String id;
  final String text;

  const QuizOption({required this.id, required this.text});

  factory QuizOption.fromJson(Map<String, dynamic> json) {
    return QuizOption(
      id: json['id'] as String,
      text: json['text'] as String,
    );
  }
}

class QuizQuestionModel {
  final String questionId;
  final String questionText;
  final String? questionSubText;
  final String? hint;
  final List<QuizOption> options;
  final String correctOptionId;
  // Cloze fields
  final String? sentence;
  final String? translation;
  final String? explanation;
  final String? grammarPoint;
  // Sentence arrange fields
  final String? koreanSentence;
  final String? japaneseSentence;
  final List<String>? tokens;
  final List<List<String>> alternateTokenOrders;
  final String? wordOrderNote;
  // Typing fields
  final String? prompt;
  final String? answer;
  final List<String>? distractors;
  // Vocabulary/Grammar meta (for feedback display)
  final String? meaningKo;
  // Matching fields (from matchingPairs API response)
  final String? matchingWord;
  final String? matchingMeaning;

  const QuizQuestionModel({
    required this.questionId,
    required this.questionText,
    this.questionSubText,
    this.hint,
    required this.options,
    required this.correctOptionId,
    this.sentence,
    this.translation,
    this.explanation,
    this.grammarPoint,
    this.koreanSentence,
    this.japaneseSentence,
    this.tokens,
    this.alternateTokenOrders = const [],
    this.wordOrderNote,
    this.prompt,
    this.answer,
    this.distractors,
    this.meaningKo,
    this.matchingWord,
    this.matchingMeaning,
  });

  factory QuizQuestionModel.fromJson(Map<String, dynamic> json) {
    final tokens =
        (json['tokens'] as List<dynamic>?)?.map((e) => e as String).toList();
    final wordOrderNote = json['wordOrderNote'];
    return QuizQuestionModel(
      questionId: json['questionId'] as String,
      questionText: json['questionText'] as String,
      questionSubText: json['questionSubText'] as String?,
      hint: json['hint'] as String?,
      options: (json['options'] as List<dynamic>? ?? [])
          .map((e) => QuizOption.fromJson(e as Map<String, dynamic>))
          .toList(),
      correctOptionId: (json['correctOptionId'] ?? '') as String,
      sentence: json['sentence'] as String?,
      translation: json['translation'] as String?,
      explanation: json['explanation'] as String?,
      grammarPoint: json['grammarPoint'] as String?,
      koreanSentence: json['koreanSentence'] as String?,
      japaneseSentence: json['japaneseSentence'] as String?,
      tokens: tokens,
      alternateTokenOrders:
          _parseAlternateTokenOrders(json['alternateTokenOrders'], tokens),
      wordOrderNote: wordOrderNote is String ? wordOrderNote : null,
      prompt: json['prompt'] as String?,
      answer: json['answer'] as String?,
      distractors: (json['distractors'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList(),
      meaningKo: json['meaningKo'] as String?,
      matchingWord: json['word'] as String?,
      matchingMeaning: json['meaning'] as String?,
    );
  }

  static List<List<String>> _parseAlternateTokenOrders(
      Object? raw, List<String>? tokens) {
    if (raw is! List<Object?> || tokens == null || tokens.isEmpty) {
      return const [];
    }

    final tokenCounts = <String, int>{};
    for (final token in tokens) {
      tokenCounts.update(token, (count) => count + 1, ifAbsent: () => 1);
    }

    final orders = <List<String>>[];
    for (final row in raw) {
      if (row is! List<Object?> || row.length != tokens.length) continue;
      final remaining = Map.of(tokenCounts);
      final order = <String>[];
      for (final token in row) {
        if (token is! String || token.trim().isEmpty) break;
        final count = remaining[token] ?? 0;
        if (count == 0) break;
        remaining[token] = count - 1;
        order.add(token);
      }
      if (order.length == tokens.length) {
        orders.add(List.unmodifiable(order));
      }
    }
    return List.unmodifiable(orders);
  }
}
