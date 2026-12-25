import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/update/app_update_notifier.dart';
import 'package:app/core/update/app_update_service.dart';
import 'package:app/features/update/presentation/force_update_screen.dart';

class _StubUpdateService implements AppUpdateService {
  @override
  bool isSupportedPlatform = true;

  UpdateCheckResult checkResult = UpdateCheckResult.updateAvailable;
  ImmediateUpdateOutcome immediateOutcome = ImmediateUpdateOutcome.failed;
  bool openStoreResult = false;
  int checkCalls = 0;

  @override
  Future<UpdateCheckResult> checkForUpdate() async {
    checkCalls++;
    return checkResult;
  }

  @override
  Future<ImmediateUpdateOutcome> performImmediateUpdate() async {
    return immediateOutcome;
  }

  @override
  Future<bool> openStorePage() async {
    return openStoreResult;
  }
}

void main() {
  testWidgets(
      'ForceUpdateScreen küçük ekranda taşmadan çizilir ve geri tuşunu engeller',
      (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final stub = _StubUpdateService();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appUpdateServiceProvider.overrideWithValue(stub),
        ],
        child: const Directionality(
          textDirection: TextDirection.ltr,
          child: MediaQuery(
            data: MediaQueryData(size: Size(360, 640)),
            child: ForceUpdateScreen(),
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('force_update_screen')), findsOneWidget);
    expect(find.text(AppStrings.forceUpdateTitle), findsOneWidget);
    expect(find.text(AppStrings.forceUpdateMessage), findsOneWidget);
    expect(find.text(AppStrings.forceUpdateButton), findsOneWidget);

    final popScope = tester.widget<PopScope>(find.byType(PopScope));
    expect(popScope.canPop, isFalse);

    // Yasaklı kelimeler geçmemeli
    final combined =
        '${AppStrings.forceUpdateTitle} ${AppStrings.forceUpdateMessage} ${AppStrings.forceUpdateButton} ${AppStrings.forceUpdateStoreError}'
            .toLowerCase();
    expect(combined.contains('bot'), isFalse);
    expect(combined.contains('yapay zeka'), isFalse);
    expect(combined.contains('alıştırma maçı'), isFalse);

    // "Şimdi Güncelle" -> mağaza açılamazsa satır içi hata gösterilir
    await tester.tap(find.byKey(const Key('force_update_button')));
    await tester.pumpAndSettle();

    expect(stub.checkCalls, 1);
    expect(find.byKey(const Key('force_update_store_error')), findsOneWidget);
    expect(find.text(AppStrings.forceUpdateStoreError), findsOneWidget);
  });
}
