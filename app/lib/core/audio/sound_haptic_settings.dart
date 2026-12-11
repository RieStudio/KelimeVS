import 'package:flutter/foundation.dart';

/// Uygulama genelindeki ses efektleri ve titreşim tercihleri.
@immutable
class SoundHapticSettings {
  final bool soundEnabled;
  final bool hapticsEnabled;

  const SoundHapticSettings({
    this.soundEnabled = true,
    this.hapticsEnabled = true,
  });

  SoundHapticSettings copyWith({
    bool? soundEnabled,
    bool? hapticsEnabled,
  }) {
    return SoundHapticSettings(
      soundEnabled: soundEnabled ?? this.soundEnabled,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is SoundHapticSettings &&
        other.soundEnabled == soundEnabled &&
        other.hapticsEnabled == hapticsEnabled;
  }

  @override
  int get hashCode => Object.hash(soundEnabled, hapticsEnabled);
}
