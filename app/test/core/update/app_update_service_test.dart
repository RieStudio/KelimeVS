import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_update/in_app_update.dart';

import 'package:app/core/config/app_config.dart';
import 'package:app/core/update/app_update_service.dart';

AppUpdateInfo _makeInfo({
  required UpdateAvailability availability,
  bool immediateAllowed = true,
}) {
  return AppUpdateInfo(
    updateAvailability: availability,
    immediateUpdateAllowed: immediateAllowed,
    immediateAllowedPreconditions: const <int>[],
    flexibleUpdateAllowed: false,
    flexibleAllowedPreconditions: const <int>[],
    availableVersionCode: 99,
    installStatus: InstallStatus.unknown,
    packageName: AppConfig.androidPackageName,
    clientVersionStalenessDays: 0,
    updatePriority: 5,
  );
}

void main() {
  group('PlayAppUpdateService', () {
    test('desteklenmeyen platformda / debug modda checkForUpdate pasif kalır',
        () async {
      int calls = 0;
      final service = PlayAppUpdateService(
        isSupportedOverride: false,
        checkInfoFn: () async {
          calls++;
          return _makeInfo(availability: UpdateAvailability.updateAvailable);
        },
      );

      expect(service.isSupportedPlatform, isFalse);
      expect(await service.checkForUpdate(), UpdateCheckResult.updateNotAvailable);
      expect(calls, 0);
      expect(await service.performImmediateUpdate(), ImmediateUpdateOutcome.failed);
    });

    test('immediate güncelleme mevcutsa updateAvailable döner', () async {
      final service = PlayAppUpdateService(
        isSupportedOverride: true,
        checkInfoFn: () async => _makeInfo(
          availability: UpdateAvailability.updateAvailable,
          immediateAllowed: true,
        ),
      );

      expect(await service.checkForUpdate(), UpdateCheckResult.updateAvailable);
    });

    test('immediate güncelleme izinli değilse updateNotAvailable döner', () async {
      final service = PlayAppUpdateService(
        isSupportedOverride: true,
        checkInfoFn: () async => _makeInfo(
          availability: UpdateAvailability.updateAvailable,
          immediateAllowed: false,
        ),
      );

      expect(await service.checkForUpdate(), UpdateCheckResult.updateNotAvailable);
    });

    test('developerTriggeredUpdateInProgress durumunda updateAvailable döner',
        () async {
      final service = PlayAppUpdateService(
        isSupportedOverride: true,
        checkInfoFn: () async => _makeInfo(
          availability: UpdateAvailability.developerTriggeredUpdateInProgress,
          immediateAllowed: false,
        ),
      );

      expect(await service.checkForUpdate(), UpdateCheckResult.updateAvailable);
    });

    test('timeout ve istisnalarda fail-open için error döner', () async {
      final timeoutService = PlayAppUpdateService(
        isSupportedOverride: true,
        timeout: const Duration(milliseconds: 20),
        checkInfoFn: () => Completer<AppUpdateInfo>().future,
      );
      expect(await timeoutService.checkForUpdate(), UpdateCheckResult.error);

      final errorService = PlayAppUpdateService(
        isSupportedOverride: true,
        checkInfoFn: () async => throw Exception('play_error'),
      );
      expect(await errorService.checkForUpdate(), UpdateCheckResult.error);
    });

    test('performImmediateUpdate tüm sonuçları doğru eşler', () async {
      for (final entry in <AppUpdateResult, ImmediateUpdateOutcome>{
        AppUpdateResult.success: ImmediateUpdateOutcome.success,
        AppUpdateResult.userDeniedUpdate: ImmediateUpdateOutcome.userDenied,
        AppUpdateResult.inAppUpdateFailed: ImmediateUpdateOutcome.failed,
      }.entries) {
        final service = PlayAppUpdateService(
          isSupportedOverride: true,
          performImmediateFn: () async => entry.key,
        );
        expect(await service.performImmediateUpdate(), entry.value);
      }

      final throwingService = PlayAppUpdateService(
        isSupportedOverride: true,
        performImmediateFn: () async => throw Exception('boom'),
      );
      expect(
        await throwingService.performImmediateUpdate(),
        ImmediateUpdateOutcome.failed,
      );
    });

    test('openStorePage önce market:// dener, başarısız olursa https:// yedeğine geçer',
        () async {
      final launched = <Uri>[];
      final fallbackService = PlayAppUpdateService(
        isSupportedOverride: true,
        launchUrlFn: (uri) async {
          launched.add(uri);
          return uri.scheme == 'https';
        },
      );

      expect(await fallbackService.openStorePage(), isTrue);
      expect(launched.map((u) => u.toString()).toList(), [
        AppConfig.playStoreMarketUrl,
        AppConfig.playStoreWebUrl,
      ]);

      final bothFailService = PlayAppUpdateService(
        isSupportedOverride: true,
        launchUrlFn: (uri) async => throw Exception('cannot_launch'),
      );
      expect(await bothFailService.openStorePage(), isFalse);
    });
  });
}
