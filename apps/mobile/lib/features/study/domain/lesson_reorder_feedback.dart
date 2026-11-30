/// Server feedback for the submitted positions of one reorder question.
// OPENAPI_SCHEMA: LessonReorderFeedbackResponse
class LessonReorderFeedback {
  const LessonReorderFeedback({
    required this.feedbackVersion,
    required this.questionOrder,
    required this.submittedOrder,
    required this.correctPositions,
    required this.isCorrect,
  });

  final String feedbackVersion;
  final int questionOrder;
  final List<String> submittedOrder;
  final List<bool> correctPositions;
  final bool isCorrect;

  factory LessonReorderFeedback.fromJson(Map<String, dynamic> json) {
    final version = json['feedbackVersion'];
    final order = json['questionOrder'];
    final submitted = json['submittedOrder'];
    final positions = json['correctPositions'];
    final correct = json['isCorrect'];
    if (version is! String ||
        version.trim().isEmpty ||
        version.length > 64 ||
        order is! int ||
        order < 1 ||
        submitted is! List ||
        submitted.isEmpty ||
        submitted.any((token) => token is! String || token.isEmpty) ||
        positions is! List ||
        positions.length != submitted.length ||
        positions.any((position) => position is! bool) ||
        correct is! bool ||
        correct != positions.every((position) => position == true)) {
      throw const FormatException('Invalid lesson reorder feedback');
    }
    return LessonReorderFeedback(
      feedbackVersion: version,
      questionOrder: order,
      submittedOrder: List<String>.unmodifiable(submitted.cast<String>()),
      correctPositions: List<bool>.unmodifiable(positions.cast<bool>()),
      isCorrect: correct,
    );
  }

  Map<String, dynamic> toJson() => {
        'feedbackVersion': feedbackVersion,
        'questionOrder': questionOrder,
        'submittedOrder': submittedOrder,
        'correctPositions': correctPositions,
        'isCorrect': isCorrect,
      };
}
