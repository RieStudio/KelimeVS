import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/core/audio/feedback_provider.dart';
import 'package:app/core/audio/feedback_service.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/theme/app_dimens.dart';
import 'package:app/core/utils/avatar_ids.dart';
import 'package:app/core/utils/photo_url_helper.dart';
import 'package:app/core/widgets/game_checkbox.dart';
import 'package:app/core/widgets/player_avatar.dart';
import 'package:app/core/widgets/player_card.dart';
import 'package:app/features/auth/application/auth_notifier.dart';
import 'package:app/features/auth/data/auth_repository.dart';
import 'package:app/features/game/data/local_match_history_repository.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/home/presentation/home_screen.dart';
import 'package:app/features/leaderboard/domain/models/leaderboard_models.dart';
import 'package:app/features/match_request/data/match_request_messages.dart';
import 'package:app/features/online/domain/models/online_match_state.dart';
import 'package:app/features/online/domain/models/online_messages.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/data/profile_api_client.dart';
import 'package:app/features/profile/data/profile_repository.dart';
import 'package:app/features/profile/domain/economy_config.dart';
import 'package:app/features/profile/domain/public_profile_model.dart';
import 'package:app/features/profile/presentation/blocked_users_screen.dart';
import 'package:app/features/profile/presentation/profile_screen.dart';
import 'package:app/features/profile/presentation/public_profile_screen.dart';
import 'package:app/features/profile/presentation/widgets/avatar_picker_bottom_sheet.dart';

class _PhotoAuthRepo implements AuthRepository {
  final bool guest;
  final String uid;
  _PhotoAuthRepo({this.guest = false, this.uid = 'u_photo_test'});

  @override
  bool get isAuthenticated => true;
  @override
  String? get currentUid => uid;
  @override
  bool get isGuest => guest;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _PhotoAuthNotifier extends AuthNotifier {
  final bool isGoogleLinked;
  _PhotoAuthNotifier({this.isGoogleLinked = true});

  @override
  AuthUiState build() => AuthUiState(
        isAuthenticated: true,
        isGoogleLinked: isGoogleLinked,
        linkedEmail: isGoogleLinked ? 'test@google.com' : null,
      );
}

class _PhotoProfileRepo implements ProfileRepository {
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

class _PhotoProfileApiClient implements ProfileApiClient {
  UserProfileModel? nextProfile;
  AvatarUpdateResult nextAvatarResult = const AvatarUpdateSuccess('m2');
  PhotoSettingResult Function(bool? enabled, bool? noticeSeen)?
      onPhotoSettingCall;
  Completer<PhotoSettingResult>? pendingPhotoSettingCompleter;
  final List<({bool? enabled, bool? noticeSeen})> photoSettingCalls = [];
  final List<String> avatarCalls = [];

  @override
  Future<UserProfileModel?> getProfile() async => nextProfile;

  @override
  Future<ProfileUpdateResult> updateNickname(String nickname) async =>
      ProfileUpdateSuccess(nickname);

  @override
  Future<AvatarUpdateResult> setAvatar(String avatarId) async {
    avatarCalls.add(avatarId);
    return nextAvatarResult;
  }

  @override
  Future<PhotoSettingResult> setPhotoSetting({
    bool? enabled,
    bool? noticeSeen,
  }) async {
    photoSettingCalls.add((enabled: enabled, noticeSeen: noticeSeen));
    if (pendingPhotoSettingCompleter != null) {
      return pendingPhotoSettingCompleter!.future;
    }
    if (onPhotoSettingCall != null) {
      return onPhotoSettingCall!(enabled, noticeSeen);
    }
    return PhotoSettingSuccess(
      useGooglePhoto: enabled ?? true,
      photoNoticeSeen: noticeSeen ?? true,
      photoUrl: (enabled ?? true)
          ? 'https://lh3.googleusercontent.com/a/photo=s128-c'
          : null,
    );
  }

  @override
  Future<bool> deleteProfile() async => true;

  @override
  Future<bool> updateAllowMatchRequests(bool allow) async => true;

  @override
  Future<DailyCalendarClaimResult> claimDailyCalendar() async =>
      const DailyCalendarClaimNetworkError();
}

class _FixedProfileNotifier extends ProfileNotifier {
  final ProfileState _initial;
  _FixedProfileNotifier(this._initial);

  @override
  ProfileState build() => _initial;
}

class _ConnectedNetworkNotifier extends NetworkStatusNotifier {
  @override
  NetworkState build() => const NetworkState(status: NetworkStatus.online);
}

class _FakePublicProfileService implements PublicProfileService {
  final List<({String uid, String reason, String? details})> reportCalls = [];

  @override
  Future<String> reportUser(
    String uid,
    String reason, {
    String? details,
  }) async {
    reportCalls.add((uid: uid, reason: reason, details: details));
    return 'rep_1';
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('PhotoUrlHelper.sanitize', () {
    test('accepts valid https googleusercontent URLs', () {
      expect(
        PhotoUrlHelper.sanitize(
            'https://lh3.googleusercontent.com/a/ABC=s128-c'),
        'https://lh3.googleusercontent.com/a/ABC=s128-c',
      );
      expect(
        PhotoUrlHelper.sanitize('https://googleusercontent.com/a/ABC'),
        'https://googleusercontent.com/a/ABC',
      );
    });

    test('rejects non-https, wrong host, userinfo, port, and >512 chars', () {
      expect(
        PhotoUrlHelper.sanitize('http://lh3.googleusercontent.com/a/ABC'),
        isNull,
      );
      expect(
        PhotoUrlHelper.sanitize('https://evil.com/lh3.googleusercontent.com/a'),
        isNull,
      );
      expect(
        PhotoUrlHelper.sanitize('https://notgoogleusercontent.com/a'),
        isNull,
      );
      expect(
        PhotoUrlHelper.sanitize(
            'https://user@lh3.googleusercontent.com/a/ABC'),
        isNull,
      );
      expect(
        PhotoUrlHelper.sanitize(
            'https://lh3.googleusercontent.com:8443/a/ABC'),
        isNull,
      );
      expect(
        PhotoUrlHelper.sanitize(
            'https://lh3.googleusercontent.com/${'a' * 500}'),
        isNull,
      );
      expect(PhotoUrlHelper.sanitize(''), isNull);
      expect(PhotoUrlHelper.sanitize(null), isNull);
    });

    test('withTargetSize scales =sNNN-c up to 256 and leaves unsuffixed URLs unchanged',
        () {
      const base = 'https://lh3.googleusercontent.com/a/ABC=s128-c';
      expect(
        PhotoUrlHelper.withTargetSize(base, displayPx: 80),
        'https://lh3.googleusercontent.com/a/ABC=s128-c',
      );
      expect(
        PhotoUrlHelper.withTargetSize(base, displayPx: 147),
        'https://lh3.googleusercontent.com/a/ABC=s192-c',
      );
      expect(
        PhotoUrlHelper.withTargetSize(base, displayPx: 264),
        'https://lh3.googleusercontent.com/a/ABC=s256-c',
      );
      expect(
        PhotoUrlHelper.withTargetSize(
          'https://lh3.googleusercontent.com/a/ABC',
          displayPx: 256,
        ),
        'https://lh3.googleusercontent.com/a/ABC',
      );
      expect(
        PhotoUrlHelper.withTargetSize(
          'https://evil.com/a/ABC=s128-c',
          displayPx: 256,
        ),
        isNull,
      );
    });
  });

  group('PlayerAvatar with photoUrl', () {
    testWidgets('renders Image.network with WebP placeholder and error fallback',
        (tester) async {
      const validUrl = 'https://lh3.googleusercontent.com/a/test-photo=s128-c';
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: PlayerAvatar.selfHome(
                name: 'Arif',
                avatarId: 'f2',
                photoUrl: validUrl,
                size: 88,
              ),
            ),
          ),
        ),
      );

      final netImgFinder = find.byWidgetPredicate((w) {
        if (w is! Image) return false;
        var provider = w.image;
        if (provider is ResizeImage) provider = provider.imageProvider;
        return provider is NetworkImage;
      });
      expect(netImgFinder, findsOneWidget);
      final netImg = tester.widget<Image>(netImgFinder);
      final netProvider = netImg.image is ResizeImage
          ? (netImg.image as ResizeImage).imageProvider as NetworkImage
          : netImg.image as NetworkImage;
      expect(netProvider.url,
          'https://lh3.googleusercontent.com/a/test-photo=s256-c');
      expect(netImg.filterQuality, FilterQuality.high);

      // Loading placeholder (frame == null) -> WebP avatarId asset
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => netImg.frameBuilder!(
                ctx,
                const SizedBox(key: Key('loaded_net')),
                null,
                false,
              ),
            ),
          ),
        ),
      );
      final placeholderImg = tester.widget<Image>(find.byType(Image));
      final placeholderProvider = placeholderImg.image is ResizeImage
          ? (placeholderImg.image as ResizeImage).imageProvider as AssetImage
          : placeholderImg.image as AssetImage;
      expect(placeholderProvider.assetName, AvatarIds.assetPath('f2'));

      // Error fallback -> WebP avatarId asset
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (ctx) => netImg.errorBuilder!(
                ctx,
                Exception('network fail'),
                null,
              ),
            ),
          ),
        ),
      );
      final fallbackImg = tester.widget<Image>(find.byType(Image));
      final fallbackProvider = fallbackImg.image is ResizeImage
          ? (fallbackImg.image as ResizeImage).imageProvider as AssetImage
          : fallbackImg.image as AssetImage;
      expect(fallbackProvider.assetName, AvatarIds.assetPath('f2'));
    });

    testWidgets('PlayerAvatar.unknown ignores photo and renders "?"',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: PlayerAvatar.unknown(size: 64),
            ),
          ),
        ),
      );

      expect(find.text(AppStrings.questionMark), findsOneWidget);
      expect(
        find.byWidgetPredicate((w) => w is Image && w.image is NetworkImage),
        findsNothing,
      );
    });

    testWidgets(
        'PlayerCard with 42dp framed and unframed avatars has no overflow on 320dp width',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.screenPaddingHorizontal,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: const [
                  Expanded(
                    child: PlayerCard(
                      name: 'ÇokUzunBirOyuncuTakmaAdı123',
                      score: 99,
                      isActive: true,
                      remainingSeconds: 18,
                      timeProgress: 0.9,
                      avatar: PlayerAvatar.selfMatch(
                        name: 'ÇokUzunBirOyuncuTakmaAdı123',
                        frame: 'classic',
                        avatarId: 'm1',
                        size: AppDimens.avatarMatchCard,
                        includeFramePadding: true,
                      ),
                    ),
                  ),
                  SizedBox(width: AppDimens.space8),
                  Expanded(
                    child: PlayerCard(
                      name: 'DiğerÇokUzunRakipAdı456',
                      score: 88,
                      avatar: PlayerAvatar.opponent(
                        name: 'DiğerÇokUzunRakipAdı456',
                        frame: 'vine',
                        avatarId: 'f3',
                        size: AppDimens.avatarMatchCard,
                        includeFramePadding: true,
                      ),
                    ),
                  ),
                ],
              ),
              ],
            ),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(tester.takeException(), isNull);
      final selfAvatar = tester.widget<PlayerAvatar>(
        find.byWidgetPredicate(
          (w) =>
              w is PlayerAvatar && w.variant == PlayerAvatarVariant.selfMatch,
        ),
      );
      final oppAvatar = tester.widget<PlayerAvatar>(
        find.byWidgetPredicate(
          (w) => w is PlayerAvatar && w.variant == PlayerAvatarVariant.opponent,
        ),
      );
      expect(selfAvatar.size, AppDimens.avatarMatchCard);
      expect(oppAvatar.size, AppDimens.avatarMatchCard);

      final selfAvatarFinder = find.byWidgetPredicate(
        (w) => w is PlayerAvatar && w.variant == PlayerAvatarVariant.selfMatch,
      );
      final oppAvatarFinder = find.byWidgetPredicate(
        (w) => w is PlayerAvatar && w.variant == PlayerAvatarVariant.opponent,
      );
      final selfRect = tester.getRect(selfAvatarFinder);
      final oppRect = tester.getRect(oppAvatarFinder);
      expect(selfRect.width, AppDimens.avatarMatchCard);
      expect(oppRect.width, closeTo(AppDimens.avatarMatchCard * 1.3, 0.01));

      final selfNameRect =
          tester.getRect(find.text('ÇokUzunBirOyuncuTakmaAdı123'));
      final oppNameRect = tester.getRect(find.text('DiğerÇokUzunRakipAdı456'));
      expect(selfNameRect.left - selfRect.right, greaterThanOrEqualTo(6.0));
      expect(oppNameRect.left - oppRect.right, greaterThanOrEqualTo(6.0));

      final cards = tester.widgetList<PlayerCard>(find.byType(PlayerCard)).toList();
      expect(cards.length, 2);
      final cardRect0 = tester.getRect(find.byType(PlayerCard).at(0));
      final cardRect1 = tester.getRect(find.byType(PlayerCard).at(1));
      expect(cardRect0.height, 64.0);
      expect(cardRect1.height, 64.0);

      expect(find.text('18${AppStrings.secondsSuffix}'), findsOneWidget);
      expect(find.text('99'), findsOneWidget);
      expect(find.text('88'), findsOneWidget);
    });
  });

  group('ProfileNotifier photo setting & setAvatar', () {
    test('setUseGooglePhoto optimistic update, rollback on error, and race',
        () async {
      final api = _PhotoProfileApiClient();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_PhotoAuthRepo()),
          profileRepositoryProvider.overrideWithValue(_PhotoProfileRepo()),
          profileApiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      // First call stays pending
      final firstCompleter = Completer<PhotoSettingResult>();
      api.pendingPhotoSettingCompleter = firstCompleter;

      final notifier = container.read(profileProvider.notifier);
      final f1 = notifier.setUseGooglePhoto(false);
      expect(container.read(profileProvider).useGooglePhoto, isFalse);
      expect(container.read(profileProvider).photoUrl, isNull);

      // Second rapid call wins
      final secondCompleter = Completer<PhotoSettingResult>();
      final f2 = notifier.setUseGooglePhoto(true);
      expect(container.read(profileProvider).useGooglePhoto, isTrue);

      api.pendingPhotoSettingCompleter = secondCompleter;
      firstCompleter.complete(const PhotoSettingSuccess(
        useGooglePhoto: false,
        photoNoticeSeen: true,
        photoUrl: null,
      ));
      await f1;

      secondCompleter.complete(const PhotoSettingSuccess(
        useGooglePhoto: true,
        photoNoticeSeen: true,
        photoUrl: 'https://lh3.googleusercontent.com/a/final=s128-c',
      ));
      await f2;

      expect(container.read(profileProvider).useGooglePhoto, isTrue);
      expect(
        container.read(profileProvider).photoUrl,
        'https://lh3.googleusercontent.com/a/final=s128-c',
      );

      // Error rolls back
      api.pendingPhotoSettingCompleter = null;
      api.onPhotoSettingCall = (_, __) => const PhotoSettingError('Hata');
      await notifier.setUseGooglePhoto(false);
      expect(container.read(profileProvider).useGooglePhoto, isTrue);
      expect(
        container.read(profileProvider).photoUrl,
        'https://lh3.googleusercontent.com/a/final=s128-c',
      );
    });

    test('setAvatar turns off useGooglePhoto and clears photoUrl', () async {
      final api = _PhotoProfileApiClient()
        ..nextProfile = const UserProfileModel(
          uid: 'u1',
          nickname: 'Ali',
          coins: 100,
          avatarId: 'm1',
          photoUrl: 'https://lh3.googleusercontent.com/a/ali=s128-c',
          useGooglePhoto: true,
          hasGooglePhoto: true,
        )
        ..nextAvatarResult = const AvatarUpdateSuccess(
          'm3',
          useGooglePhoto: false,
          photoUrl: null,
        );
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(_PhotoAuthRepo()),
          profileRepositoryProvider.overrideWithValue(_PhotoProfileRepo()),
          profileApiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      await container.read(profileProvider.notifier).syncWithServer();
      expect(container.read(profileProvider).useGooglePhoto, isTrue);
      expect(container.read(profileProvider).photoUrl, isNotNull);

      await container.read(profileProvider.notifier).setAvatar('m3');
      expect(container.read(profileProvider).avatarId, 'm3');
      expect(container.read(profileProvider).useGooglePhoto, isFalse);
      expect(container.read(profileProvider).photoUrl, isNull);
    });
  });

  group('Models & MatchHistory', () {
    test('models handle missing and invalid photoUrl safely', () {
      final me = UserProfileModel.fromJson({'uid': 'u1', 'coins': 50});
      expect(me.photoUrl, isNull);
      expect(me.useGooglePhoto, isTrue);
      expect(me.photoBlocked, isFalse);
      expect(me.photoNoticeSeen, isFalse);
      expect(me.hasGooglePhoto, isFalse);

      final pub = PublicProfile.fromJson({
        'uid': 'u2',
        'nickname': 'Veli',
        'photoUrl': 'http://insecure.googleusercontent.com/x',
      });
      expect(pub.photoUrl, isNull);

      final lb = LeaderboardEntry.fromJson({
        'rank': 1,
        'nickname': 'Ayşe',
        'wins': 10,
        'isMe': false,
        'photoUrl': 'https://lh3.googleusercontent.com/a/ayse=s128-c',
      });
      expect(lb.photoUrl, 'https://lh3.googleusercontent.com/a/ayse=s128-c');

      final matched = parseServerMessage(jsonEncode({
        't': 'matched',
        'matchId': 'm1',
        'opponentName': 'Can',
        'opponentPhotoUrl': 'https://lh3.googleusercontent.com/a/can=s128-c',
      })) as MatchedServerMessage;
      expect(
        matched.opponentPhotoUrl,
        'https://lh3.googleusercontent.com/a/can=s128-c',
      );

      final state = OnlineMatchState.fromJson({
        'serverNowMs': 1000,
        'phase': 'roundActive',
        'opponentName': 'Can',
      });
      expect(state.opponentPhotoUrl, isNull);

      final inbox = parseUserInboxServerMessage(jsonEncode({
        't': 'match_request_received',
        'id': 'req1',
        'fromUid': 'u3',
        'fromNickname': 'Ece',
        'fromFrame': 'classic',
        'type': 'friendly',
        'expiresAtMs': 999999,
        'fromPhotoUrl': 'https://lh3.googleusercontent.com/a/ece=s128-c',
      })) as UserInboxRequestReceivedMessage;
      expect(
        inbox.fromPhotoUrl,
        'https://lh3.googleusercontent.com/a/ece=s128-c',
      );
    });

    test('MatchHistoryEntry never persists photoUrl', () async {
      final repo = LocalMatchHistoryRepository();
      await repo.add(
        MatchHistoryEntry(
          id: 'h1',
          matchId: 'm_hist_1',
          opponentName: 'Rakip',
          finishedAtMs: 123456,
          myScore: 5,
          opponentScore: 3,
          result: MatchResult.win,
          endType: MatchEndType.normal,
          endReason: MatchEndReason.normal,
          roundRecords: const [],
          roundQuestionTexts: const [],
          opponentAvatarId: 'f4',
        ),
      );
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('kelimego_match_history') ?? '';
      expect(raw, isNotEmpty);
      expect(raw.contains('photoUrl'), isFalse);
      expect(raw.contains('opponentPhotoUrl'), isFalse);
    });
  });

  group('ProfileScreen more menu & AvatarPickerBottomSheet', () {
    testWidgets(
        'more menu visibility for Google photo, guest, photo-less, and photoBlocked + old switch removed',
        (tester) async {
      Future<void> pumpProfile(
        ProfileState state,
        bool isGuest, {
        _PhotoProfileApiClient? api,
        FeedbackService? feedback,
      }) async {
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              authRepositoryProvider
                  .overrideWithValue(_PhotoAuthRepo(guest: isGuest)),
              authNotifierProvider.overrideWith(
                () => _PhotoAuthNotifier(isGoogleLinked: !isGuest),
              ),
              if (api != null) profileApiClientProvider.overrideWithValue(api),
              if (feedback != null)
                feedbackServiceProvider.overrideWithValue(feedback),
              profileProvider.overrideWith(() => _FixedProfileNotifier(state)),
            ],
            child: const MaterialApp(home: ProfileScreen()),
          ),
        );
        await tester.pump();
      }

      // 1. Account with Google photo: old switch & old blocked button not on body; menu shows both
      final api = _PhotoProfileApiClient();
      final feedback = _RecordingToggleFeedbackService();
      await pumpProfile(
        const ProfileState(
          nickname: 'Ali',
          isLoaded: true,
          isGuest: false,
          hasGooglePhoto: true,
          useGooglePhoto: true,
        ),
        false,
        api: api,
        feedback: feedback,
      );
      expect(find.byKey(const Key('profile_google_photo_card')), findsNothing);
      expect(find.byKey(const Key('profile_use_google_photo_switch')),
          findsNothing);
      expect(find.text(AppStrings.blockedUsersTitle), findsNothing);

      await tester.tap(find.bySemanticsLabel(AppStrings.more));
      await tester.pumpAndSettle();
      feedback.events.clear();

      expect(find.byKey(const Key('profile_menu_google_photo')), findsOneWidget);
      expect(
          find.byKey(const Key('profile_menu_blocked_users')), findsOneWidget);

      final checkboxFinder =
          find.byKey(const Key('profile_menu_google_photo_checkbox'));
      expect(tester.getSize(checkboxFinder), equals(const Size(44, 44)));

      // Tapping the row text does NOT toggle and keeps menu open
      await tester.tap(find.text(AppStrings.useGooglePhotoLabel));
      await tester.pumpAndSettle();
      expect(api.photoSettingCalls, isEmpty);
      expect(feedback.events, isEmpty);
      expect(find.byKey(const Key('profile_menu_google_photo')), findsOneWidget);
      expect(tester.widget<GameCheckbox>(checkboxFinder).value, isTrue);

      // Tapping the checkbox toggles optimistically, plays toggle sound ONCE, and keeps menu OPEN
      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();
      expect(api.photoSettingCalls.any((c) => c.enabled == false), isTrue);
      expect(feedback.events, equals([GameSoundEvent.toggle]));
      expect(find.byKey(const Key('profile_menu_google_photo')), findsOneWidget);
      expect(tester.widget<GameCheckbox>(checkboxFinder).value, isFalse);

      // Tapping checkbox again toggles back on, plays toggle sound ONCE more, and keeps menu OPEN
      await tester.tap(checkboxFinder);
      await tester.pumpAndSettle();
      expect(api.photoSettingCalls.any((c) => c.enabled == true), isTrue);
      expect(
        feedback.events,
        equals([GameSoundEvent.toggle, GameSoundEvent.toggle]),
      );
      expect(find.byKey(const Key('profile_menu_google_photo')), findsOneWidget);
      expect(tester.widget<GameCheckbox>(checkboxFinder).value, isTrue);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // 2. Guest -> only Engellenenler in menu
      await pumpProfile(
        const ProfileState(
          nickname: 'Misafir',
          isLoaded: true,
          isGuest: true,
          hasGooglePhoto: true,
        ),
        true,
      );
      await tester.tap(find.bySemanticsLabel(AppStrings.more));
      await tester.pumpAndSettle();
      feedback.events.clear();
      expect(find.byKey(const Key('profile_menu_google_photo')), findsNothing);
      expect(
          find.byKey(const Key('profile_menu_blocked_users')), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // 3. Google account without photo -> only Engellenenler in menu
      await pumpProfile(
        const ProfileState(
          nickname: 'Veli',
          isLoaded: true,
          isGuest: false,
          hasGooglePhoto: false,
        ),
        false,
      );
      await tester.tap(find.bySemanticsLabel(AppStrings.more));
      await tester.pumpAndSettle();
      feedback.events.clear();
      expect(find.byKey(const Key('profile_menu_google_photo')), findsNothing);
      expect(
          find.byKey(const Key('profile_menu_blocked_users')), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // 4. photoBlocked -> disabled + notice
      final blockedApi = _PhotoProfileApiClient();
      await pumpProfile(
        const ProfileState(
          nickname: 'Ali',
          isLoaded: true,
          isGuest: false,
          hasGooglePhoto: true,
          photoBlocked: true,
        ),
        false,
        api: blockedApi,
      );
      await tester.tap(find.bySemanticsLabel(AppStrings.more));
      await tester.pumpAndSettle();
      feedback.events.clear();
      final checkboxWidget = tester.widget<GameCheckbox>(
        find.byKey(const Key('profile_menu_google_photo_checkbox')),
      );
      expect(checkboxWidget.onChanged, isNull);
      expect(find.text(AppStrings.photoBlockedNotice), findsOneWidget);
      await tester
          .tap(find.byKey(const Key('profile_menu_google_photo_checkbox')));
      await tester.pumpAndSettle();
      expect(blockedApi.photoSettingCalls, isEmpty);

      // 5. Tapping Engellenenler navigates to BlockedUsersScreen
      await tester.tap(find.byKey(const Key('profile_menu_blocked_users')));
      await tester.pumpAndSettle();
      expect(find.byType(BlockedUsersScreen), findsOneWidget);
    });

    testWidgets(
        'AvatarPickerBottomSheet has no highlight and triggers onSelect when photo is active',
        (tester) async {
      String? picked;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AvatarPickerBottomSheet(
              selectedAvatarId: 'm1',
              isPhotoActive: true,
              onSelect: (id) => picked = id,
            ),
          ),
        ),
      );

      // No cell has Semantics(selected: true)
      final selectedSemantics = find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.selected == true,
      );
      expect(selectedSemantics, findsNothing);

      // Tapping stored 'm1' still triggers onSelect
      await tester.tap(find.byKey(const Key('avatar_option_m1')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(picked, 'm1');
    });
  });

  group('HomeScreen photo notice dialog & PublicProfile report menu', () {
    testWidgets('HomeScreen shows notice once and handles GotIt / Disable',
        (tester) async {
      final api = _PhotoProfileApiClient();
      final state = const ProfileState(
        nickname: 'Ali',
        isLoaded: true,
        isGuest: false,
        hasGooglePhoto: true,
        useGooglePhoto: true,
        photoBlocked: false,
        photoNoticeSeen: false,
        photoUrl: 'https://lh3.googleusercontent.com/a/ali=s128-c',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_PhotoAuthRepo()),
            profileRepositoryProvider.overrideWithValue(_PhotoProfileRepo()),
            profileApiClientProvider.overrideWithValue(api),
            networkStatusProvider.overrideWith(_ConnectedNetworkNotifier.new),
            profileProvider.overrideWith(() => _FixedProfileNotifier(state)),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('google_photo_notice_dialog')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('google_photo_notice_got_it')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('google_photo_notice_dialog')),
        findsNothing,
      );
      expect(
        api.photoSettingCalls.any((c) => c.noticeSeen == true && c.enabled == null),
        isTrue,
      );
    });

    testWidgets('HomeScreen does not show photo notice for guests',
        (tester) async {
      final state = const ProfileState(
        nickname: 'Misafir',
        isLoaded: true,
        isGuest: true,
        hasGooglePhoto: true,
        useGooglePhoto: true,
        photoBlocked: false,
        photoNoticeSeen: false,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider
                .overrideWithValue(_PhotoAuthRepo(guest: true)),
            networkStatusProvider.overrideWith(_ConnectedNetworkNotifier.new),
            profileProvider.overrideWith(() => _FixedProfileNotifier(state)),
          ],
          child: const MaterialApp(home: HomeScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('google_photo_notice_dialog')), findsNothing);
    });

    testWidgets('PublicProfileScreen submits profile_photo report reason',
        (tester) async {
      final fakeService = _FakePublicProfileService();
      const targetProfile = PublicProfile(
        uid: 'u_target',
        nickname: 'RakipOyuncu',
        equippedFrame: 'classic',
        avatarId: 'm2',
        photoUrl: 'https://lh3.googleusercontent.com/a/rakip=s128-c',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider
                .overrideWithValue(_PhotoAuthRepo(uid: 'u_me')),
            networkStatusProvider.overrideWith(_ConnectedNetworkNotifier.new),
            publicProfileServiceProvider.overrideWithValue(fakeService),
            publicProfileProvider('u_target')
                .overrideWith((ref) async => targetProfile),
          ],
          child: const MaterialApp(
            home: PublicProfileScreen(uid: 'u_target'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('public_profile_more_button')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('public_profile_report_action')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('report_reason_profile_photo')));
      await tester.pumpAndSettle();

      expect(fakeService.reportCalls.length, 1);
      expect(fakeService.reportCalls.first.uid, 'u_target');
      expect(fakeService.reportCalls.first.reason, 'profile_photo');
    });
  });
}

class _RecordingToggleFeedbackService implements FeedbackService {
  final List<GameSoundEvent> events = [];

  @override
  Future<void> play(
    GameSoundEvent event, {
    HapticPattern? hapticOverride,
  }) async {
    events.add(event);
  }

  @override
  Future<void> playHapticOnly(GameSoundEvent event) async {}

  @override
  Future<void> preload() async {}

  @override
  void dispose() {}
}
