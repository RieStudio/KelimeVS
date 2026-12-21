import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:app/core/icons/app_icons.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/strings/app_strings.dart';
import 'package:app/core/widgets/friend_seal_icon.dart';
import 'package:app/features/friend_match/data/friend_match_client.dart';
import 'package:app/features/friend_match/presentation/friend_host_screen.dart';
import 'package:app/features/friend_match/presentation/friend_join_screen.dart';
import 'package:app/features/friends/application/friends_notifier.dart';
import 'package:app/features/friends/application/room_invites_notifier.dart';
import 'package:app/features/friends/domain/friends_models.dart';
import 'package:app/features/friends/presentation/friends_hub_screen.dart';
import 'package:app/features/friends/presentation/friends_notification_overlay.dart';
import 'package:app/features/match_request/application/match_requests_notifier.dart';
import 'package:app/features/match_request/application/presence_controller.dart';
import 'package:app/features/match_request/domain/match_request_models.dart';
import 'package:app/features/match_request/domain/match_request_reducer.dart';
import 'package:app/features/match_request/presentation/global_match_request_overlay.dart';
import 'package:app/features/profile/application/public_profile_provider.dart';
import 'package:app/features/profile/domain/public_profile_model.dart';
import 'package:app/features/profile/presentation/public_profile_screen.dart';

// ---------------------------------------------------------------------------
// Sahte Yardımcılar
// ---------------------------------------------------------------------------

class _FakeFriendMatchClient implements FriendMatchClient {
  final StreamController<FriendMatchEvent> _controller =
      StreamController<FriendMatchEvent>.broadcast();

  String? createdName;
  String? resumedCode;
  String? cancelledCode;

  @override
  Stream<FriendMatchEvent> get events => _controller.stream;

  @override
  Future<void> createRoom({String? name}) async {
    createdName = name;
  }

  @override
  Future<void> resumeRoom(String code) async {
    resumedCode = code;
  }

  @override
  Future<void> joinRoom(String code, {String? name}) async {}

  @override
  Future<void> cancelRoom({String? code}) async {
    cancelledCode = code;
  }

  @override
  Future<void> close() async {}

  void emit(FriendMatchEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }
}

class _FakeFriendsNotifier extends FriendsNotifier {
  final FriendsState initialState;
  final List<String> sentToUids = [];
  final List<String> cancelledIds = [];
  final List<String> acceptedIds = [];
  final List<String> declinedIds = [];
  final List<String> removedUids = [];
  int loadFriendsCallCount = 0;

  FriendsResult<SendFriendRequestOutcome> nextSendResult =
      const FriendsSuccess(SendFriendRequestPending(id: 'req_new'));
  FriendsResult<void> nextCancelResult = const FriendsSuccess(null);
  FriendsResult<Friend> nextAcceptResult = const FriendsSuccess(
    Friend(uid: 'u_target', nickname: 'Zeynep', wins: 3),
  );
  FriendsResult<void> nextDeclineResult = const FriendsSuccess(null);
  FriendsResult<void> nextRemoveResult = const FriendsSuccess(null);

  final StreamController<FriendRequestIn> _fakeLiveController =
      StreamController<FriendRequestIn>.broadcast(sync: true);

  _FakeFriendsNotifier(this.initialState);

  @override
  FriendsState build() {
    ref.onDispose(() {
      _fakeLiveController.close();
    });
    return initialState;
  }

  @override
  Stream<FriendRequestIn> get liveIncomingRequests =>
      _fakeLiveController.stream;

  void emitLiveFriendRequest(FriendRequestIn request) {
    _fakeLiveController.add(request);
  }

  @override
  Future<void> loadFriends({bool force = false, bool silent = false}) async {
    loadFriendsCallCount++;
  }

  @override
  Future<FriendsResult<SendFriendRequestOutcome>> sendRequest({
    String? toUid,
    String? friendCode,
    String? targetNickname,
  }) async {
    if (toUid != null) sentToUids.add(toUid);
    return nextSendResult;
  }

  @override
  Future<FriendsResult<void>> cancelRequest(String requestId) async {
    cancelledIds.add(requestId);
    return nextCancelResult;
  }

  @override
  Future<FriendsResult<Friend>> acceptRequest(String requestId) async {
    acceptedIds.add(requestId);
    return nextAcceptResult;
  }

  @override
  Future<FriendsResult<void>> declineRequest(String requestId) async {
    declinedIds.add(requestId);
    return nextDeclineResult;
  }

  @override
  Future<FriendsResult<void>> removeFriend(String friendUid) async {
    removedUids.add(friendUid);
    if (nextRemoveResult is FriendsSuccess<void>) {
      state = state.copyWith(
        snapshot: state.snapshot.copyWith(
          friends: state.snapshot.friends
              .where((f) => f.uid != friendUid)
              .toList(growable: false),
        ),
      );
    }
    return nextRemoveResult;
  }
}

class _FakeRoomInvitesNotifier extends RoomInvitesNotifier {
  final List<RoomInvite> initialInvites;
  final List<({String toUid, String roomCode})> sentInvites = [];
  RoomInviteResult Function(String toUid, String roomCode)? sendHandler;

  _FakeRoomInvitesNotifier([this.initialInvites = const []]);

  @override
  List<RoomInvite> build() => initialInvites;

  @override
  Future<RoomInviteResult> sendRoomInvite({
    required String toUid,
    required String roomCode,
    Duration? timeout,
  }) async {
    sentInvites.add((toUid: toUid, roomCode: roomCode));
    if (sendHandler != null) {
      return sendHandler!(toUid, roomCode);
    }
    return RoomInviteSent(inviteId: 'inv_$toUid', toUid: toUid);
  }
}

class _FakeOnlineNetworkNotifier extends NetworkStatusNotifier {
  @override
  NetworkState build() => const NetworkState(status: NetworkStatus.online);
}

class _FakeMatchRequestsNotifier extends MatchRequestsNotifier {
  @override
  MatchRequestsState build() => const MatchRequestsState(
        connectionState: UserInboxConnectionState.connected,
      );
}

class _FakePublicProfileService implements PublicProfileService {
  int blockCalls = 0;

  @override
  Future<String> blockUser(String uid) async {
    blockCalls++;
    return 'blocked';
  }

  @override
  Future<void> unblockUser(String uid) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

PublicProfile _sampleProfile({
  String uid = 'u_target',
  String nickname = 'Zeynep',
  FriendshipStatus friendshipStatus = FriendshipStatus.none,
  String? requestId,
  bool isBlocked = false,
}) {
  return PublicProfile(
    uid: uid,
    nickname: nickname,
    isGuest: false,
    equippedFrame: 'classic',
    avatarId: 'm1',
    stats: const PublicProfileStats(played: 10, won: 6, winRate: 60),
    isBlocked: isBlocked,
    friendshipStatus: friendshipStatus,
    requestId: requestId,
  );
}

void main() {
  group('Part 5b (a): FriendHostScreen davet listesi', () {
    testWidgets('misafir ve 0 arkadaşta davet bölümü gizlenir', (tester) async {
      final clientGuest = _FakeFriendMatchClient();
      final guestFriends = _FakeFriendsNotifier(
        const FriendsState(status: FriendsStatus.unavailableGuest),
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            friendsProvider.overrideWith(() => guestFriends),
            roomInvitesProvider.overrideWith(() => _FakeRoomInvitesNotifier()),
          ],
          child: MaterialApp(home: FriendHostScreen(client: clientGuest)),
        ),
      );
      clientGuest.emit(
        FriendMatchRoomCreated(
          code: 'K7M9P2',
          expiresAt: DateTime.now().millisecondsSinceEpoch + 300000,
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('host_invite_friends_section')), findsNothing);
      expect(find.text(AppStrings.friendHostInviteSectionTitle), findsNothing);

      // 0 arkadaşlı kayıtlı kullanıcı
      final clientEmpty = _FakeFriendMatchClient();
      final emptyFriends = _FakeFriendsNotifier(
        const FriendsState(
          status: FriendsStatus.ready,
          snapshot: FriendsSnapshot(friendCode: 'KV-234567', friends: []),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            friendsProvider.overrideWith(() => emptyFriends),
            roomInvitesProvider.overrideWith(() => _FakeRoomInvitesNotifier()),
          ],
          child: MaterialApp(home: FriendHostScreen(client: clientEmpty)),
        ),
      );
      clientEmpty.emit(
        FriendMatchRoomCreated(
          code: 'K7M9P2',
          expiresAt: DateTime.now().millisecondsSinceEpoch + 300000,
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('host_invite_friends_section')), findsNothing);
    });

    testWidgets(
        'en fazla 20 arkadaş gösterilir; Davet et başarıda Davet gitti olur ve tekrar çağrılmaz, hatada geri döner',
        (tester) async {
      final client = _FakeFriendMatchClient();
      final friends = List.generate(
        25,
        (i) => Friend(uid: 'u_$i', nickname: 'Arkadas$i', wins: i),
      );
      final fakeFriends = _FakeFriendsNotifier(
        FriendsState(
          status: FriendsStatus.ready,
          snapshot: FriendsSnapshot(friendCode: 'KV-234567', friends: friends),
        ),
      );
      final fakeInvites = _FakeRoomInvitesNotifier()
        ..sendHandler = (toUid, roomCode) {
          if (toUid == 'u_1') {
            return const RoomInviteFailed(
              code: RoomInviteErrorCode.friendOffline,
              message: AppStrings.roomInviteFriendOfflineError,
            );
          }
          return RoomInviteSent(inviteId: 'inv_$toUid', toUid: toUid);
        };

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            friendsProvider.overrideWith(() => fakeFriends),
            roomInvitesProvider.overrideWith(() => fakeInvites),
          ],
          child: MaterialApp(home: FriendHostScreen(client: client)),
        ),
      );
      client.emit(
        FriendMatchRoomCreated(
          code: 'K7M9P2',
          expiresAt: DateTime.now().millisecondsSinceEpoch + 300000,
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('host_invite_friends_section')), findsOneWidget);
      expect(find.byKey(const Key('host_invite_row_u_0')), findsOneWidget);
      expect(find.byKey(const Key('host_invite_row_u_19')), findsOneWidget);
      expect(find.byKey(const Key('host_invite_row_u_20')), findsNothing);

      // u_0 için başarılı davet
      final btn0 = find.byKey(const Key('host_invite_button_u_0'));
      await tester.ensureVisible(btn0);
      await tester.tap(btn0);
      await tester.pump();

      expect(fakeInvites.sentInvites.length, 1);
      expect(fakeInvites.sentInvites.first.toUid, 'u_0');
      expect(fakeInvites.sentInvites.first.roomCode, 'K7M9P2');
      expect(find.text(AppStrings.friendHostInvitedLabel), findsOneWidget);
      expect(find.text(AppStrings.friendsInviteSentToast), findsOneWidget);

      // Tekrar basınca çağrılmaz
      await tester.tap(btn0);
      await tester.pump();
      expect(fakeInvites.sentInvites.length, 1);

      // u_1 için hata -> mesaj görünür ve buton "Davet et" kalır
      final btn1 = find.byKey(const Key('host_invite_button_u_1'));
      await tester.ensureVisible(btn1);
      await tester.tap(btn1);
      await tester.pump();

      expect(fakeInvites.sentInvites.length, 2);
      expect(find.text(AppStrings.roomInviteFriendOfflineError), findsOneWidget);
      expect(
        find.descendant(
          of: btn1,
          matching: find.text(AppStrings.friendsInviteAction),
        ),
        findsOneWidget,
      );
    });

    testWidgets('autoInviteUid çift davet atmaz ve satırı Davet gitti yapar; iptal çalışır',
        (tester) async {
      final client = _FakeFriendMatchClient();
      final fakeFriends = _FakeFriendsNotifier(
        const FriendsState(
          status: FriendsStatus.ready,
          snapshot: FriendsSnapshot(
            friendCode: 'KV-234567',
            friends: [Friend(uid: 'u_auto', nickname: 'Deniz', wins: 4)],
          ),
        ),
      );
      final fakeInvites = _FakeRoomInvitesNotifier();

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            friendsProvider.overrideWith(() => fakeFriends),
            roomInvitesProvider.overrideWith(() => fakeInvites),
          ],
          child: MaterialApp(
            home: FriendHostScreen(client: client, autoInviteUid: 'u_auto'),
          ),
        ),
      );

      client.emit(
        FriendMatchRoomCreated(
          code: 'BCDFGH',
          expiresAt: DateTime.now().millisecondsSinceEpoch + 300000,
        ),
      );
      await tester.pump();
      await tester.pump();

      expect(fakeInvites.sentInvites.length, 1);
      expect(fakeInvites.sentInvites.first.toUid, 'u_auto');
      expect(find.text(AppStrings.friendHostInvitedLabel), findsOneWidget);

      // Satırdaki butona tekrar dokunulsa bile çift davet yok
      final rowBtn = find.byKey(const Key('host_invite_button_u_auto'));
      await tester.ensureVisible(rowBtn);
      await tester.tap(rowBtn);
      await tester.pump();
      expect(fakeInvites.sentInvites.length, 1);

      // Odayı Kapat iptal eder
      await tester.tap(find.byKey(const Key('friend_host_close_room_button')));
      await tester.pump();
      expect(client.cancelledCode, 'BCDFGH');
    });
  });

  group('Part 5b (b): FriendsNotificationOverlay', () {
    testWidgets(
        'oda daveti banner kuyruğu (en yeni ilk), X ile kapatma ve Katıl ile FriendJoinScreen açma',
        (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final inv1 = RoomInvite(
        inviteId: 'inv_1',
        fromUid: 'u_1',
        nickname: 'Ali',
        roomCode: 'BCDFGH',
        expiresAtMs: now + 60000,
      );
      final inv2 = RoomInvite(
        inviteId: 'inv_2',
        fromUid: 'u_2',
        nickname: 'Veli',
        roomCode: 'JKLMNP',
        expiresAtMs: now + 60000,
      );
      final fakeFriends = _FakeFriendsNotifier(
        const FriendsState(status: FriendsStatus.ready),
      );
      final invitesNotifier = _FakeRoomInvitesNotifier([inv1, inv2]);

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            friendsProvider.overrideWith(() => fakeFriends),
            roomInvitesProvider.overrideWith(() => invitesNotifier),
          ],
          child: MaterialApp(
            navigatorKey: rootNavigatorKey,
            builder: (context, child) => FriendsNotificationOverlay(
              enableCountdownTicker: false,
              friendJoinClientFactoryForTesting: _FakeFriendMatchClient.new,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const Scaffold(body: Text('AnaSayfa')),
          ),
        ),
      );
      await tester.pump();

      // En yeni davet (inv_2, Veli) görünür
      expect(find.byKey(const Key('room_invite_banner_inv_2')), findsOneWidget);
      expect(
        find.text(AppStrings.roomInviteBannerTitle('Veli')),
        findsOneWidget,
      );
      expect(
        find.byKey(const Key('room_invite_banner_progress_bar')),
        findsOneWidget,
      );

      // X ile kapatınca bir önceki (inv_1, Ali) görünür
      await tester.tap(find.byKey(const Key('room_invite_banner_dismiss_button')));
      await tester.pump();

      expect(find.byKey(const Key('room_invite_banner_inv_1')), findsOneWidget);
      expect(
        find.text(AppStrings.roomInviteBannerTitle('Ali')),
        findsOneWidget,
      );

      // Katıl -> davet kapanır ve FriendJoinScreen initialCode + autoSubmit ile açılır
      await tester.tap(find.byKey(const Key('room_invite_banner_join_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byKey(const Key('room_invite_banner_inv_1')), findsNothing);
      final joinScreenFinder = find.byType(FriendJoinScreen);
      expect(joinScreenFinder, findsOneWidget);
      final joinScreen = tester.widget<FriendJoinScreen>(joinScreenFinder);
      expect(joinScreen.initialCode, 'BCDFGH');
      expect(joinScreen.autoSubmit, isTrue);
    });

    testWidgets('presence busy iken davet ve arkadaşlık isteği bannerları bastırılır',
        (tester) async {
      final now = DateTime.now().millisecondsSinceEpoch;
      final inv = RoomInvite(
        inviteId: 'inv_busy',
        fromUid: 'u_1',
        nickname: 'Ali',
        roomCode: 'BCDFGH',
        expiresAtMs: now + 60000,
      );
      final fakeFriends = _FakeFriendsNotifier(
        const FriendsState(status: FriendsStatus.ready),
      );
      final invitesNotifier = _FakeRoomInvitesNotifier([inv]);

      late ProviderContainer container;
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            friendsProvider.overrideWith(() => fakeFriends),
            roomInvitesProvider.overrideWith(() => invitesNotifier),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return MaterialApp(
                navigatorKey: rootNavigatorKey,
                builder: (context, child) => FriendsNotificationOverlay(
                  enableCountdownTicker: false,
                  child: child ?? const SizedBox.shrink(),
                ),
                home: const Scaffold(body: Text('Maç')),
              );
            },
          ),
        ),
      );

      container.read(presenceControllerProvider.notifier).acquireBusy('match');
      await tester.pump();

      // Oda daveti bastırıldı
      expect(find.byKey(const Key('room_invite_banner_inv_busy')), findsNothing);

      // Canlı arkadaşlık isteği de bastırıldı
      fakeFriends.emitLiveFriendRequest(
        const FriendRequestIn(
          id: 'fr_busy',
          fromUid: 'u_9',
          nickname: 'Can',
          createdAtMs: 1000,
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('friend_request_banner_fr_busy')), findsNothing);
    });

    testWidgets(
        'ilk yüklemede istek bannerı çıkmaz; canlı istek bannerı 4 sn sonra kapanır ve dokununca FriendsHubScreen açar',
        (tester) async {
      final fakeFriends = _FakeFriendsNotifier(
        const FriendsState(
          status: FriendsStatus.ready,
          snapshot: FriendsSnapshot(
            incoming: [
              FriendRequestIn(
                id: 'fr_initial',
                fromUid: 'u_0',
                nickname: 'Mert',
                createdAtMs: 1000,
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            friendsProvider.overrideWith(() => fakeFriends),
            roomInvitesProvider.overrideWith(() => _FakeRoomInvitesNotifier()),
          ],
          child: MaterialApp(
            navigatorKey: rootNavigatorKey,
            builder: (context, child) => FriendsNotificationOverlay(
              enableCountdownTicker: false,
              friendJoinClientFactoryForTesting: _FakeFriendMatchClient.new,
              child: child ?? const SizedBox.shrink(),
            ),
            home: const Scaffold(body: Text('AnaSayfa')),
          ),
        ),
      );
      await tester.pump();

      // İlk yüklemede gelen istek olmasına rağmen banner YOK
      expect(
        find.byKey(const Key('friend_request_banner_fr_initial')),
        findsNothing,
      );

      // Canlı olay 1: 4 sn sonra kendiliğinden kapanır
      fakeFriends.emitLiveFriendRequest(
        const FriendRequestIn(
          id: 'fr_live_1',
          fromUid: 'u_1',
          nickname: 'Selin',
          createdAtMs: 2000,
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const Key('friend_request_banner_fr_live_1')),
        findsOneWidget,
      );
      expect(
        find.text(AppStrings.friendRequestBannerTitle('Selin')),
        findsOneWidget,
      );

      await tester.pump(const Duration(seconds: 4));
      expect(
        find.byKey(const Key('friend_request_banner_fr_live_1')),
        findsNothing,
      );

      // Canlı olay 2: dokununca FriendsHubScreen açılır
      fakeFriends.emitLiveFriendRequest(
        const FriendRequestIn(
          id: 'fr_live_2',
          fromUid: 'u_2',
          nickname: 'Ece',
          createdAtMs: 3000,
        ),
      );
      await tester.pump();
      expect(
        find.byKey(const Key('friend_request_banner_fr_live_2')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('friend_request_banner_tap_area')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.byType(FriendsHubScreen), findsOneWidget);
    });
  });

  group('Part 5b (c): PublicProfileScreen arkadaşlık durumları', () {
    Future<void> pumpProfile(
      WidgetTester tester, {
      required PublicProfile profile,
      required _FakeFriendsNotifier fakeFriends,
      _FakePublicProfileService? profileService,
      bool isSelf = false,
    }) async {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [
            networkStatusProvider.overrideWith(_FakeOnlineNetworkNotifier.new),
            matchRequestsProvider.overrideWith(_FakeMatchRequestsNotifier.new),
            friendsProvider.overrideWith(() => fakeFriends),
            publicProfileProvider(profile.uid).overrideWith((ref) async => profile),
            isCurrentUserProvider(profile.uid).overrideWith((ref) => isSelf),
            if (profileService != null)
              publicProfileServiceProvider.overrideWithValue(profileService),
          ],
          child: MaterialApp(home: PublicProfileScreen(uid: profile.uid)),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('none -> Arkadaş Ekle çağırır ve İstek Gönderildi olur; hata mesajı gösterir',
        (tester) async {
      final fakeFriends = _FakeFriendsNotifier(
        const FriendsState(status: FriendsStatus.ready),
      );
      await pumpProfile(
        tester,
        profile: _sampleProfile(friendshipStatus: FriendshipStatus.none),
        fakeFriends: fakeFriends,
      );

      final addBtn = find.byKey(const Key('public_profile_add_friend_button'));
      expect(addBtn, findsOneWidget);
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(fakeFriends.sentToUids, ['u_target']);
      expect(
        find.byKey(const Key('public_profile_request_sent_button')),
        findsOneWidget,
      );

      // Hata durumu
      final fakeErrorFriends = _FakeFriendsNotifier(
        const FriendsState(status: FriendsStatus.ready),
      )..nextSendResult = const FriendsError(
          FriendsFailure(
            code: FriendsErrorCode.requestCooldown,
            message: AppStrings.friendsRequestCooldownError,
          ),
        );
      await pumpProfile(
        tester,
        profile: _sampleProfile(
          uid: 'u_err',
          friendshipStatus: FriendshipStatus.none,
        ),
        fakeFriends: fakeErrorFriends,
      );
      await tester.ensureVisible(addBtn);
      await tester.tap(addBtn);
      await tester.pumpAndSettle();

      expect(find.text(AppStrings.friendsRequestCooldownError), findsOneWidget);
      expect(addBtn, findsOneWidget);
    });

    testWidgets('pendingOut -> onay ile isteği geri çeker', (tester) async {
      final fakeFriends = _FakeFriendsNotifier(
        const FriendsState(status: FriendsStatus.ready),
      );
      await pumpProfile(
        tester,
        profile: _sampleProfile(
          friendshipStatus: FriendshipStatus.pendingOut,
          requestId: 'req_out_1',
        ),
        fakeFriends: fakeFriends,
      );

      final sentBtn = find.byKey(const Key('public_profile_request_sent_button'));
      expect(sentBtn, findsOneWidget);
      await tester.ensureVisible(sentBtn);
      await tester.tap(sentBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('public_profile_withdraw_request_dialog')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('public_profile_withdraw_confirm_button')),
      );
      await tester.pumpAndSettle();

      expect(fakeFriends.cancelledIds, ['req_out_1']);
      expect(
        find.byKey(const Key('public_profile_add_friend_button')),
        findsOneWidget,
      );
    });

    testWidgets('pendingIn -> Kabul Et ve Reddet (X) çalışır', (tester) async {
      final fakeFriendsAccept = _FakeFriendsNotifier(
        const FriendsState(status: FriendsStatus.ready),
      );
      await pumpProfile(
        tester,
        profile: _sampleProfile(
          friendshipStatus: FriendshipStatus.pendingIn,
          requestId: 'req_in_1',
        ),
        fakeFriends: fakeFriendsAccept,
      );

      final acceptBtn =
          find.byKey(const Key('public_profile_accept_friend_button'));
      await tester.ensureVisible(acceptBtn);
      await tester.tap(acceptBtn);
      await tester.pumpAndSettle();

      expect(fakeFriendsAccept.acceptedIds, ['req_in_1']);
      final friendsBadge = find.byKey(const Key('public_profile_friends_badge'));
      expect(friendsBadge, findsOneWidget);
      final sealIconFinder = find.descendant(
        of: friendsBadge,
        matching: find.byType(FriendSealIcon),
      );
      expect(sealIconFinder, findsOneWidget);
      expect(tester.widget<FriendSealIcon>(sealIconFinder).size, 26);
      expect(
        find.descendant(of: friendsBadge, matching: find.byIcon(Icons.check)),
        findsNothing,
      );
      expect(
        find.descendant(of: friendsBadge, matching: find.byType(AppIcon)),
        findsNothing,
      );

      final fakeFriendsDecline = _FakeFriendsNotifier(
        const FriendsState(status: FriendsStatus.ready),
      );
      await pumpProfile(
        tester,
        profile: _sampleProfile(
          uid: 'u_dec',
          friendshipStatus: FriendshipStatus.pendingIn,
          requestId: 'req_in_2',
        ),
        fakeFriends: fakeFriendsDecline,
      );

      final declineBtn =
          find.byKey(const Key('public_profile_decline_friend_button'));
      await tester.ensureVisible(declineBtn);
      await tester.tap(declineBtn);
      await tester.pumpAndSettle();

      expect(fakeFriendsDecline.declinedIds, ['req_in_2']);
      expect(
        find.byKey(const Key('public_profile_add_friend_button')),
        findsOneWidget,
      );
    });

    testWidgets(
        'friends -> Arkadaşsınız rozeti ve üç nokta menüsünde Arkadaşlıktan Çıkar + onay; engellemede loadFriends yenilenir',
        (tester) async {
      final fakeFriends = _FakeFriendsNotifier(
        const FriendsState(
          status: FriendsStatus.ready,
          snapshot: FriendsSnapshot(
            friends: [Friend(uid: 'u_target', nickname: 'Zeynep', wins: 6)],
          ),
        ),
      );
      final profileService = _FakePublicProfileService();
      await pumpProfile(
        tester,
        profile: _sampleProfile(friendshipStatus: FriendshipStatus.friends),
        fakeFriends: fakeFriends,
        profileService: profileService,
      );

      final friendsBadge = find.byKey(const Key('public_profile_friends_badge'));
      expect(friendsBadge, findsOneWidget);
      final sealIconFinder = find.descendant(
        of: friendsBadge,
        matching: find.byType(FriendSealIcon),
      );
      expect(sealIconFinder, findsOneWidget);
      expect(tester.widget<FriendSealIcon>(sealIconFinder).size, 26);
      expect(
        find.descendant(of: friendsBadge, matching: find.byIcon(Icons.check)),
        findsNothing,
      );
      expect(
        find.descendant(of: friendsBadge, matching: find.byType(AppIcon)),
        findsNothing,
      );

      // Üç nokta menüsü -> Arkadaşlıktan Çıkar
      await tester.tap(find.byKey(const Key('public_profile_more_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('public_profile_remove_friend_action')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const Key('public_profile_remove_friend_action')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('public_profile_remove_friend_dialog')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const Key('public_profile_remove_friend_confirm_button')),
      );
      await tester.pumpAndSettle();

      expect(fakeFriends.removedUids, ['u_target']);
      expect(
        find.byKey(const Key('public_profile_add_friend_button')),
        findsOneWidget,
      );

      // Engelleme sonrası loadFriends(force: true) çağrılır
      final blockBtn = find.text(AppStrings.blockAction);
      await tester.ensureVisible(blockBtn);
      await tester.tap(blockBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text(AppStrings.blockConfirm),
        ),
      );
      await tester.pumpAndSettle();

      expect(profileService.blockCalls, 1);
      expect(fakeFriends.loadFriendsCallCount, 1);
      expect(
        find.byKey(const Key('public_profile_add_friend_button')),
        findsNothing,
      );
    });

    testWidgets('unavailable durumunda arkadaşlık alanı görünmez',
        (tester) async {
      final fakeFriends = _FakeFriendsNotifier(
        const FriendsState(status: FriendsStatus.ready),
      );
      await pumpProfile(
        tester,
        profile: _sampleProfile(friendshipStatus: FriendshipStatus.unavailable),
        fakeFriends: fakeFriends,
      );

      expect(
        find.byKey(const Key('public_profile_add_friend_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('public_profile_request_sent_button')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('public_profile_pending_in_actions')),
        findsNothing,
      );
      expect(
        find.byKey(const Key('public_profile_friends_badge')),
        findsNothing,
      );
    });
  });

  group('Part 5b (d): 320 dp ve 390 dp taşma (overflow) kontrolleri', () {
    for (final width in [320.0, 390.0]) {
      testWidgets('FriendHostScreen, Overlay ve PublicProfileScreen $width dp taşmasız',
          (tester) async {
        tester.view.physicalSize = Size(width, 720);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const sampleState = FriendsState(
          status: FriendsStatus.ready,
          snapshot: FriendsSnapshot(
            friendCode: 'KV-234567',
            friends: [
              Friend(
                uid: 'u_long',
                nickname: 'CokUzunBirKullaniciAdi1234',
                wins: 99,
              ),
            ],
          ),
        );
        final client = _FakeFriendMatchClient();

        // 1. FriendHostScreen
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              friendsProvider
                  .overrideWith(() => _FakeFriendsNotifier(sampleState)),
              roomInvitesProvider.overrideWith(() => _FakeRoomInvitesNotifier()),
            ],
            child: MaterialApp(home: FriendHostScreen(client: client)),
          ),
        );
        client.emit(
          FriendMatchRoomCreated(
            code: 'K7M9P2',
            expiresAt: DateTime.now().millisecondsSinceEpoch + 300000,
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        // 2. FriendsNotificationOverlay (RoomInvite)
        final now = DateTime.now().millisecondsSinceEpoch;
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              friendsProvider
                  .overrideWith(() => _FakeFriendsNotifier(sampleState)),
              roomInvitesProvider.overrideWith(
                () => _FakeRoomInvitesNotifier([
                  RoomInvite(
                    inviteId: 'inv_w',
                    fromUid: 'u_long',
                    nickname: 'CokUzunBirKullaniciAdi1234',
                    roomCode: 'K7M9P2',
                    expiresAtMs: now + 60000,
                  ),
                ]),
              ),
            ],
            child: MaterialApp(
              navigatorKey: rootNavigatorKey,
              builder: (context, child) => FriendsNotificationOverlay(
                enableCountdownTicker: false,
                child: child ?? const SizedBox.shrink(),
              ),
              home: const Scaffold(body: SizedBox.shrink()),
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);

        // 3. PublicProfileScreen (pendingIn)
        final profile = _sampleProfile(
          uid: 'u_long',
          nickname: 'CokUzunBirKullaniciAdi1234',
          friendshipStatus: FriendshipStatus.pendingIn,
          requestId: 'req_w',
        );
        await tester.pumpWidget(
          ProviderScope(
            key: UniqueKey(),
            overrides: [
              networkStatusProvider.overrideWith(_FakeOnlineNetworkNotifier.new),
              matchRequestsProvider.overrideWith(_FakeMatchRequestsNotifier.new),
              friendsProvider
                  .overrideWith(() => _FakeFriendsNotifier(sampleState)),
              publicProfileProvider('u_long').overrideWith((ref) async => profile),
              isCurrentUserProvider('u_long').overrideWith((ref) => false),
            ],
            child: const MaterialApp(home: PublicProfileScreen(uid: 'u_long')),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
