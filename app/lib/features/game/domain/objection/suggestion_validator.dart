// Saf Dart - Flutter veya Firebase bağımlılığı yoktur.

import '../../../../core/strings/app_strings.dart';
import '../../../profile/domain/profanity_words.dart';
import '../text_normalizer.dart';

class SuggestionValidationResult {
  final bool isValid;
  final String? cleanedWord;
  final String? errorMessage;

  const SuggestionValidationResult._({
    required this.isValid,
    this.cleanedWord,
    this.errorMessage,
  });

  const SuggestionValidationResult.valid(String cleanedWord)
      : this._(isValid: true, cleanedWord: cleanedWord);

  const SuggestionValidationResult.invalid(String errorMessage)
      : this._(isValid: false, errorMessage: errorMessage);
}

abstract final class SuggestionValidator {
  static const int maxLength = 40;

  static final RegExp _multiSpaceRegex = RegExp(r'\s+');
  static final RegExp _hasLetterRegex = RegExp(r'[a-zA-ZçÇğĞıIİiöÖşŞüÜ]');
  static final RegExp _urlRegex = RegExp(
    r'(https?:\/\/|www\.|[a-zA-Z0-9-]+\.(com|net|org|io|tr|gov|edu|co|app|dev|xyz|info|biz|me)(\/|\b))',
    caseSensitive: false,
  );
  static final RegExp _controlCharsRegex = RegExp(r'[\u0000-\u001F\u007F]');

  static SuggestionValidationResult validate(String? raw) {
    if (raw == null) {
      return const SuggestionValidationResult.invalid(
        AppStrings.suggestionEmptyError,
      );
    }

    final cleaned = raw.trim().replaceAll(_multiSpaceRegex, ' ');
    if (cleaned.isEmpty) {
      return const SuggestionValidationResult.invalid(
        AppStrings.suggestionEmptyError,
      );
    }

    if (cleaned.length > maxLength) {
      return const SuggestionValidationResult.invalid(
        AppStrings.suggestionTooLongError,
      );
    }

    if (_controlCharsRegex.hasMatch(cleaned)) {
      return const SuggestionValidationResult.invalid(
        AppStrings.suggestionInvalidError,
      );
    }

    // URL benzeri girdileri reddet
    if (_urlRegex.hasMatch(cleaned)) {
      return const SuggestionValidationResult.invalid(
        AppStrings.suggestionInvalidError,
      );
    }

    // Yalnızca rakam ve/veya sembol içeren girdileri reddet (en az bir harf gerekli)
    if (!_hasLetterRegex.hasMatch(cleaned)) {
      return const SuggestionValidationResult.invalid(
        AppStrings.suggestionInvalidError,
      );
    }

    final normalized = TextNormalizer.normalize(cleaned);
    if (normalized.isEmpty) {
      return const SuggestionValidationResult.invalid(
        AppStrings.suggestionInvalidError,
      );
    }

    // Mevcut küfür/uygunsuz kelime filtresi
    for (final badWord in profanityWords) {
      if (normalized.contains(badWord)) {
        return const SuggestionValidationResult.invalid(
          AppStrings.suggestionProfanityError,
        );
      }
    }

    return SuggestionValidationResult.valid(cleaned);
  }
}
