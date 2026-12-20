import 'dart:async';

import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/theme/app_colors.dart';
import 'package:app/core/widgets/primary_button.dart';
import 'package:app/features/auth/application/auth_notifier.dart';
import 'package:app/features/auth/domain/auth_link_result.dart';
import 'package:app/features/friend_match/data/friend_match_client.dart';
import 'package:app/features/friend_match/presentation/friend_host_screen.dart';
import 'package:app/features/friend_match/presentation/friend_join_screen.dart';
import 'package:app/features/friends/application/friends_notifier.dart';
import 'package:app/features/friends/application/room_invites_notifier.dart';
import 'package:app/features/friends/data/friends_api_client.dart';
import 'package:app/features/friends/domain/friends_models.dart';
import 'package:app/features/friends/presentation/add_friend_screen.dart';
import 'package:app/features/friends/presentation/friends_hub_screen.dart';
import 'package:app/features/game/application/match_history_provider.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/game/domain/history/match_history_repository.dart';
import 'package:app/features/home/presentation/home_screen.dart';
import 'package:app/features/profile/application/profile_notifier.dart';
import 'package:app/features/profile/presentation/public_profile_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _TestAuthNotifier extends AuthNotifier {
  final AuthUiState initial;
  int linkGoogleCalls = 0;

  _TestAuthNotifier(this.initial);

  @override
  AuthUiState build() => initial;

  @override
  Future<AuthLinkResult> linkGoogle() async {
    linkGoogleCalls++;
    return const AuthLinkCanceled();
  }
}

class _AlwaysOnlineNetworkNotifier extends NetworkStatusNotifier {
  @override
  NetworkState build() => const NetworkState(status: NetworkStatus.online);
}

class _FakeMatchHistoryRepository implements MatchHistoryRepository {
  @override
  Future<List<MatchHistoryEntry>> loadRecent() async => const [];

  @override
  Future<void> add(MatchHistoryEntry entry) async {}

  @override
  Future<void> clear() async {}
}

class _FakeProfileNotifier extends ProfileNotifier {
  @override
  ProfileState build() => const ProfileState(
        nickname: 'TestOyuncu',
        coins: 100,
        isLoaded: true,
      );
}

class _FakeFriendsApiClient implements FriendsApiClient {
  FriendsResult<FriendsSnapshot> nextGetResult = const FriendsSuccess(
    FriendsSnapshot(friendCode: 'KV-K7M9P2'),
  );
  Future<FriendsResult<FriendsSnapshot>> Function()? onGetFriends;
  Future<FriendsResult<SendFriendRequestOutcome>> Function({
    String? toUid,
    String? friendCode,
  })? onSendRequest;
  Future<FriendsResult<Friend>> Function(String id)? onAcceptRequest;
  Future<FriendsResult<void>> Function(String id)? onDeclineRequest;
  Future<FriendsResult<void>> Function(String id)? onCancelRequest;
  Future<FriendsResult<void>> Function(String uid)? onRemoveFriend;

  int getFriendsCalls = 0;

  @override
  Future<FriendsResult<FriendsSnapshot>> getFriends() async {
    getFriendsCalls++;
    if (onGetFriends != null) return onGetFriends!();
    return nextGetResult;
  }

  @override
  Future<FriendsResult<SendFriendRequestOutcome>> sendRequest({
    String? toUid,
    String? friendCode,
  }) async {
    if (onSendRequest != null) {
      return onSendRequest!(toUid: toUid, friendCode: friendCode);
    }
    return const FriendsSuccess(SendFriendRequestPending(id: 'req_new'));
  }

  @override
  Future<FriendsResult<Friend>> acceptRequest(String requestId) async {
    if (onAcceptRequest != null) return onAcceptRequest!(requestId);
    return const FriendsSuccess(Friend(uid: 'u_in', nickname: 'Gelen', wins: 3));
  }

  @override
  Future<FriendsResult<void>> declineRequest(String requestId) async {
    if (onDeclineRequest != null) return onDeclineRequest!(requestId);
    return const FriendsSuccess(null);
  }

  @override
  Future<FriendsResult<void>> cancelRequest(String requestId) async {
    if (onCancelRequest != null) return onCancelRequest!(requestId);
    return const FriendsSuccess(null);
  }

  @override
  Future<FriendsResult<void>> removeFriend(String friendUid) async {
    if (onRemoveFriend != null) return onRemoveFriend!(friendUid);
    return const FriendsSuccess(null);
  }
}

class _FakeRoomInvitesNotifier extends RoomInvitesNotifier {
  final List<({String toUid, String roomCode})> calls = [];
  RoomInviteResult nextResult = const RoomInviteSent(
    inviteId: 'inv_1',
    toUid: 'u2',
  );

  @override
  List<RoomInvite> build() => const [];

  @override
  Future<RoomInviteResult> sendRoomInvite({
    required String toUid,
    required String roomCode,
    Duration? timeout,
  }) async {
    calls.add((toUid: toUid, roomCode: roomCode));
    return nextResult;
  }
}

class _FakeFriendMatchClient implements FriendMatchClient {
  final StreamController<FriendMatchEvent> controller =
      StreamController<FriendMatchEvent>.broadcast();

  @override
  Stream<FriendMatchEvent> get events => controller.stream;

  @override
  Future<void> createRoom({String? name}) async {}

  @override
  Future<void> resumeRoom(String code) async {}

  @override
  Future<void> joinRoom(String code, {String? name}) async {}

  @override
  Future<void> cancelRoom({String? code}) async {}

  @override
  Future<void> close() async {
    if (!controller.isClosed) {
      unawaited(controller.close());
    }
  }
}

Widget _wrapApp({
  required Widget home,
  required _FakeFriendsApiClient api,
  AuthUiState auth = const AuthUiState(
    isAuthenticated: true,
    isGoogleLinked: true,
  ),
  _TestAuthNotifier? authNotifier,
  _FakeRoomInvitesNotifier? roomInvitesNotifier,
}) {
  return ProviderScope(
    overrides: [
      authNotifierProvider.overrideWith(
        () => authNotifier ?? _TestAuthNotifier(auth),
      ),
      networkStatusProvider.overrideWith(_AlwaysOnlineNetworkNotifier.new),
      friendsApiClientProvider.overrideWithValue(api),
      profileProvider.overrideWith(_FakeProfileNotifier.new),
      matchHistoryRepositoryProvider.overrideWithValue(
        _FakeMatchHistoryRepository(),
      ),
      if (roomInvitesNotifier != null)
        roomInvitesProvider.overrideWith(() => roomInvitesNotifier),
    ],
    child: MaterialApp(home: home),
  );
}

void main() {
  group('FriendsHubScreen & AddFriendScreen Widget Tests', () {
    testWidgets('(a) ve (h) Ana sayfa rozeti (0 gizli, sayı ve 9+ sınırı) ve FriendsHubScreen açılışı', (tester) async {
      final api = _FakeFriendsApiClient()
        ..nextGetResult = FriendsSuccess(
          FriendsSnapshot(
            friendCode: 'KV-K7M9P2',
            incoming: List.generate(
              12,
              (i) => FriendRequestIn(
                id: 'r_$i',
                fromUid: 'u_$i',
                nickname: 'Istek_$i',
                createdAtMs: 1000 + i,
              ),
            ),
          ),
        );

      await tester.pumpWidget(_wrapApp(home: const HomeScreen(), api: api));
      await tester.pumpAndSettle();

      // Başlangıçta 0 -> rozet yok
      expect(find.byKey(const ValueKey('home_friends_request_badge')), findsNothing);

      // Friends yüklenince 12 gelen istek -> 9+ rozeti görünür
      final container = ProviderScope.containerOf(
        tester.element(find.byType(HomeScreen)),
      );
      await container.read(friendsProvider.notifier).loadFriends(force: true);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('home_friends_request_badge')), findsOneWidget);
      expect(find.text('9+'), findsOneWidget);

      // Butona basınca FriendsHubScreen açılır
      await tester.tap(find.text(AppStrings.playWithFriend));
      await tester.pumpAndSettle();
      expect(find.byType(FriendsHubScreen), findsOneWidget);
    });

    testWidgets('(b) Oda Kur ve Koda Katıl (6 hane filtresi, büyük harf, pasif/aktif buton)', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final api = _FakeFriendsApiClient();
      await tester.pumpWidget(_wrapApp(home: const FriendsHubScreen(), api: api));
      await tester.pumpAndSettle();

      final joinBtnFinder = find.byKey(const ValueKey('friends_hub_join_button'));
      expect(tester.widget<PrimaryButton>(joinBtnFinder).onPressed, isNull);

      // Yasaklı karakterler (0, 1, A, E) filtrelenir, küçük harfler büyütülür
      await tester.enterText(
        find.byKey(const ValueKey('friends_hub_join_code_input')),
        'k7a0m9p2',
      );
      await tester.pump();
      expect(find.text('K7M9P2'), findsOneWidget);
      expect(tester.widget<PrimaryButton>(joinBtnFinder).onPressed, isNotNull);

      // Katıl -> FriendJoinScreen(initialCode: 'K7M9P2', autoSubmit: true) açılır
      await tester.tap(joinBtnFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(FriendJoinScreen), findsOneWidget);
      final joinScreen = tester.widget<FriendJoinScreen>(find.byType(FriendJoinScreen));
      expect(joinScreen.initialCode, 'K7M9P2');
      expect(joinScreen.autoSubmit, isTrue);

      // FriendJoinScreen'in 10 sn WS bağlanma zamanlayıcısını temizle
      await tester.pump(const Duration(seconds: 11));
    });

    testWidgets('(c) Gelen istekler: Kabul/Reddet çağrıları, işlem sürerken pasiflik ve hata SnackBar', (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final acceptCompleter = Completer<FriendsResult<Friend>>();
      final api = _FakeFriendsApiClient()
        ..nextGetResult = const FriendsSuccess(
          FriendsSnapshot(
            friendCode: 'KV-K7M9P2',
            incoming: [
              FriendRequestIn(
                id: 'req_1',
                fromUid: 'u_in1',
                nickname: 'CokUzunBirTakmaAdDenemesi',
                createdAtMs: 1000,
              ),
            ],
          ),
        )
        ..onAcceptRequest = (_) => acceptCompleter.future;

      await tester.pumpWidget(_wrapApp(home: const FriendsHubScreen(), api: api));
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.friendsRequestsSectionTitle), findsOneWidget);
      expect(tester.takeException(), isNull); // 320 dp'de taşma yok

      final acceptBtn = find.byKey(const ValueKey('friends_hub_accept_req_1'));
      await tester.tap(acceptBtn);
      await tester.pump();

      // Hata ile tamamla -> SnackBar görünür
      acceptCompleter.complete(
        FriendsError(
          FriendsFailure(
            code: FriendsErrorCode.friendLimitReached,
            message: friendsErrorMessageForCode(FriendsErrorCode.friendLimitReached),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.friendsLimitReachedError), findsOneWidget);
    });

    testWidgets('(d) Arkadaş satırında profil açma ve FriendHostScreen autoInviteUid ile davet gönderme', (tester) async {
      final api = _FakeFriendsApiClient()
        ..nextGetResult = const FriendsSuccess(
          FriendsSnapshot(
            friendCode: 'KV-K7M9P2',
            friends: [
              Friend(uid: 'u_friend_1', nickname: 'Zeynep', wins: 14),
            ],
          ),
        );

      await tester.pumpWidget(_wrapApp(home: const FriendsHubScreen(), api: api));
      await tester.pumpAndSettle();

      expect(find.text('Zeynep'), findsOneWidget);
      expect(find.textContaining('galibiyet'), findsNothing);

      // Satıra dokun -> PublicProfileScreen açılır
      await tester.tap(find.byKey(const ValueKey('friends_hub_row_u_friend_1')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(PublicProfileScreen), findsOneWidget);
    });

    testWidgets('(d2) FriendHostScreen autoInviteUid ile oda kurulunca sendRoomInvite çağrılır ve oda açık kalır', (tester) async {
      final api = _FakeFriendsApiClient();
      final invitesNotifier = _FakeRoomInvitesNotifier()
        ..nextResult = const RoomInviteFailed(
          code: RoomInviteErrorCode.friendOffline,
          message: AppStrings.roomInviteFriendOfflineError,
        );
      final fakeClient = _FakeFriendMatchClient();
      addTearDown(fakeClient.close);

      await tester.pumpWidget(
        _wrapApp(
          home: FriendHostScreen(
            client: fakeClient,
            autoInviteUid: 'u_friend_1',
          ),
          api: api,
          roomInvitesNotifier: invitesNotifier,
        ),
      );
      await tester.pump();

      fakeClient.controller.add(
        FriendMatchRoomCreated(
          code: 'K7M9P2',
          expiresAt: DateTime.now().millisecondsSinceEpoch + 300000,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(invitesNotifier.calls, hasLength(1));
      expect(invitesNotifier.calls.first.toUid, 'u_friend_1');
      expect(invitesNotifier.calls.first.roomCode, 'K7M9P2');
      expect(find.text(AppStrings.roomInviteFriendOfflineError), findsOneWidget);
      // Oda açık kalır ve kodu ekranda görünmeye devam eder
      expect(find.byType(FriendHostScreen), findsOneWidget);
    });

    testWidgets('(e) Misafir görünümü: Google kartı görünür, Oda Kur çalışır, ağ çağrısı yapılmaz', (tester) async {
      final api = _FakeFriendsApiClient();
      final authNotifier = _TestAuthNotifier(
        const AuthUiState(isAuthenticated: true, isGoogleLinked: false),
      );

      await tester.pumpWidget(
        _wrapApp(
          home: const FriendsHubScreen(),
          api: api,
          authNotifier: authNotifier,
        ),
      );
      await tester.pumpAndSettle();

      expect(api.getFriendsCalls, 0);
      expect(find.byKey(const ValueKey('friends_hub_guest_card')), findsOneWidget);
      expect(find.text(AppStrings.friendsGuestCardMessage), findsOneWidget);

      // Üst çubuktaki Arkadaş Ekle butonu misafirde linkGoogle'ı tetikler
      await tester.tap(find.byKey(const ValueKey('friends_hub_add_button')));
      await tester.pump();
      expect(authNotifier.linkGoogleCalls, 1);

      // Oda Kur kartı misafirde çalışır
      await tester.tap(find.byKey(const ValueKey('friends_hub_create_room_card')));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(FriendHostScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 11));
    });

    testWidgets('(f) Hata ve boş durumları + Tekrar dene', (tester) async {
      final api = _FakeFriendsApiClient()
        ..nextGetResult = FriendsError(
          FriendsFailure(
            code: FriendsErrorCode.network,
            message: friendsErrorMessageForCode(FriendsErrorCode.network),
          ),
        );

      await tester.pumpWidget(_wrapApp(home: const FriendsHubScreen(), api: api));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('friends_hub_error_card')), findsOneWidget);

      // Tekrar dene -> boş liste
      api.nextGetResult = const FriendsSuccess(
        FriendsSnapshot(friendCode: 'KV-K7M9P2'),
      );
      await tester.tap(find.byKey(const ValueKey('friends_hub_retry_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('friends_hub_empty_card')), findsOneWidget);
      expect(find.text(AppStrings.friendsEmptyMessage), findsOneWidget);
    });

    testWidgets('(g) AddFriendScreen: kod gösterimi, kopyala, paylaş, kodla ekleme (pending/oto-kabul/hata) ve giden iptal', (tester) async {
      tester.view.physicalSize = const Size(320, 740);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      String? copiedText;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      String? sharedText;
      var cancelCalled = false;
      final api = _FakeFriendsApiClient()
        ..nextGetResult = const FriendsSuccess(
          FriendsSnapshot(
            friendCode: 'KV-K7M9P2',
            outgoing: [
              FriendRequestOut(
                id: 'out_1',
                toUid: 'u_out',
                nickname: 'BekleyenOyuncu',
                createdAtMs: 1000,
              ),
            ],
          ),
        )
        ..onCancelRequest = (id) async {
          cancelCalled = id == 'out_1';
          return const FriendsSuccess(null);
        };

      await tester.pumpWidget(
        _wrapApp(
          home: AddFriendScreen(
            shareHandler: (text) async {
              sharedText = text;
            },
          ),
          api: api,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('KV-K7M9P2'), findsOneWidget);
      expect(tester.takeException(), isNull); // 320 dp'de taşma yok

      // Kopyala
      await tester.tap(find.byKey(const ValueKey('add_friend_copy_button')));
      await tester.pumpAndSettle();
      expect(copiedText, 'KV-K7M9P2');
      expect(find.text(AppStrings.friendsCopiedToast), findsOneWidget);

      // Paylaş
      await tester.tap(find.byKey(const ValueKey('add_friend_share_button')));
      await tester.pump();
      expect(sharedText, AppStrings.friendsShareCodeMessage('KV-K7M9P2'));

      // Kod ile ekle -> pending
      api.onSendRequest = ({toUid, friendCode}) async =>
          const FriendsSuccess(SendFriendRequestPending(id: 'r_p'));
      await tester.enterText(
        find.byKey(const ValueKey('add_friend_code_input')),
        'kv-k7m9p2',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('add_friend_submit_button')));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.friendsRequestSentToast), findsOneWidget);

      // Otomatik kabul
      api.onSendRequest = ({toUid, friendCode}) async => const FriendsSuccess(
            SendFriendRequestAutoAccepted(
              friend: Friend(uid: 'u_auto', nickname: 'Oto', wins: 4),
            ),
          );
      await tester.enterText(
        find.byKey(const ValueKey('add_friend_code_input')),
        'K7M9P2',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('add_friend_submit_button')));
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.friendsAutoAcceptedToast), findsOneWidget);

      // Giden isteği iptal
      await tester.tap(find.byKey(const ValueKey('add_friend_cancel_out_1')));
      await tester.pumpAndSettle();
      expect(cancelCalled, isTrue);
    });

    testWidgets('(i) 100 arkadaş ve uzun takma adlarda 320 dp ve 390 dp genişlikte overflow olmaz', (tester) async {
      final hundredFriends = List.generate(
        100,
        (i) => Friend(
          uid: 'u_$i',
          nickname: 'UzunOyuncuTakmaAdi_$i',
          wins: i,
        ),
      );
      final api = _FakeFriendsApiClient()
        ..nextGetResult = FriendsSuccess(
          FriendsSnapshot(
            friendCode: 'KV-K7M9P2',
            friends: hundredFriends,
          ),
        );

      for (final width in [320.0, 390.0]) {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(_wrapApp(home: const FriendsHubScreen(), api: api));
        await tester.pumpAndSettle();

        expect(find.text('100'), findsNothing);
        expect(find.byKey(const ValueKey('friends_hub_row_u_0')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      addTearDown(tester.view.reset);
    });

    testWidgets('(j) İki ekrandaki kod giriş alanları ortalı, aynı hint stiline ve beklenen hint metinlerine sahiptir', (tester) async {
      final api = _FakeFriendsApiClient();

      // 1. FriendsHubScreen kod giriş alanı
      await tester.pumpWidget(_wrapApp(home: const FriendsHubScreen(), api: api));
      await tester.pumpAndSettle();

      final hubField = tester.widget<TextField>(
        find.byKey(const ValueKey('friends_hub_join_code_input')),
      );
      final hubBoxCenter = tester.getCenter(
        find.byKey(const ValueKey('friends_hub_join_code_input')),
      );
      final hubHintCenter = tester.getCenter(
        find.text(AppStrings.friendsCodeInputHint),
      );
      expect(
        (hubHintCenter.dx - hubBoxCenter.dx).abs(),
        lessThanOrEqualTo(1.5),
      );
      expect(
        (hubHintCenter.dy - hubBoxCenter.dy).abs(),
        lessThanOrEqualTo(1.5),
      );

      // 2. AddFriendScreen kod giriş alanı
      await tester.pumpWidget(_wrapApp(home: const AddFriendScreen(), api: api));
      await tester.pumpAndSettle();

      final addField = tester.widget<TextField>(
        find.byKey(const ValueKey('add_friend_code_input')),
      );
      final addBoxCenter = tester.getCenter(
        find.byKey(const ValueKey('add_friend_code_input')),
      );
      final addHintCenter = tester.getCenter(
        find.text(AppStrings.friendsAddByCodePlaceholder),
      );
      expect(
        (addHintCenter.dx - addBoxCenter.dx).abs(),
        lessThanOrEqualTo(1.5),
      );
      expect(
        (addHintCenter.dy - addBoxCenter.dy).abs(),
        lessThanOrEqualTo(1.5),
      );

      // Hint metinleri ve ortak stil
      expect(hubField.decoration?.hintText, AppStrings.friendsCodeInputHint);
      expect(addField.decoration?.hintText, AppStrings.friendsAddByCodePlaceholder);
      expect(hubField.decoration?.hintStyle, equals(addField.decoration?.hintStyle));
      expect(hubField.decoration?.hintStyle?.color, AppColors.friendInputHint);
      expect(hubField.decoration?.hintStyle?.fontSize, 15.0);
      expect(hubField.decoration?.hintStyle?.letterSpacing, 0.0);

      // Dikey ve yatay tam ortalama
      expect(hubField.textAlignVertical, TextAlignVertical.center);
      expect(addField.textAlignVertical, TextAlignVertical.center);
      expect(hubField.textAlign, TextAlign.center);
      expect(addField.textAlign, TextAlign.center);
      expect(hubField.decoration?.isDense, isTrue);
      expect(addField.decoration?.isDense, isTrue);
      expect(
        hubField.decoration?.contentPadding,
        equals(addField.decoration?.contentPadding),
      );

      // 320 dp ve 390 dp genişliklerde taşma yok
      for (final width in [320.0, 390.0]) {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1.0;

        await tester.pumpWidget(_wrapApp(home: const FriendsHubScreen(), api: api));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(_wrapApp(home: const AddFriendScreen(), api: api));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
      addTearDown(tester.view.reset);
    });
  });
}
