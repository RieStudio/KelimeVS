import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';

/// Google Play güncelleme kontrolünün sonucu.
enum UpdateCheckResult {
  /// Zorunlu (immediate) güncelleme mevcut veya yarım kalmış güncelleme sürüyor.
  updateAvailable,

  /// Güncelleme yok veya bu platform/derleme modunda kontrol devre dışı.
  updateNotAvailable,

  /// Zaman aşımı, ağ hatası veya Play API hatası.
  error,
}

/// Play Store immediate güncelleme akışının sonucu.
enum ImmediateUpdateOutcome {
  success,
  userDenied,
  failed,
}

/// Testlerde sahte (fake) implementasyonla değiştirilebilen uygulama güncelleme servisi.
abstract class AppUpdateService {
  /// Yalnızca Android release/profile derlemelerinde `true` döner.
  bool get isSupportedPlatform;

  /// Google Play'de zorunlu güncelleme olup olmadığını kontrol eder.
  Future<UpdateCheckResult> checkForUpdate();

  /// Google Play immediate güncelleme ekranını açar.
  Future<ImmediateUpdateOutcome> performImmediateUpdate();

  /// Önce `market://` derin bağlantısını, başarısız olursa `https://` web
  /// adresini harici tarayıcı/Play Store'da açar.
  Future<bool> openStorePage();
}

/// `in_app_update` ve `url_launcher` tabanlı gerçek Google Play implementasyonu.
class PlayAppUpdateService implements AppUpdateService {
  static const Duration defaultCheckTimeout = Duration(seconds: 5);

  final Duration timeout;
  final String marketUrl;
  final String webUrl;
  final bool? isSupportedOverride;
  final Future<AppUpdateInfo> Function() _checkInfoFn;
  final Future<AppUpdateResult> Function() _performImmediateFn;
  final Future<bool> Function(Uri uri) _launchUrlFn;

  PlayAppUpdateService({
    this.timeout = defaultCheckTimeout,
    this.marketUrl = AppConfig.playStoreMarketUrl,
    this.webUrl = AppConfig.playStoreWebUrl,
    this.isSupportedOverride,
    Future<AppUpdateInfo> Function()? checkInfoFn,
    Future<AppUpdateResult> Function()? performImmediateFn,
    Future<bool> Function(Uri uri)? launchUrlFn,
  })  : _checkInfoFn = checkInfoFn ?? InAppUpdate.checkForUpdate,
        _performImmediateFn =
            performImmediateFn ?? InAppUpdate.performImmediateUpdate,
        _launchUrlFn = launchUrlFn ??
            ((Uri uri) => launchUrl(uri, mode: LaunchMode.externalApplication));

  @override
  bool get isSupportedPlatform {
    final override = isSupportedOverride;
    if (override != null) return override;
    return !kDebugMode &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android;
  }

  @override
  Future<UpdateCheckResult> checkForUpdate() async {
    if (!isSupportedPlatform) return UpdateCheckResult.updateNotAvailable;
    try {
      final info = await _checkInfoFn().timeout(timeout);
      if (info.updateAvailability ==
              UpdateAvailability.developerTriggeredUpdateInProgress ||
          (info.updateAvailability == UpdateAvailability.updateAvailable &&
              info.immediateUpdateAllowed)) {
        return UpdateCheckResult.updateAvailable;
      }
      return UpdateCheckResult.updateNotAvailable;
    } on TimeoutException {
      debugPrint('[AppUpdate] checkForUpdate timed out after ${timeout.inSeconds}s');
      return UpdateCheckResult.error;
    } catch (e) {
      debugPrint('[AppUpdate] checkForUpdate failed: $e');
      return UpdateCheckResult.error;
    }
  }

  @override
  Future<ImmediateUpdateOutcome> performImmediateUpdate() async {
    if (!isSupportedPlatform) return ImmediateUpdateOutcome.failed;
    try {
      final result = await _performImmediateFn();
      switch (result) {
        case AppUpdateResult.success:
          return ImmediateUpdateOutcome.success;
        case AppUpdateResult.userDeniedUpdate:
          return ImmediateUpdateOutcome.userDenied;
        case AppUpdateResult.inAppUpdateFailed:
          return ImmediateUpdateOutcome.failed;
      }
    } catch (e) {
      debugPrint('[AppUpdate] performImmediateUpdate failed: $e');
      return ImmediateUpdateOutcome.failed;
    }
  }

  @override
  Future<bool> openStorePage() async {
    final marketUri = Uri.parse(marketUrl);
    try {
      if (await _launchUrlFn(marketUri)) {
        return true;
      }
    } catch (e) {
      debugPrint('[AppUpdate] market:// launch failed: $e');
    }

    final webUri = Uri.parse(webUrl);
    try {
      return await _launchUrlFn(webUri);
    } catch (e) {
      debugPrint('[AppUpdate] https:// Play Store launch failed: $e');
      return false;
    }
  }
}
