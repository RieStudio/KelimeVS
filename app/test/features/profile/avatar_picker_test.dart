import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/utils/avatar_ids.dart';
import 'package:app/core/widgets/player_avatar.dart';
import 'package:app/features/auth/application/auth_notifier.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/data/profile_api_client.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:app/features/profile/domain/economy_config.dart';
import 'package:app/features/profile/presentation/profile_screen.dart';
import 'package:app/features/profile/presentation/widgets/avatar_picker_bottom_sheet.dart';

class _PickerAuthRepo implements AuthRepository {
  final bool guest;
  _PickerAuthRepo({this.guest = false});

  @override
  bool get isAuthenticated => true;
  @override
  String? get currentUid => 'u_picker_test';
  @override
  bool get isGuest => guest;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PickerAuthNotifier extends AuthNotifier {
  final bool isGoogleLinked;
  _PickerAuthNotifier({this.isGoogleLinked = true});

  @override
  AuthUiState build() => AuthUiState(
        isAuthenticated: true,
        isGoogleLinked: isGoogleLinked,
        linkedEmail: isGoogleLinked ? 'test@google.com' : null,
      );
}

class _PickerProfileRepo implements ProfileRepository {
  String _avatarId = AvatarIds.defaultId;

  @override
  Future<String?> getNickname() async => 'TestOyuncu';
  @override
  Future<void> setNickname(String nickname) async {}
  @override
  Future<bool> hasNickname() async => true;
  @override
  Future<int> getCoins({int defaultCoins = 100}) async => 100;
  @override
  Future<void> setCoins(int coins) async {}
  @override
  Future<String> getEquippedFrame({String defaultFrame = 'classic'}) async =>
      'classic';
  @override
  Future<void> setEquippedFrame(String frame) async {}
  @override
  Future<String> getAvatarId(
          {String defaultAvatarId = AvatarIds.defaultId}) async =>
      _avatarId;
  @override
  Future<void> setAvatarId(String avatarId) async {
    _avatarId = AvatarIds.normalize(avatarId);
  }

  @override
  Future<bool> isNicknameSyncPending() async => false;
  @override
  Future<void> setNicknameSyncPending(bool pending) async {}
  @override
  Future<UserStats> getStats({String? uid}) async => const UserStats();
  @override
  Future<void> setStats(String uid, UserStats stats) async {}
  @override
  Future<EconomyConfig?> getEconomyConfig() async => null;
  @override
  Future<void> setEconomyConfig(EconomyConfig config) async {}
  @override
  Future<void> clear({String? uid}) async {}
}

class _PickerProfileApiClient implements ProfileApiClient {
  final List<String> setAvatarCalls = [];
  int concurrentCalls = 0;
  int maxConcurrentCalls = 0;
  Completer<AvatarUpdateResult>? pendingCompleter;
  AvatarUpdateResult nextResult = const AvatarUpdateSuccess('f3');

  @override
  Future<UserProfileModel?> getProfile() async => const UserProfileModel(
        uid: 'u_picker_test',
        nickname: 'TestOyuncu',
        coins: 100,
        avatarId: 'm1',
      );

  @override
  Future<ProfileUpdateResult> updateNickname(String nickname) async =>
      ProfileUpdateSuccess(nickname);
  @override
  Future<PhotoSettingResult> setPhotoSetting({bool? enabled, bool? noticeSeen}) async => const PhotoSettingSuccess(useGooglePhoto: true, photoNoticeSeen: true);



  @override
  Future<AvatarUpdateResult> setAvatar(String avatarId) async {
    setAvatarCalls.add(avatarId);
    concurrentCalls++;
    if (concurrentCalls > maxConcurrentCalls) {
      maxConcurrentCalls = concurrentCalls;
    }
    try {
      if (pendingCompleter != null) {
        return await pendingCompleter!.future;
      }
      return nextResult;
    } finally {
      concurrentCalls--;
    }
  }

  @override
  Future<bool> deleteProfile() async => true;
  @override
  Future<bool> updateAllowMatchRequests(bool allow) async => true;
  @override
  Future<DailyCalendarClaimResult> claimDailyCalendar() async =>
      const DailyCalendarDisabled();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget buildProfileApp({
    required _PickerProfileApiClient apiClient,
    bool isGoogleLinked = true,
  }) {
    return ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(
          _PickerAuthRepo(guest: !isGoogleLinked),
        ),
        authNotifierProvider.overrideWith(
          () => _PickerAuthNotifier(isGoogleLinked: isGoogleLinked),
        ),
        profileRepositoryProvider.overrideWithValue(_PickerProfileRepo()),
        profileApiClientProvider.overrideWithValue(apiClient),
      ],
      child: const MaterialApp(
        home: ProfileScreen(),
      ),
    );
  }

  testWidgets('1. Profil avatarına dokununca seçici açılır, 8 hücre ve seçili vurgu görünür',
      (tester) async {
    final api = _PickerProfileApiClient();
    await tester.pumpWidget(buildProfileApp(apiClient: api));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('profile_avatar_edit_badge')), findsOneWidget);

    await tester.tap(find.byKey(const Key('profile_avatar_edit_button')));
    await tester.pumpAndSettle();

    expect(find.byType(AvatarPickerBottomSheet), findsOneWidget);
    expect(find.text(AppStrings.avatarPickerTitle), findsOneWidget);

    for (final id in AvatarIds.all) {
      expect(find.byKey(Key('avatar_option_$id')), findsOneWidget);
    }
    expect(find.byKey(const Key('avatar_selected_badge_m1')), findsOneWidget);
  });

  testWidgets('2. Yeni avatara dokununca setAvatar çağrılır, 150ms sonra panel kapanır',
      (tester) async {
    final api = _PickerProfileApiClient()
      ..nextResult = const AvatarUpdateSuccess('f3');
    await tester.pumpWidget(buildProfileApp(apiClient: api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profile_avatar_edit_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('avatar_option_f3')));
    await tester.pump();
    expect(api.setAvatarCalls, ['f3']);
    expect(find.byKey(const Key('profile_back_button')), findsNothing);

    // 150ms geçiş süresi sonrası panel kapanır
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarPickerBottomSheet), findsNothing);
    expect(find.byKey(const Key('profile_back_button')), findsNothing);

    final avatarWidget = tester.widget<PlayerAvatar>(find.byType(PlayerAvatar));
    expect(avatarWidget.avatarId, 'f3');
  });

  testWidgets('3. Zaten seçili avatara dokunulunca sunucu çağrısı yapılmaz ve panel kapanır',
      (tester) async {
    final api = _PickerProfileApiClient();
    await tester.pumpWidget(buildProfileApp(apiClient: api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profile_avatar_edit_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('avatar_option_m1')));
    await tester.pumpAndSettle();

    expect(api.setAvatarCalls, isEmpty);
    expect(find.byType(AvatarPickerBottomSheet), findsNothing);
  });

  testWidgets('4. Sunucu hata verirse avatar eski değerde kalır ve SnackBar hata mesajı gösterilir',
      (tester) async {
    final api = _PickerProfileApiClient()
      ..nextResult = const AvatarUpdateNetworkError('network_fail');
    await tester.pumpWidget(buildProfileApp(apiClient: api));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profile_avatar_edit_button')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('avatar_option_f2')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(api.setAvatarCalls, ['f2']);
    expect(find.text(AppStrings.avatarUpdateError), findsOneWidget);

    final avatarWidget = tester.widget<PlayerAvatar>(find.byType(PlayerAvatar));
    expect(avatarWidget.avatarId, 'm1');
  });

  testWidgets('5. Misafir kullanıcı için de avatar seçici açılır ve seçim yapılabilir',
      (tester) async {
    final api = _PickerProfileApiClient()
      ..nextResult = const AvatarUpdateSuccess('m4');
    await tester.pumpWidget(
      buildProfileApp(apiClient: api, isGoogleLinked: false),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('profile_avatar_edit_button')));
    await tester.pumpAndSettle();
    expect(find.byType(AvatarPickerBottomSheet), findsOneWidget);

    await tester.tap(find.byKey(const Key('avatar_option_m4')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();

    expect(api.setAvatarCalls, ['m4']);
    final avatarWidget = tester.widget<PlayerAvatar>(find.byType(PlayerAvatar));
    expect(avatarWidget.avatarId, 'm4');
  });

  test('6. Hızlı ardışık setAvatar çağrılarında eş zamanlı çakışma olmaz ve son seçim kazanır',
      () async {
    final api = _PickerProfileApiClient();
    final firstCompleter = Completer<AvatarUpdateResult>();
    api.pendingCompleter = firstCompleter;

    final container = ProviderContainer(
      overrides: [
        authRepositoryProvider.overrideWithValue(_PickerAuthRepo()),
        profileRepositoryProvider.overrideWithValue(_PickerProfileRepo()),
        profileApiClientProvider.overrideWithValue(api),
      ],
    );
    addTearDown(container.dispose);

    container.read(profileProvider);
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final f1 = container.read(profileProvider.notifier).setAvatar('m2');
    final f2 = container.read(profileProvider.notifier).setAvatar('m3');
    final f3 = container.read(profileProvider.notifier).setAvatar('f4');

    // İyimser olarak hemen son seçim (f4) görünür
    expect(container.read(profileProvider).avatarId, 'f4');

    // İlk istek tamamlanınca ikinci (m3) atlanır, sadece son (f4) gönderilir
    api.pendingCompleter = null;
    api.nextResult = const AvatarUpdateSuccess('f4');
    firstCompleter.complete(const AvatarUpdateSuccess('m2'));

    await Future.wait([f1, f2, f3]);

    expect(api.maxConcurrentCalls, 1);
    expect(api.setAvatarCalls, ['m2', 'f4']);
    expect(container.read(profileProvider).avatarId, 'f4');
  });
}
