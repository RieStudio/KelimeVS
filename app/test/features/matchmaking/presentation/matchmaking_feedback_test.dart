import 'dart:async';
import 'dart:math' as math;

import 'package:app/core/audio/feedback_provider.dart';
import 'package:app/core/audio/feedback_service.dart';
import 'package:app/core/audio/sound_haptic_settings.dart';
import 'package:app/core/theme/app_dimens.dart';
import 'package:app/features/game/application/match_controller.dart';
import 'package:app/features/game/application/match_providers.dart';
import 'package:app/features/game/application/match_ui_state.dart';
import 'package:app/features/game/data/question_repository.dart';
import 'package:app/features/game/domain/models.dart';
import 'package:app/features/matchmaking/presentation/matchmaking_screen.dart';
import 'package:app/features/online/application/online_match_session.dart';
import 'package:app/features/online/data/matchmaking_client.dart';
import 'package:app/features/online/data/online_match_client.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _RecordingFeedbackService implements FeedbackService {
  final List<GameSoundEvent> events = [];

  @override
  Future<void> play(GameSoundEvent event, {HapticPattern? hapticOverride}) async {
    events.add(event);
  }

  @override
  Future<void> playHapticOnly(GameSoundEvent event) async {}

  @override
  Future<void> preload() async {}

  @override
  void dispose() {}
}

class _FakeSoundPoolPlayer implements SoundPoolPlayer {
  final List<String> playedAssets = [];

  @override
  bool isAssetPreloaded(String assetPath) => true;

  @override
  Future<void> playAsset(
    String assetPath, {
    double volume = 1.0,
    int releaseDelayMs = 1200,
  }) async {
    playedAssets.add(assetPath);
  }

  @override
  Future<void> preloadAsset(String assetPath) async {}

  @override
  Future<void> dispose() async {}
}

class _FakeHapticDriver implements HapticDriver {
  @override
  Future<void> trigger(HapticPattern pattern) async {}
}

class _FakeLifecycleChecker implements AppLifecycleChecker {
  @override
  bool get isForeground => true;

  @override
  void dispose() {}
}

class _FakeMatchmakingClient extends MatchmakingClient {
  final StreamController<MatchmakingEvent> _controller =
      StreamController<MatchmakingEvent>.broadcast(sync: true);

  @override
  Stream<MatchmakingEvent> get events => _controller.stream;

  @override
  Future<void> start(String name) async {
    _controller.add(const MatchmakingConnecting());
  }

  @override
  Future<void> cancel() async {}

  @override
  Future<void> dispose() async {
    await _controller.close();
  }

  void emit(MatchmakingEvent event) => _controller.add(event);
}

class _FakeQuestionRepository implements QuestionRepository {
  @override
  Future<List<Question>> loadAll() async => const [
        Question(
          id: 'q1',
          categoryId: 'c1',
          text: 'Meyve',
          answers: [Answer(id: 'elma', display: 'Elma', aliases: ['elma'])],
        ),
      ];
}

class _FakeMatchController extends MatchController {
  @override
  MatchUiState build() => const MatchUiState();

  @override
  Future<void> startMatch({
    String? matchId,
    String? ticketId,
    List<Question>? questions,
    String? opponentName,
    String? initialTurnPlayerId,
    dynamic botConfig,
    String? preselectedQuestionId,
    List<String>? questionOrder,
  }) async {}
}

class _FakeOnlineMatchSession extends OnlineMatchSession {
  @override
  MatchUiState build() => const MatchUiState();

  @override
  Future<void> startOnlineMatch({
    required String matchId,
    required String opponentName,
    String? opponentUid,
    String opponentFrame = 'classic',
    String opponentAvatarId = 'default',
    String? opponentPhotoUrl,
    bool isFriendly = false,
    OnlineMatchClient? client,
  }) async {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Matchmaking opponentFound Ses Geri Bildirimi', () {
    testWidgets('(a) online rakip bulunduğunda bir kez çalar, tekrarlamaz',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final feedback = _RecordingFeedbackService();
      final client = _FakeMatchmakingClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            feedbackServiceProvider.overrideWithValue(feedback),
            onlineMatchmakingEnabledProvider.overrideWithValue(true),
            matchmakingClientFactoryProvider.overrideWithValue(() => client),
            questionRepositoryProvider
                .overrideWithValue(_FakeQuestionRepository()),
            onlineMatchSessionProvider
                .overrideWith(_FakeOnlineMatchSession.new),
          ],
          child: const MaterialApp(
            home: MatchmakingScreen(
              initialOpponentName: 'Rakip',
              forceBotFallback: false,
            ),
          ),
        ),
      );

      await tester.pump();
      expect(feedback.events, isEmpty);

      // Online eşleşme bulunduğunu bildir
      client.emit(
        const MatchmakingMatched(
          matchId: 'm-123',
          opponentName: 'RakipCan',
        ),
      );
      await tester.pump(
        const Duration(
          milliseconds: AppDimens.matchmakingMinSearchDurationMs + 50,
        ),
      );
      expect(feedback.events, [GameSoundEvent.opponentFound]);

      // Tekrar matched veya rebuild geldiğinde ikinci kez çalmamalı
      client.emit(
        const MatchmakingMatched(
          matchId: 'm-123',
          opponentName: 'RakipCan',
        ),
      );
      await tester.pump(const Duration(milliseconds: 200));
      expect(feedback.events, [GameSoundEvent.opponentFound]);

      // Timer'ları temizle
      await tester.pump(AppDimens.matchmakingRevealDuration);
      await tester.pump();
    });

    testWidgets('(b) solo akışta rakip bulunduğunda bir kez çalar',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final feedback = _RecordingFeedbackService();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            feedbackServiceProvider.overrideWithValue(feedback),
            onlineMatchmakingEnabledProvider.overrideWithValue(false),
            questionRepositoryProvider
                .overrideWithValue(_FakeQuestionRepository()),
            matchControllerProvider.overrideWith(_FakeMatchController.new),
          ],
          child: MaterialApp(
            home: MatchmakingScreen(
              initialOpponentName: 'SoloRakip',
              forceBotFallback: true,
              random: math.Random(1),
            ),
          ),
        ),
      );

      // Solo minimum arama süresi dolunca reveal başlar
      await tester.pump(
        const Duration(
          milliseconds: AppDimens.matchmakingMinSearchDurationMs + 50,
        ),
      );
      expect(feedback.events, [GameSoundEvent.opponentFound]);

      await tester.pump(AppDimens.matchmakingRevealDuration);
      await tester.pump();
    });

    testWidgets('(c) ses kapalıyken opponentFound sesi çalmaz', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final fakeSound = _FakeSoundPoolPlayer();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            feedbackServiceProvider.overrideWith((ref) {
              final service = AudioHapticFeedbackService(
                readSettings: () => const SoundHapticSettings(
                  soundEnabled: false,
                  hapticsEnabled: true,
                ),
                soundPlayer: fakeSound,
                hapticDriver: _FakeHapticDriver(),
                lifecycleChecker: _FakeLifecycleChecker(),
                preloadStepDelay: Duration.zero,
              );
              ref.onDispose(service.dispose);
              return service;
            }),
            onlineMatchmakingEnabledProvider.overrideWithValue(false),
            questionRepositoryProvider
                .overrideWithValue(_FakeQuestionRepository()),
            matchControllerProvider.overrideWith(_FakeMatchController.new),
          ],
          child: MaterialApp(
            home: MatchmakingScreen(
              initialOpponentName: 'SoloRakip',
              forceBotFallback: true,
              random: math.Random(1),
            ),
          ),
        ),
      );

      await tester.pump(
        const Duration(
          milliseconds: AppDimens.matchmakingMinSearchDurationMs + 50,
        ),
      );
      expect(fakeSound.playedAssets, isEmpty);

      await tester.pump(AppDimens.matchmakingRevealDuration);
      await tester.pump();
    });
  });
}
