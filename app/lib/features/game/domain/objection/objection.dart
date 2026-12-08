// Saf Dart - Flutter, Riverpod veya SharedPreferences bağımlılığı yoktur.

import '../text_normalizer.dart';

enum ObjectionType {
  typoInAnswer('typo_in_answer'),
  shouldAccept('should_accept'),
  suggestion('suggestion');

  final String apiValue;

  const ObjectionType(this.apiValue);

  static ObjectionType? fromApiValue(String? raw) {
    for (final value in ObjectionType.values) {
      if (value.apiValue == raw) return value;
    }
    return null;
  }
}

class ObjectionKey {
  final String questionId;
  final String normalizedWord;
  final ObjectionType type;

  const ObjectionKey({
    required this.questionId,
    required this.normalizedWord,
    required this.type,
  });

  factory ObjectionKey.fromRaw({
    required String questionId,
    required String word,
    required ObjectionType type,
  }) {
    return ObjectionKey(
      questionId: questionId.trim(),
      normalizedWord: TextNormalizer.normalize(word),
      type: type,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ObjectionKey &&
          runtimeType == other.runtimeType &&
          questionId == other.questionId &&
          normalizedWord == other.normalizedWord &&
          type == other.type;

  @override
  int get hashCode => Object.hash(questionId, normalizedWord, type);

  @override
  String toString() =>
      'ObjectionKey(questionId: $questionId, word: $normalizedWord, type: ${type.apiValue})';
}

class Objection {
  final String questionId;
  final String word;
  final String normalizedWord;
  final ObjectionType type;
  final int createdAtMs;

  Objection({
    required String questionId,
    required String word,
    String? normalizedWord,
    required this.type,
    required this.createdAtMs,
  })  : questionId = questionId.trim(),
        word = word.trim(),
        normalizedWord = normalizedWord ?? TextNormalizer.normalize(word);

  ObjectionKey get key => ObjectionKey(
        questionId: questionId,
        normalizedWord: normalizedWord,
        type: type,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Objection &&
          runtimeType == other.runtimeType &&
          questionId == other.questionId &&
          normalizedWord == other.normalizedWord &&
          type == other.type;

  @override
  int get hashCode => Object.hash(questionId, normalizedWord, type);

  @override
  String toString() =>
      'Objection(questionId: $questionId, word: $word, type: ${type.apiValue})';
}
