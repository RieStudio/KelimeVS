import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:app/core/audio/feedback_provider.dart';
import 'package:app/core/audio/feedback_service.dart';
import 'package:app/core/network/network_status_provider.dart';
import 'package:app/core/utils/avatar_ids.dart';
import 'package:app/core/widgets/match_card.dart';
import 'package:app/core/widgets/player_avatar.dart';
import 'package:app/features/friend_match/presentation/friend_reveal_screen.dart';
import 'package:app/features/game/application/match_providers.dart';
import 'package:app/features/game/data/local_match_history_repository.dart';
import 'package:app/features/game/domain/history/match_history_entry.dart';
import 'package:app/features/game/presentation/match_screen.dart';
import 'package:app/features/match_detail/presentation/match_detail_screen.dart';
import 'package:app/features/online/data/online_match_client.dart';
import 'package:app/features/online/domain/models/online_match_state.dart';
import 'package:app/features/online/domain/models/online_messages.dart';
import 'package:app/features/profile/application/profile_notifier.dart';

class _NoopFeedbackService implements FeedbackService {
  @override
  Future<void> play(GameSoundEvent event, {HapticPattern? hapticOverride}) async {}
  @override
  Future<void> playHapticOnly(GameSoundEvent event) async {}
  @override
  Future<void> preload() async {}
  @override
  void dispose() {}
}

class _FixedProfileNotifier extends ProfileNotifier {
  final ProfileState initial;
  _FixedProfileNotifier(this.initial);

  @override
  ProfileState build() => initial;
}

class _FakeOnlineMatchClient implements OnlineMatchClient {
  final StreamController<OnlineMatchEvent> _ctrl =
      StreamController<OnlineMatchEvent>.broadcast();

  @override
  Stream<OnlineMatchEvent> get events => _ctrl.stream;

  void emit(OnlineMatchEvent event) {
    if (!_ctrl.isClosed) _ctrl.add(event);
  }

  @override
  Future<void> connect(String matchId) async {
    emit(const OnlineMatchConnected());
  }

  @override
  Future<void> sync() async {}

  @override
  Future<void> close() async {
    await _ctrl.close();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  const validHostPhoto = 'https://lh3.googleusercontent.com/a/host-pic=s128-c';
  const validGuestPhoto = 'https://lh3.googleusercontent.com/a/guest-pic=s128-c';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('PlayerAvatar fotoğraf ve yedek davranışı', () {
    testWidgets('geçerli photoUrl varsa Image.network çizer', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PlayerAvatar.opponent(
              name: 'Zeynep',
              avatarId: 'f2',
              photoUrl: validGuestPhoto,
              size: 48,
            ),
          ),
        ),
      );

      final img = tester.widget<Image>(find.byType(Image).first);
      expect(img.image, isA<ResizeImage>());
      final resize = img.image as ResizeImage;
      expect(resize.imageProvider, isA<NetworkImage>());
    });

    testWidgets('photoUrl null ise asset avatar çizer', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PlayerAvatar.opponent(
              name: 'Zeynep',
              avatarId: 'f2',
              photoUrl: null,
              size: 48,
            ),
          ),
        ),
      );

      final img = tester.widget<Image>(find.byType(Image).first);
      expect(img.image, isA<ResizeImage>());
      final resize = img.image as ResizeImage;
      expect(resize.imageProvider, isA<AssetImage>());
      expect(
        (resize.imageProvider as AssetImage).assetName,
        AvatarIds.assetPath('f2'),
      );
    });

    testWidgets('fotoğraf yükleme hatasında errorBuilder asset avatara düşer',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: PlayerAvatar.opponent(
              name: 'Zeynep',
              avatarId: 'f2',
              photoUrl: validGuestPhoto,
              size: 48,
            ),
          ),
        ),
      );

      final img = tester.widget<Image>(find.byType(Image).first);
      expect(img.errorBuilder, isNotNull);

      final ctx = tester.element(find.byType(PlayerAvatar));
      final fallback = img.errorBuilder!(ctx, Exception('404'), null);
      expect(fallback, isA<Image>());
      final fallbackImg = fallback as Image;
      expect(fallbackImg.image, isA<ResizeImage>());
      final resize = fallbackImg.image as ResizeImage;
      expect(resize.imageProvider, isA<AssetImage>());
      expect(
        (resize.imageProvider as AssetImage).assetName,
        AvatarIds.assetPath('f2'),
      );
    });
  });

  group('Maç geçmişi, MatchCard ve MatchDetailScreen opponentPhotoUrl', () {
    test('LocalMatchHistoryRepository opponentPhotoUrl alanını korur',
        () async {
      final prefs = await SharedPreferences.getInstance();
      final repo = LocalMatchHistoryRepository(prefs: prefs);

      final entry = MatchHistoryEntry(
        id: 'm_photo_1',
        matchId: 'm_photo_1',
        opponentName: 'Zeynep',
        opponentUid: 'u_zeynep',
        finishedAtMs: 1700000000000,
        myScore: 3,
        opponentScore: 1,
        result: MatchResult.win,
        endType: MatchEndType.normal,
        roundRecords: const [],
        isFriendly: true,
        opponentFrame: 'classic',
        opponentAvatarId: 'f2',
        opponentPhotoUrl: validGuestPhoto,
      );

      await repo.add(entry);
      final loaded = await repo.loadRecent();
      expect(loaded, hasLength(1));
      expect(loaded.first.opponentPhotoUrl, validGuestPhoto);
    });

    testWidgets('MatchCard ve MatchDetailScreen rakip fotoğrafını geçirir',
        (tester) async {
      final entry = MatchHistoryEntry(
        id: 'm_photo_2',
        matchId: 'm_photo_2',
        opponentName: 'Zeynep',
        opponentUid: 'u_zeynep',
        finishedAtMs: 1700000000000,
        myScore: 3,
        opponentScore: 2,
        result: MatchResult.win,
        endType: MatchEndType.normal,
        roundRecords: const [],
        isFriendly: true,
        opponentFrame: 'classic',
        opponentAvatarId: 'f2',
        opponentPhotoUrl: validGuestPhoto,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            feedbackServiceProvider.overrideWithValue(_NoopFeedbackService()),
            profileProvider.overrideWith(
              () => _FixedProfileNotifier(
                const ProfileState(
                  nickname: 'Ben',
                  isLoaded: true,
                  photoUrl: validHostPhoto,
                  useGooglePhoto: true,
                  hasGooglePhoto: true,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: MatchCard(entry: entry, onTap: () {}),
            ),
          ),
        ),
      );

      final cardAvatar =
          tester.widget<PlayerAvatar>(find.byType(PlayerAvatar).first);
      expect(cardAvatar.photoUrl, validGuestPhoto);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            feedbackServiceProvider.overrideWithValue(_NoopFeedbackService()),
            profileProvider.overrideWith(
              () => _FixedProfileNotifier(
                const ProfileState(
                  nickname: 'Ben',
                  isLoaded: true,
                  photoUrl: validHostPhoto,
                  useGooglePhoto: true,
                  hasGooglePhoto: true,
                ),
              ),
            ),
          ],
          child: MaterialApp(
            home: MatchDetailScreen(match: entry),
          ),
        ),
      );
      await tester.pump();

      final avatars = tester
          .widgetList<PlayerAvatar>(find.byType(PlayerAvatar))
          .toList();
      expect(avatars.any((a) => a.photoUrl == validHostPhoto), isTrue);
      expect(avatars.any((a) => a.photoUrl == validGuestPhoto), isTrue);
    });
  });

  group('OnlineMatchSession ve arkadaş maçı ekranları fotoğraf akışı', () {
    test(
        'state veya final opponentPhotoUrl null gelse bile mevcut fotoğraf korunur ve geçmişe kaydedilir',
        () async {
      final client = _FakeOnlineMatchClient();
      final container = ProviderContainer(
        overrides: [
          feedbackServiceProvider.overrideWithValue(_NoopFeedbackService()),
          onlineMatchClientFactoryProvider.overrideWithValue(() => client),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(onlineMatchSessionProvider.notifier);
      await notifier.startOnlineMatch(
        matchId: 'fm_1',
        opponentName: 'Zeynep',
        opponentUid: 'u_zeynep',
        opponentAvatarId: 'f2',
        opponentPhotoUrl: validGuestPhoto,
        isFriendly: true,
        client: client,
      );

      expect(
        container.read(onlineMatchSessionProvider).opponentPhotoUrl,
        validGuestPhoto,
      );

      // Sunucu state mesajı opponentPhotoUrl olmadan gelse bile korunmalı
      client.emit(
        OnlineMatchStateUpdate(
          OnlineMatchState(
            serverNowMs: 1000,
            receivedLocalMs: 1000,
            phase: OnlineMatchPhase.roundActive,
            roundNumber: 1,
            myScore: 0,
            opponentScore: 0,
            question: const OnlineQuestion(id: 'q1', text: 'Meyve?'),
            turnIsMine: true,
            deadlineMs: 21000,
            myHintsLeft: 1,
            attempts: const [],
            opponentName: 'Zeynep',
            opponentFrame: 'classic',
            opponentAvatarId: 'f2',
            opponentPhotoUrl: null,
            opponentConnected: true,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      expect(
        container.read(onlineMatchSessionProvider).opponentPhotoUrl,
        validGuestPhoto,
      );

      // Final mesajı opponentPhotoUrl olmadan gelse bile geçmişe kaydedilmeli
      client.emit(
        const OnlineMatchFinal(
          FinalServerMessage(
            rounds: [],
            myScore: 3,
            opponentScore: 1,
            winnerIsMe: true,
            endedBy: 'normal',
            opponentName: 'Zeynep',
            opponentUid: 'u_zeynep',
            opponentFrame: 'classic',
            opponentAvatarId: 'f2',
            opponentPhotoUrl: null,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      final finalState = container.read(onlineMatchSessionProvider);
      expect(finalState.opponentPhotoUrl, validGuestPhoto);
      expect(finalState.lastSavedMatch?.opponentPhotoUrl, validGuestPhoto);
    });

    testWidgets(
        'FriendMatchRevealScreen ve MatchScreen arkadaş maçında hem kendi hem rakip fotoğrafını gösterir',
        (tester) async {
      final client = _FakeOnlineMatchClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            feedbackServiceProvider.overrideWithValue(_NoopFeedbackService()),
            networkStatusProvider.overrideWith(
              () => _OnlineNetworkNotifier(),
            ),
            onlineMatchClientFactoryProvider.overrideWithValue(() => client),
            profileProvider.overrideWith(
              () => _FixedProfileNotifier(
                const ProfileState(
                  nickname: 'Ben',
                  isLoaded: true,
                  photoUrl: validHostPhoto,
                  useGooglePhoto: true,
                  hasGooglePhoto: true,
                ),
              ),
            ),
          ],
          child: const MaterialApp(
            home: FriendMatchRevealScreen(
              matchId: 'fm_reveal_1',
              opponentName: 'Zeynep',
              opponentAvatarId: 'f2',
              opponentPhotoUrl: validGuestPhoto,
              opponentUid: 'u_zeynep',
              isFriendly: true,
              revealDuration: Duration(milliseconds: 50),
            ),
          ),
        ),
      );
      await tester.pump();

      final revealAvatars = tester
          .widgetList<PlayerAvatar>(find.byType(PlayerAvatar))
          .toList();
      expect(revealAvatars.any((a) => a.photoUrl == validHostPhoto), isTrue);
      expect(revealAvatars.any((a) => a.photoUrl == validGuestPhoto), isTrue);

      // Reveal süresi dolunca MatchScreen'e geçilir ve fotoğraflar korunur
      await tester.pump(const Duration(milliseconds: 80));
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.byType(MatchScreen), findsOneWidget);
      final matchAvatars = tester
          .widgetList<PlayerAvatar>(find.byType(PlayerAvatar))
          .toList();
      expect(matchAvatars.any((a) => a.photoUrl == validHostPhoto), isTrue);
      expect(matchAvatars.any((a) => a.photoUrl == validGuestPhoto), isTrue);

      await client.close();
    });
  });
}

class _OnlineNetworkNotifier extends NetworkStatusNotifier {
  @override
  NetworkState build() => const NetworkState(
        status: NetworkStatus.online,
      );
}
