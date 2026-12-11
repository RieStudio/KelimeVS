import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'audio_settings_provider.dart';
import 'feedback_service.dart';

/// Uygulama genelinde ses efektleri ve titreşim geri bildirimi sağlayan sağlayıcı.
///
/// Testlerde `feedbackServiceProvider.overrideWithValue(...)` ile kolayca
/// sahtelenebilir.
final feedbackServiceProvider = Provider<FeedbackService>((ref) {
  final service = AudioHapticFeedbackService(
    readSettings: () => ref.read(audioSettingsProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});
