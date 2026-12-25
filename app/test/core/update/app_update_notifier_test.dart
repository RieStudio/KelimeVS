import 'dart:async';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/core/update/app_update_notifier.dart';
import 'package:app/core/update/app_update_service.dart';
import 'package:app/core/update/root_route_tracker.dart';
import 'package:app/features/match_request/application/presence_controller.dart';

class _FakeAppUpdateService implements AppUpdateService {
  @override
  bool isSupportedPlatform;

  UpdateCheckResult nextCheckResult = UpdateCheckResult.updateNotAvailable;
  ImmediateUpdateOutcome nextImmediateOutcome =
      ImmediateUpdateOutcome.userDenied;
  bool nextOpenStoreResult = true;

  Completer<ImmediateUpdateOutcome>? immediateCompleter;
  int checkCalls = 0;
  int immediateCalls = 0;
  int openStoreCalls = 0;

  _FakeAppUpdateService({this.isSupportedPlatform = true});

  @override
  Future<UpdateCheckResult> checkForUpdate() async {
    checkCalls++;
    return nextCheckResult;
  }

  @override
  Future<ImmediateUpdateOutcome> performImmediateUpdate() async {
    immediateCalls++;
    final completer = immediateCompleter;
    if (completer != null) {
      return completer.future;
    }
    return nextImmediateOutcome;
  }

  @override
  Future<bool> openStorePage() async {
    openStoreCalls++;
    return nextOpenStoreResult;
  }
}

class _DummyRoute extends PageRoute<void> {
  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) =>
      const SizedBox.shrink();

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => Duration.zero;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  ProviderContainer makeContainer({
    required _FakeAppUpdateService service,
    required RootRouteTracker tracker,
    VoidCallback? onPopToRoot,
    DateTime Function()? clock,
    Duration idleDebounce = const Duration(seconds: 2),
    Duration resumedCooldown = const Duration(seconds: 2),
  }) {
    final container = ProviderContainer(
      overrides: [
        appUpdateServiceProvider.overrideWithValue(service),
        rootRouteTrackerProvider.overrideWithValue(tracker),
        appUpdateIdleDebounceProvider.overrideWithValue(idleDebounce),
        appUpdateResumedCooldownProvider.overrideWithValue(resumedCooldown),
        popToRootActionProvider.overrideWithValue(onPopToRoot ?? () {}),
        appUpdateClockProvider.overrideWithValue(clock ?? DateTime.now),
      ],
    );
    addTearDown(container.dispose);
    // Provider'ı aktif tut
    container.listen(appUpdateProvider, (_, _) {});
    return container;
  }

  test('desteklenmeyen platformda kontrol yapılmaz', () async {
    final fake = _FakeAppUpdateService(isSupportedPlatform: false);
    final tracker = RootRouteTracker();
    final container = makeContainer(service: fake, tracker: tracker);

    await container.read(appUpdateProvider.notifier).checkOnColdStart();
    await container.read(appUpdateProvider.notifier).onAppResumed();

    expect(fake.checkCalls, 0);
    expect(fake.immediateCalls, 0);
    expect(container.read(appUpdateProvider).isLocked, isFalse);
  });

  test('soğuk açılışta beklemeden kontrol eder, updateAvailable ise kilitler',
      () async {
    final fake = _FakeAppUpdateService()
      ..nextCheckResult = UpdateCheckResult.updateAvailable
      ..nextImmediateOutcome = ImmediateUpdateOutcome.userDenied;
    final tracker = RootRouteTracker();
    final rootRoute = _DummyRoute();
    tracker.didPush(rootRoute, null);

    final container = makeContainer(service: fake, tracker: tracker);
    await container.read(appUpdateProvider.notifier).checkOnColdStart();

    expect(fake.checkCalls, 1);
    expect(fake.immediateCalls, 1);
    expect(container.read(appUpdateProvider).isLocked, isTrue);

    // Kilit diske yazılmaz
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), isEmpty);
  });

  test('fail-open: kilitli değilken hata dönerse kilitlenmez', () async {
    final fake = _FakeAppUpdateService()
      ..nextCheckResult = UpdateCheckResult.error;
    final tracker = RootRouteTracker();
    tracker.didPush(_DummyRoute(), null);

    final container = makeContainer(service: fake, tracker: tracker);
    await container.read(appUpdateProvider.notifier).checkOnColdStart();

    expect(fake.checkCalls, 1);
    expect(fake.immediateCalls, 0);
    expect(container.read(appUpdateProvider).isLocked, isFalse);
  });

  test('üstte rota açıkken tetiklenmez, ana ekrana dönünce tetiklenir', () {
    fakeAsync((async) {
      final fake = _FakeAppUpdateService()
        ..nextCheckResult = UpdateCheckResult.updateAvailable;
      final tracker = RootRouteTracker();
      final rootRoute = _DummyRoute();
      final topRoute = _DummyRoute();
      tracker.didPush(rootRoute, null);
      tracker.didPush(topRoute, rootRoute);
      async.flushMicrotasks();

      final container = makeContainer(service: fake, tracker: tracker);
      container.read(appUpdateProvider.notifier).checkOnColdStart();
      async.flushMicrotasks();

      expect(fake.checkCalls, 0);
      expect(container.read(appUpdateProvider).isLocked, isFalse);

      tracker.didPop(topRoute, rootRoute);
      async.flushMicrotasks();

      expect(fake.checkCalls, 1);
      expect(fake.immediateCalls, 1);
      expect(container.read(appUpdateProvider).isLocked, isTrue);
    });
  });

  test('kısa idle boşluğunda (2 sn altında) tetiklenmez, 2 sn kalınca tetiklenir',
      () {
    fakeAsync((async) {
      final fake = _FakeAppUpdateService()
        ..nextCheckResult = UpdateCheckResult.updateAvailable;
      final tracker = RootRouteTracker();
      tracker.didPush(_DummyRoute(), null);
      final container = makeContainer(service: fake, tracker: tracker);

      final presence = container.read(presenceControllerProvider.notifier);
      presence.acquireBusy('matchmaking');
      async.flushMicrotasks();

      // Anlık idle boşluğu (< 2 sn)
      presence.releaseBusy('matchmaking');
      async.flushMicrotasks();
      async.elapse(const Duration(milliseconds: 1200));
      expect(fake.checkCalls, 0);

      presence.acquireBusy('match');
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 3));
      expect(fake.checkCalls, 0);

      // Kalıcı idle (>= 2 sn)
      presence.releaseBusy('match');
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 2));
      async.flushMicrotasks();

      expect(fake.checkCalls, 1);
      expect(fake.immediateCalls, 1);
      expect(container.read(appUpdateProvider).isLocked, isTrue);
    });
  });

  test('resumed anında güncelleme zorunluysa ve idle ise popToRoot çağrılır',
      () async {
    int popCalls = 0;
    final fake = _FakeAppUpdateService()
      ..nextCheckResult = UpdateCheckResult.updateAvailable;
    final tracker = RootRouteTracker();
    final rootRoute = _DummyRoute();
    final settingsRoute = _DummyRoute();
    tracker.didPush(rootRoute, null);
    tracker.didPush(settingsRoute, rootRoute);

    final container = makeContainer(
      service: fake,
      tracker: tracker,
      onPopToRoot: () {
        popCalls++;
        tracker.didPop(settingsRoute, rootRoute);
      },
    );

    await container.read(appUpdateProvider.notifier).onAppResumed();

    expect(popCalls, 1);
    expect(container.read(appUpdateProvider).isLocked, isTrue);
    expect(fake.immediateCalls, 1);
  });

  test('kilit kalıcı değildir: updateNotAvailable kilidi açar, error kilidi korur',
      () async {
    DateTime now = DateTime(2026, 1, 1, 12, 0, 0);
    final fake = _FakeAppUpdateService()
      ..nextCheckResult = UpdateCheckResult.updateAvailable;
    final tracker = RootRouteTracker();
    tracker.didPush(_DummyRoute(), null);

    final container = makeContainer(
      service: fake,
      tracker: tracker,
      clock: () => now,
    );

    // Önce kilitle
    await container.read(appUpdateProvider.notifier).checkOnColdStart();
    expect(container.read(appUpdateProvider).isLocked, isTrue);

    // Cooldown sonrasına ilerle, hata gelsin -> kilit korunur
    now = now.add(const Duration(seconds: 5));
    fake.nextCheckResult = UpdateCheckResult.error;
    await container.read(appUpdateProvider.notifier).onAppResumed();
    expect(container.read(appUpdateProvider).isLocked, isTrue);

    // updateNotAvailable -> kilit kalkar
    fake.nextCheckResult = UpdateCheckResult.updateNotAvailable;
    await container.read(appUpdateProvider.notifier).onAppResumed();
    expect(container.read(appUpdateProvider).isLocked, isFalse);
  });

  test('Play ekranı açıkken çift çağrı ve dönüşteki resumed döngüsü engellenir',
      () async {
    final now = DateTime(2026, 1, 1, 12, 0, 0);
    final completer = Completer<ImmediateUpdateOutcome>();
    final fake = _FakeAppUpdateService()
      ..nextCheckResult = UpdateCheckResult.updateAvailable
      ..immediateCompleter = completer;
    final tracker = RootRouteTracker();
    tracker.didPush(_DummyRoute(), null);

    final container = makeContainer(
      service: fake,
      tracker: tracker,
      clock: () => now,
    );

    final coldFuture =
        container.read(appUpdateProvider.notifier).checkOnColdStart();
    await Future<void>.delayed(Duration.zero);
    expect(fake.immediateCalls, 1);
    expect(container.read(appUpdateProvider).isImmediateFlowActive, isTrue);

    // Play ekranı açıkken gelen resumed ve buton tıklaması yoksayılır
    await container.read(appUpdateProvider.notifier).onAppResumed();
    final pressResult =
        await container.read(appUpdateProvider.notifier).onUpdatePressed();
    expect(pressResult, UpdateActionResult.ignored);
    expect(fake.immediateCalls, 1);

    // Play ekranı kapansın
    completer.complete(ImmediateUpdateOutcome.userDenied);
    await coldFuture;
    expect(container.read(appUpdateProvider).isImmediateFlowActive, isFalse);

    // Hemen ardından gelen artçı resumed döngü yaratmaz
    await container.read(appUpdateProvider.notifier).onAppResumed();
    expect(fake.immediateCalls, 1);
  });

  test('Şimdi Güncelle: updateNotAvailable kilidi açar, failed mağazaya düşer',
      () async {
    final fake = _FakeAppUpdateService()
      ..nextCheckResult = UpdateCheckResult.updateAvailable
      ..nextImmediateOutcome = ImmediateUpdateOutcome.userDenied;
    final tracker = RootRouteTracker();
    tracker.didPush(_DummyRoute(), null);

    final container = makeContainer(service: fake, tracker: tracker);
    await container.read(appUpdateProvider.notifier).checkOnColdStart();
    expect(container.read(appUpdateProvider).isLocked, isTrue);

    // Play immediate başarısız -> market/https yedeği açılır
    fake.nextImmediateOutcome = ImmediateUpdateOutcome.failed;
    fake.nextOpenStoreResult = false;
    final failRes =
        await container.read(appUpdateProvider.notifier).onUpdatePressed();
    expect(failRes, UpdateActionResult.storeOpenFailed);
    expect(fake.openStoreCalls, 1);
    expect(container.read(appUpdateProvider).storeOpenFailed, isTrue);

    // Yayın durduruldu -> kilit açılır
    fake.nextCheckResult = UpdateCheckResult.updateNotAvailable;
    final unlockRes =
        await container.read(appUpdateProvider.notifier).onUpdatePressed();
    expect(unlockRes, UpdateActionResult.unlocked);
    expect(container.read(appUpdateProvider).isLocked, isFalse);
  });

  test('resumed sırasında presence busy ise popToRoot çağrılmaz, idle + 2 sn beklenir',
      () {
    fakeAsync((async) {
      int popCalls = 0;
      final fake = _FakeAppUpdateService()
        ..nextCheckResult = UpdateCheckResult.updateAvailable;
      final tracker = RootRouteTracker();
      final rootRoute = _DummyRoute();
      final matchRoute = _DummyRoute();
      tracker.didPush(rootRoute, null);
      tracker.didPush(matchRoute, rootRoute);
      async.flushMicrotasks();

      final container = makeContainer(
        service: fake,
        tracker: tracker,
        onPopToRoot: () => popCalls++,
      );
      final presence = container.read(presenceControllerProvider.notifier);
      presence.acquireBusy('match');
      async.flushMicrotasks();

      container.read(appUpdateProvider.notifier).onAppResumed();
      async.flushMicrotasks();

      expect(popCalls, 0);
      expect(container.read(appUpdateProvider).isLocked, isFalse);
      expect(fake.immediateCalls, 0);

      // Maç bitip ana ekrana dönülünce 2 sn beklenip kilit devreye girer
      tracker.didPop(matchRoute, rootRoute);
      presence.releaseBusy('match');
      async.flushMicrotasks();

      async.elapse(const Duration(milliseconds: 1500));
      expect(container.read(appUpdateProvider).isLocked, isFalse);

      async.elapse(const Duration(milliseconds: 500));
      async.flushMicrotasks();
      expect(container.read(appUpdateProvider).isLocked, isTrue);
      expect(fake.immediateCalls, 1);
    });
  });
}
