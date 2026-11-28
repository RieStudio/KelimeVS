import 'package:flutter/foundation.dart';

/// Release ve debug derlemelerinde Android logcat'e (`I/flutter`) doğrudan
/// `[ADS]` önekli tanı satırı yazar.
///
/// Kişisel veri, kullanıcı kimliği veya `claimId` ASLA geçirilmemelidir.
void adsLog(String msg) {
  // ignore: avoid_print
  print('[ADS] $msg');
}

/// Yalnızca debug/profile modlarında yazılan gürültüsüz tanı logu
/// (örn. başarılı banner yüklemeleri).
void adsDebugLog(String msg) {
  if (!kReleaseMode) {
    adsLog(msg);
  }
}

/// Reklam birimi kimliğini son 4 hanesi görünecek şekilde maskeler.
String maskAdUnitId(String id) {
  final trimmed = id.trim();
  if (trimmed.isEmpty) return 'empty';
  final tail =
      trimmed.length >= 4 ? trimmed.substring(trimmed.length - 4) : trimmed;
  return 'len=${trimmed.length},tail=***$tail';
}
