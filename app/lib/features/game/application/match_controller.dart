import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/audio/feedback_provider.dart';
import '../../../core/audio/feedback_service.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/utils/bot_avatar_resolver.dart';
import '../../../core/utils/bot_frame_resolver.dart';

import '../data/powerup_api_client.dart';
import '../data/question_repository.dart';
import '../data/solo_match_api_client.dart';
import '../data/solo_match_queue_repository.dart';
import '../domain/attempt_text_sanitizer.dart';
import '../domain/bot/bot_config.dart';
import '../domain/bot/bot_decision.dart';
import '../domain/bot/bot_opponent_names.dart';
import '../domain/bot/bot_player.dart';
import '../domain/bot/bot_profile_generator.dart';
import '../../profile/data/local_bot_block_repository.dart';
import '../domain/match/match_config.dart';
import '../domain/match/match_engine.dart';
import '../domain/match/match_events.dart';
import '../domain/match/match_state.dart';
import '../domain/history/match_history_entry.dart';
import '../domain/models.dart';
import '../domain/text_filter.dart';
import '../../achievements/application/achievement_notification_service.dart';
import '../../match_request/application/match_requests_providers.dart';
import '../../match_request/application/presence_controller.dart';
import '../../profile/application/profile_notifier.dart';
import 'match_feedback_tracker.dart';
import 'match_history_provider.dart';
import 'match_providers.dart';
import 'match_session.dart';
import 'match_ui_state.dart';
import 'solo_match_queue_manager.dart';

abstract interface class GameClock {
  int nowMs();
}

class SystemClock implements GameClock {
  const SystemClock();

  @override
  int nowMs() => DateTime.now().millisecondsSinceEpoch;
}

class StopwatchClock implements GameClock {
  final int _initialEpochMs = DateTime.now().millisecondsSinceEpoch;
  final Stopwatch _stopwatch = Stopwatch()..start();

  @override
  int nowMs() => _initialEpochMs + _stopwatch.elapsedMilliseconds;
}

class MatchController extends Notifier<MatchUiState>
    with WidgetsBindingObserver
    implements MatchSession {
  final GameClock? _injectedClock;
  final math.Random? _injectedRandom;
  final QuestionRepository? _injectedRepo;
  final BotConfig? _injectedBotConfig;
  final MatchConfig? _injectedMatchConfig;
  final TextFilter? _injectedTextFilter;
  final SharedPreferences? _injectedPrefs;
  final String? _injectedSelfNickname;
  final PowerupApiClient? _injectedPowerupApiClient;
  final SoloMatchApiClient? _injectedSoloMatchApiClient;
  final SoloMatchQueueRepository? _injectedSoloMatchQueueRepository;
  final SoloMatchQueueManager? _injectedSoloMatchQueueManager;
  final int Function()? _injectedCoinsProvider;
  final void Function(int coins)? _injectedOnCoinsUpdated;
  final Stream<bool>? _injectedConnectionStream;
  final FeedbackService? _injectedFeedbackService;
  final Duration _disconnectForfeitDuration;
  final int roundTransitionDelayMs;

  MatchController({
    GameClock? clock,
    math.Random? random,
    QuestionRepository? repository,
    BotConfig? botConfig,
    MatchConfig? matchConfig,
    TextFilter? textFilter,
    SharedPreferences? prefs,
    String? selfNickname,
    PowerupApiClient? powerupApiClient,
    SoloMatchApiClient? soloMatchApiClient,
    SoloMatchQueueRepository? soloMatchQueueRepository,
    SoloMatchQueueManager? soloMatchQueueManager,
    int Function()? coinsProvider,
    void Function(int coins)? onCoinsUpdated,
    Stream<bool>? connectionStream,
    FeedbackService? feedbackService,
    Duration disconnectForfeitDuration = const Duration(seconds: 15),
    this.roundTransitionDelayMs = AppDimens.roundTransitionDurationMs,
  })  : _injectedClock = clock,
        _injectedRandom = random,
        _injectedRepo = repository,
        _injectedBotConfig = botConfig,
        _injectedMatchConfig = matchConfig,
        _injectedTextFilter = textFilter,
        _injectedPrefs = prefs,
        _injectedSelfNickname = selfNickname,
        _injectedPowerupApiClient = powerupApiClient,
        _injectedSoloMatchApiClient = soloMatchApiClient,
        _injectedSoloMatchQueueRepository = soloMatchQueueRepository,
        _injectedSoloMatchQueueManager = soloMatchQueueManager,
        _injectedCoinsProvider = coinsProvider,
        _injectedOnCoinsUpdated = onCoinsUpdated,
        _injectedConnectionStream = connectionStream,
        _injectedFeedbackService = feedbackService,
        _disconnectForfeitDuration = disconnectForfeitDuration;

  String _botMatchId = '';
  String? _soloTicketId;
  int _matchStartedAtMs = 0;
  bool _hasSubmittedSoloMatch = false;
  bool _isDisconnectForfeit = false;
  StreamSubscription<bool>? _connectionSubscription;
  Timer? _disconnectForfeitTimer;

  Timer? _tickTimer;
  Timer? _botTimer;
  int? _botDeadlineMs;
  Timer? _transitionTimer;
  int? _transitionDeadlineMs;
  static const int matchFinishDelayMs = 500;
  MatchState? _pendingFinishedMatchState;
  MatchSummary? _pendingSummary;
  List<BotAction> _pendingBotActions = const [];
  int _botActionIndex = 0;
  List<Question> _loadedQuestions = const [];
  List<String>? _questionOrder;
  Question? _pendingNextQuestion;
  bool _isMatchSaved = false;

  bool _isObserverRegistered = false;
  bool _isPaused = false;
  int? _frozenRemainingTurnMs;
  int? _frozenRemainingBotDelayMs;
  int? _frozenRemainingTransitionMs;
  bool _isDisposed = false;
  late final MatchFeedbackTracker _feedbackTracker = MatchFeedbackTracker(
    () => _feedbackService,
  );

  @visibleForTesting
  bool get isObserverRegisteredForTesting => _isObserverRegistered;

  @visibleForTesting
  bool get isPausedForTesting => _isPaused;

  @visibleForTesting
  String get botMatchIdForTesting => _botMatchId;

  @visibleForTesting
  String? get soloTicketIdForTesting => _soloTicketId;

  @visibleForTesting
  Timer? get disconnectForfeitTimerForTesting => _disconnectForfeitTimer;

  @visibleForTesting
  void setConnectionStatusForTesting(bool isConnected) {
    _onConnectionStatusChanged(isConnected);
  }

  @visibleForTesting
  void handleAppLifecycleStateForTesting(AppLifecycleState lifecycleState) {
    didChangeAppLifecycleState(lifecycleState);
  }

  void _registerLifecycleObserver() {
    if (!_isObserverRegistered && !_isDisposed) {
      try {
        WidgetsBinding.instance.addObserver(this);
        _isObserverRegistered = true;
      } catch (_) {
        // Test ortamında WidgetsBinding başlatılmamış olabilir (saf Dart / fakeAsync testleri).
      }
    }
  }

  void _unregisterLifecycleObserver() {
    if (_isObserverRegistered) {
      try {
        WidgetsBinding.instance.removeObserver(this);
      } catch (_) {}
      _isObserverRegistered = false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_isDisposed || !_isObserverRegistered) return;
    final match = this.state.matchState;
    if (match == null || match.phase == MatchPhase.matchFinished) return;

    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden) {
      _pauseMatch();
    } else if (state == AppLifecycleState.resumed) {
      _resumeMatch();
    }
  }

  void _pauseMatch() {
    if (_isPaused || _isDisposed) return;
    final match = state.matchState;
    if (match == null || match.phase == MatchPhase.matchFinished) return;

    final clock = _clock;
    final now = clock.nowMs();

    _isPaused = true;

    // 1. Aktif tur süresini dondur
    if (match.phase == MatchPhase.roundActive) {
      _frozenRemainingTurnMs = math.max(0, match.deadlineMs - now);
    } else {
      _frozenRemainingTurnMs = null;
    }

    // 2. Bot zamanlayıcısını dondur
    if (_botTimer != null && _botDeadlineMs != null) {
      _frozenRemainingBotDelayMs = math.max(0, _botDeadlineMs! - now);
      _botTimer?.cancel();
      _botTimer = null;
    } else {
      _frozenRemainingBotDelayMs = null;
    }

    // 3. Geçiş zamanlayıcısını dondur
    if (_transitionTimer != null && _transitionDeadlineMs != null) {
      _frozenRemainingTransitionMs = math.max(0, _transitionDeadlineMs! - now);
      _transitionTimer?.cancel();
      _transitionTimer = null;
    } else {
      _frozenRemainingTransitionMs = null;
    }

    // 4. Tick timer'ı durdur (arka planda hiçbir şey tetiklenmesin)
    _tickTimer?.cancel();
    _tickTimer = null;

    state = state.copyWith(isPaused: true);
  }

  void _resumeMatch() {
    if (!_isPaused || _isDisposed) return;
    final match = state.matchState;
    if (match == null || match.phase == MatchPhase.matchFinished) {
      _isPaused = false;
      state = state.copyWith(isPaused: false);
      return;
    }

    final clock = _clock;
    final random = _random;
    final now = clock.nowMs();

    MatchState updatedMatch = match;

    // 1. Aktif tur vadesini ötele (kaldığı nominal süreyle devam etsin)
    int remaining = state.remainingMs;
    if (match.phase == MatchPhase.roundActive && _frozenRemainingTurnMs != null) {
      final newDeadlineMs = now + _frozenRemainingTurnMs!;
      updatedMatch = match.copyWith(deadlineMs: newDeadlineMs);
      remaining = _frozenRemainingTurnMs!;
      _frozenRemainingTurnMs = null;
    }

    // 2. Bot zamanlayıcısını yalnızca duraklatılmadan önce aktif idiyse canlandır
    if (_frozenRemainingBotDelayMs != null &&
        updatedMatch.phase == MatchPhase.roundActive &&
        updatedMatch.turnPlayerId == 'bot' &&
        _botActionIndex < _pendingBotActions.length) {
      final botRemaining = _frozenRemainingBotDelayMs!;
      _frozenRemainingBotDelayMs = null;
      _botDeadlineMs = now + botRemaining;
      _botTimer = Timer(Duration(milliseconds: botRemaining), () {
        _executeBotAction(clock, random);
      });
    } else {
      _frozenRemainingBotDelayMs = null;
    }

    // 3. Geçiş zamanlayıcısını yalnızca duraklatılmadan önce aktif idiyse canlandır
    int transitionRemaining = state.roundTransitionRemainingMs;
    if (_frozenRemainingTransitionMs != null) {
      final transRemaining = _frozenRemainingTransitionMs!;
      _frozenRemainingTransitionMs = null;
      _transitionDeadlineMs = now + transRemaining;
      transitionRemaining = transRemaining;

      if (_pendingFinishedMatchState != null) {
        _transitionTimer = Timer(Duration(milliseconds: transRemaining), () {
          _commitFinishedMatch();
        });
      } else if (updatedMatch.phase == MatchPhase.roundEnded) {
        _transitionTimer = Timer(Duration(milliseconds: transRemaining), () {
          _startNextRound(clock, random);
        });
      }
    }

    if (_pendingFinishedMatchState != null) {
      _isPaused = false;
      state = state.copyWith(
        isPaused: false,
        remainingMs: 0,
        roundTransitionRemainingMs: transitionRemaining,
      );
      return;
    }

    _isPaused = false;

    state = state.copyWith(
      isPaused: false,
      matchState: updatedMatch,
      remainingMs: remaining,
      roundTransitionRemainingMs: transitionRemaining,
    );

    // 4. Tick timer'ı yeniden başlat
    _startTickTimer(clock);
  }

  BotConfig? _activeBotConfig;
  int _roundBotSuccessCount = 0;

  @override
  MatchUiState build() {
    ref.onDispose(() {
      dispose();
    });
    return const MatchUiState();
  }

  GameClock get _clock => _injectedClock ?? ref.read(gameClockProvider);
  math.Random get _random => _injectedRandom ?? ref.read(randomProvider);
  QuestionRepository get _repo => _injectedRepo ?? ref.read(questionRepositoryProvider);
  BotConfig get _botConfig {
    if (_injectedBotConfig != null) return _injectedBotConfig;
    final provided = ref.read(botConfigProvider);
    if (provided != const BotConfig()) {
      return provided;
    }
    return _activeBotConfig ?? provided;
  }
  MatchConfig get _matchConfig => _injectedMatchConfig ?? ref.read(matchConfigProvider);
  TextFilter get _textFilter => _injectedTextFilter ?? ref.read(textFilterProvider);
  FeedbackService get _feedbackService =>
      _injectedFeedbackService ?? ref.read(feedbackServiceProvider);
  PowerupApiClient get _powerupApiClient =>
      _injectedPowerupApiClient ?? ref.read(powerupApiClientProvider);
  SoloMatchApiClient get _soloMatchApiClient =>
      _injectedSoloMatchApiClient ?? ref.read(soloMatchApiClientProvider);
  SoloMatchQueueRepository get _soloMatchQueueRepository =>
      _injectedSoloMatchQueueRepository ??
      ref.read(soloMatchQueueRepositoryProvider);
  SoloMatchQueueManager get _soloMatchQueueManager =>
      _injectedSoloMatchQueueManager ?? ref.read(soloMatchQueueManagerProvider);

  int _getCoins() {
    if (_injectedCoinsProvider != null) return _injectedCoinsProvider();
    try {
      return ref.read(profileProvider).coins;
    } catch (_) {
      return 0;
    }
  }

  void _updateCoins(int coins) {
    if (_injectedOnCoinsUpdated != null) {
      _injectedOnCoinsUpdated(coins);
      return;
    }
    try {
      ref.read(profileProvider.notifier).updateCoins(coins);
    } catch (_) {}
  }

  /// Yeni bir botlu maç başlatır.
  Future<void> startMatch({
    String? matchId,
    String? ticketId,
    List<Question>? questions,
    String? opponentName,
    String? initialTurnPlayerId,
    BotConfig? botConfig,
    String? preselectedQuestionId,
    List<String>? questionOrder,
  }) async {
    _cancelAllTimers();
    _feedbackTracker.reset();
    _isMatchSaved = false;
    _hasSubmittedSoloMatch = false;
    _isDisconnectForfeit = false;
    _isPaused = false;
    _frozenRemainingTurnMs = null;
    _frozenRemainingBotDelayMs = null;
    _botDeadlineMs = null;
    _frozenRemainingTransitionMs = null;
    _roundBotSuccessCount = 0;
    _pendingNextQuestion = null;
    _registerLifecycleObserver();

    final random = _random;
    final clock = _clock;
    _matchStartedAtMs = clock.nowMs();

    _botMatchId = matchId ?? generateBotMatchId();
    _soloTicketId = ticketId;
    _startConnectionMonitoring();

    try {
      ref.read(presenceControllerProvider.notifier).acquireBusy('bot_match');
    } catch (_) {}

    final economyPowerups = ref.read(economyConfigProvider).powerups;

    state = state.copyWith(
      connectionStatus: ConnectionStatus.connected,
      isPaused: false,
      isLoading: true,
      errorMessage: null,
      acceptedAnswers: const [],
      roundAttempts: const [],
      lastFeedback: null,
      feedbackCounter: 0,
      isFinalReveal: false,
      roundTransitionRemainingMs: 0,
      roundTransitionTotalMs: roundTransitionDelayMs,
      opponentConnected: true,
      isVoided: false,
      isDisconnectedPermanent: false,
      clearCoinsAwarded: true,
      clearRewardBreakdown: true,
      clearEnergyBreakdown: true,
      unlockedAchievements: const [],
      extraTimeCost: economyPowerups.extraTimeCost,
      extraTimeSeconds: economyPowerups.extraTimeSeconds,
      extraTimeRemainingUses: economyPowerups.extraTimeMaxUses,
      giveAnswerCost: economyPowerups.giveAnswerCost,
      giveAnswerRemainingUses: economyPowerups.giveAnswerMaxUses,
      isUsingPowerup: false,
      powerupErrorNotice: null,
      // Yeni maç başlarken önceki maçtan kalan boardScores kesinlikle temizlenir.
      // Aksi hâlde eski maçın son skoru yeni maçın ilk turunda görünür.
      clearBoardScores: true,
    );

    _feedbackTracker.onRoundStart(roundNumber: 1);

    final List<Question> pool;
    if (questions != null) {
      pool = questions;
    } else {
      try {
        pool = await _repo.loadAll();
      } catch (e) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: 'Sorular yüklenirken hata oluştu: $e',
        );
        return;
      }
    }

    if (pool.isEmpty) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Soru havuzu boş.',
      );
      return;
    }

    _loadedQuestions = pool;

    final String chosenOpponent;
    if (opponentName != null) {
      chosenOpponent = opponentName;
    } else {
      String? selfNickname = _injectedSelfNickname;
      if (selfNickname == null) {
        try {
          selfNickname = ref.read(profileProvider).nickname?.trim();
        } catch (_) {}
      }
      chosenOpponent = BotOpponentNames.pickOpponentName(
        random: random,
        recentNames: _injectedPrefs != null
            ? BotOpponentNames.loadRecentNames(_injectedPrefs)
            : const [],
        blockedNames: _injectedPrefs != null
            ? LocalBotBlockRepository.loadBlockedNamesSync(_injectedPrefs)
            : const [],
        excludeName: selfNickname,
      );
    }

    if (_injectedPrefs != null) {
      unawaited(BotOpponentNames.recordRecentName(chosenOpponent, _injectedPrefs));
    } else {
      SharedPreferences.getInstance().then((prefs) {
        BotOpponentNames.recordRecentName(chosenOpponent, prefs);
      }).catchError((_) {});
    }

    final now = clock.nowMs();

    final firstPlayerIsMe = initialTurnPlayerId != null
        ? (initialTurnPlayerId == 'me')
        : random.nextBool();
    final playerIds = firstPlayerIsMe ? ['me', 'bot'] : ['bot', 'me'];

    List<String>? effectiveQuestionOrder = questionOrder;
    if (preselectedQuestionId != null) {
      final remainingIds = pool
          .map((q) => q.id)
          .where((id) => id != preselectedQuestionId)
          .toList()
        ..shuffle(random);
      effectiveQuestionOrder = [preselectedQuestionId, ...remainingIds];
    }
    _questionOrder = effectiveQuestionOrder;

    final engineResult = MatchEngine.start(
      config: _matchConfig,
      playerIds: playerIds,
      questions: pool,
      random: random,
      nowMs: now,
      questionOrder: effectiveQuestionOrder,
    );

    final providedConfig = _injectedBotConfig ?? ref.read(botConfigProvider);
    if (botConfig != null) {
      _activeBotConfig = botConfig;
    } else if (providedConfig != const BotConfig()) {
      _activeBotConfig = providedConfig;
    } else {
      _activeBotConfig = BotConfig.forPersona(
        BotProfileGenerator.personaForName(chosenOpponent),
      );
    }

    _applyEngineResult(
      engineResult: engineResult,
      clock: clock,
      random: random,
      opponentName: chosenOpponent,
    );

    // 200 ms periyodik zamanlayıcı başlat
    _startTickTimer(clock);
  }

  /// Kullanıcının ('me') cevabını motora iletir.
  @override
  void submit(String text) {
    if (_isPaused) return;
    final sanitized = AttemptTextSanitizer.sanitize(text);
    if (sanitized.isEmpty) return;

    final match = state.matchState;
    if (match == null || match.phase != MatchPhase.roundActive) return;
    if (match.turnPlayerId != 'me') return;

    final clock = _clock;
    final random = _random;
    final now = clock.nowMs();

    final res = MatchEngine.submit(
      state: match,
      playerId: 'me',
      rawInput: sanitized,
      nowMs: now,
    );

    _applyEngineResult(
      engineResult: res,
      clock: clock,
      random: random,
    );
  }

  void _showPowerupError(String message) {
    state = state.copyWith(
      isUsingPowerup: false,
      powerupErrorNotice: message,
      powerupErrorCounter: state.powerupErrorCounter + 1,
    );
  }

  void _resumeClockAfterPowerup(
    MatchState match,
    int newDeadlineMs,
    int now, {
    String? errorNotice,
  }) {
    final remaining = math.max(0, newDeadlineMs - now);
    state = state.copyWith(
      isUsingPowerup: false,
      remainingMs: remaining,
      matchState: match.copyWith(deadlineMs: newDeadlineMs),
      powerupErrorNotice: errorNotice,
      powerupErrorCounter: errorNotice != null
          ? state.powerupErrorCounter + 1
          : state.powerupErrorCounter,
    );
  }

  Future<void> _executePowerup({
    required String powerup,
    required int cost,
    required int Function() getRemainingUses,
    required String Function(int cost) notEnoughCoinsMessage,
    required Future<void> Function(
      MatchState activeMatch,
      int unpausedDeadlineMs,
      int now,
      int coins,
      bool alreadySpent,
    ) onSuccess,
  }) async {
    if (_isDisposed) return;
    if (state.isUsingPowerup) return;

    final match = state.matchState;
    if (match == null || match.phase != MatchPhase.roundActive) return;
    if (match.turnPlayerId != 'me') return;

    if (getRemainingUses() <= 0) return;

    final currentCoins = _getCoins();
    if (currentCoins < cost) {
      _showPowerupError(notEnoughCoinsMessage(cost));
      return;
    }

    final freezeStartTime = _clock.nowMs();
    state = state.copyWith(isUsingPowerup: true);

    SpendPowerupResult result;
    try {
      result = await _powerupApiClient.spend(
        matchId: _botMatchId,
        powerup: powerup,
      ).timeout(const Duration(seconds: 4));
    } on TimeoutException catch (e) {
      result = SpendPowerupNetworkError(AppStrings.powerupTemporaryError, e);
    } catch (e) {
      result = SpendPowerupNetworkError(AppStrings.powerupTemporaryError, e);
    }

    // 6) Maç sırasında controller dispose olursa veya maç biterse hiçbir değişiklik yapma
    if (_isDisposed) return;
    final activeMatch = state.matchState;
    if (activeMatch == null ||
        activeMatch.phase != MatchPhase.roundActive ||
        activeMatch.turnPlayerId != 'me') {
      return;
    }

    final now = _clock.nowMs();
    final frozenDuration = math.max(0, now - freezeStartTime);
    final unpausedDeadlineMs = activeMatch.deadlineMs + frozenDuration;

    switch (result) {
      case SpendPowerupSuccess(:final coins, :final alreadySpent):
        _updateCoins(coins);
        await onSuccess(activeMatch, unpausedDeadlineMs, now, coins, alreadySpent);

      case SpendPowerupNotEnoughCoins(:final coins):
        _updateCoins(coins);
        _resumeClockAfterPowerup(
          activeMatch,
          unpausedDeadlineMs,
          now,
          errorNotice: notEnoughCoinsMessage(cost),
        );

      case SpendPowerupNetworkError(:final message):
        _resumeClockAfterPowerup(
          activeMatch,
          unpausedDeadlineMs,
          now,
          errorNotice: message,
        );

      case SpendPowerupBadRequest(:final message):
        _resumeClockAfterPowerup(
          activeMatch,
          unpausedDeadlineMs,
          now,
          errorNotice: message.isNotEmpty ? message : AppStrings.powerupGenericError,
        );

      case SpendPowerupAccountDeleted():
        _resumeClockAfterPowerup(activeMatch, unpausedDeadlineMs, now);
    }
  }

  @override
  void useExtraTime() {
    if (state.isUsingPowerup) return;
    if ((state.extraTimeRemainingUses ?? 0) <= 0) return;
    if (!state.isMyTurn) return;

    final economyPowerups = ref.read(economyConfigProvider).powerups;
    _executePowerup(
      powerup: 'extra_time',
      cost: state.extraTimeCost ?? economyPowerups.extraTimeCost,
      getRemainingUses: () => state.extraTimeRemainingUses ?? 0,
      notEnoughCoinsMessage: (cost) => AppStrings.notEnoughCoinsForExtraTime(cost),
      onSuccess: (activeMatch, unpausedDeadlineMs, now, coins, alreadySpent) async {
        final extendedDeadlineMs = unpausedDeadlineMs +
            (state.extraTimeSeconds ?? economyPowerups.extraTimeSeconds) * 1000;
        final newRemainingMs = math.max(0, extendedDeadlineMs - now);
        state = state.copyWith(
          isUsingPowerup: false,
          extraTimeRemainingUses: 0,
          remainingMs: newRemainingMs,
          matchState: activeMatch.copyWith(deadlineMs: extendedDeadlineMs),
        );
      },
    );
  }

  @override
  void useGiveAnswer() {
    if (state.isUsingPowerup) return;
    if ((state.giveAnswerRemainingUses ?? 0) <= 0) return;
    if (!state.isMyTurn) return;

    final match = state.matchState;
    if (match != null && match.phase == MatchPhase.roundActive) {
      final unusedAnswers = (match.currentQuestion?.answers ?? const [])
          .where((a) => !match.usedAnswerIds.contains(a.id))
          .toList();
      if (unusedAnswers.isEmpty) {
        _showPowerupError(AppStrings.noAnswersLeft);
        return;
      }
    }

    final economyPowerups = ref.read(economyConfigProvider).powerups;
    _executePowerup(
      powerup: 'give_answer',
      cost: state.giveAnswerCost ?? economyPowerups.giveAnswerCost,
      getRemainingUses: () => state.giveAnswerRemainingUses ?? 0,
      notEnoughCoinsMessage: (cost) => AppStrings.notEnoughCoinsForGiveAnswer(cost),
      onSuccess: (activeMatch, unpausedDeadlineMs, now, coins, alreadySpent) async {
        final unpausedMatch = activeMatch.copyWith(deadlineMs: unpausedDeadlineMs);
        final unusedAnswers = (unpausedMatch.currentQuestion?.answers ?? const [])
            .where((a) => !unpausedMatch.usedAnswerIds.contains(a.id))
            .toList();
        if (unusedAnswers.isEmpty) {
          _resumeClockAfterPowerup(
            activeMatch,
            unpausedDeadlineMs,
            now,
            errorNotice: AppStrings.noAnswersLeft,
          );
          return;
        }

        final chosenAnswer = unusedAnswers[_random.nextInt(unusedAnswers.length)];

        state = state.copyWith(
          isUsingPowerup: false,
          giveAnswerRemainingUses: 0,
        );

        final res = MatchEngine.submit(
          state: unpausedMatch,
          playerId: 'me',
          rawInput: chosenAnswer.display,
          nowMs: now,
          isSystemPowerup: true,
        );

        _applyEngineResult(
          engineResult: res,
          clock: _clock,
          random: _random,
        );
      },
    );
  }

  /// Kullanıcının maçı terk etmesini sağlar.
  @override
  void leaveMatch() {
    final match = state.matchState;
    if (match == null ||
        match.phase == MatchPhase.matchFinished ||
        _pendingFinishedMatchState != null) {
      return;
    }

    _cancelAllTimers();
    _unregisterLifecycleObserver();
    final clock = _clock;
    final random = _random;
    final now = clock.nowMs();

    final res = MatchEngine.forfeit(
      state: match,
      playerId: 'me',
      nowMs: now,
    );

    _applyEngineResult(
      engineResult: res,
      clock: clock,
      random: random,
    );
  }

  @visibleForTesting
  void applyEngineResultForTesting(EngineResult result) {
    _applyEngineResult(
      engineResult: result,
      clock: _clock,
      random: _random,
    );
  }

  void _startConnectionMonitoring() {
    _connectionSubscription?.cancel();
    _disconnectForfeitTimer?.cancel();
    _disconnectForfeitTimer = null;

    Stream<bool>? stream = _injectedConnectionStream;
    if (stream == null) {
      try {
        stream = ref.read(userInboxClientProvider).connectionStatus;
      } catch (_) {}
    }

    if (stream != null) {
      _connectionSubscription = stream.listen((isConnected) {
        if (_isDisposed) return;
        _onConnectionStatusChanged(isConnected);
      });
    }
  }

  void _onConnectionStatusChanged(bool isConnected) {
    final match = state.matchState;
    if (match == null ||
        match.phase == MatchPhase.matchFinished ||
        _pendingFinishedMatchState != null) {
      return;
    }

    if (!isConnected) {
      if (state.connectionStatus != ConnectionStatus.reconnecting) {
        state = state.copyWith(connectionStatus: ConnectionStatus.reconnecting);
        _disconnectForfeitTimer?.cancel();
        _disconnectForfeitTimer = Timer(_disconnectForfeitDuration, () {
          _handleDisconnectForfeit();
        });
      }
    } else {
      if (state.connectionStatus == ConnectionStatus.reconnecting) {
        _disconnectForfeitTimer?.cancel();
        _disconnectForfeitTimer = null;
        state = state.copyWith(connectionStatus: ConnectionStatus.connected);
      }
    }
  }

  void _handleDisconnectForfeit() {
    _disconnectForfeitTimer?.cancel();
    _disconnectForfeitTimer = null;

    final match = state.matchState;
    if (match == null ||
        match.phase == MatchPhase.matchFinished ||
        _pendingFinishedMatchState != null) {
      return;
    }

    _cancelAllTimers();
    _unregisterLifecycleObserver();
    final clock = _clock;
    final random = _random;
    final now = clock.nowMs();

    final res = MatchEngine.forfeit(
      state: match,
      playerId: 'me',
      nowMs: now,
    );

    _isDisconnectForfeit = true;
    _applyEngineResult(
      engineResult: res,
      clock: clock,
      random: random,
    );

    state = state.copyWith(
      connectionStatus: ConnectionStatus.permanentDisconnected,
      isDisconnectedPermanent: true,
    );
  }

  void _applyEngineResult({
    required EngineResult engineResult,
    required GameClock clock,
    required math.Random random,
    String? opponentName,
  }) {
    final nextState = engineResult.state;
    final events = engineResult.events;
    final prevState = state.matchState;
    final wasBotActive = prevState?.phase == MatchPhase.roundActive &&
        prevState?.turnPlayerId == 'bot';

    // Maç ekranı skor kartı (soru/cevap alanı) skorunun gecikmeli güncellenmesi:
    // Tur sonu ekranı çıkana kadar maç ekranında eski skor gösterilir.
    // Yeni tura geçildiğinde (roundActive) veya ilk tur başında güncel skor gösterilir.
    final Map<String, int> updatedBoardScores;
    if (nextState.phase == MatchPhase.roundActive) {
      if (prevState?.phase == MatchPhase.roundEnded || state.boardScores == null) {
        updatedBoardScores = Map<String, int>.from(nextState.scores);
      } else {
        updatedBoardScores = state.boardScores!;
      }
    } else if (nextState.endedBy == 'forfeit') {
      updatedBoardScores = Map<String, int>.from(nextState.scores);
    } else {
      updatedBoardScores =
          state.boardScores ?? prevState?.scores ?? nextState.scores;
    }

    // Sıra veya faz bota ait değilse bekleyen bot aksiyonunu iptal et
    if (nextState.phase != MatchPhase.roundActive || nextState.turnPlayerId != 'bot') {
      _cancelBotTimer();
    }

    final now = clock.nowMs();
    final remaining = nextState.phase == MatchPhase.roundActive
        ? math.max(0, nextState.deadlineMs - now)
        : 0;

    final updatedEvents = events.isNotEmpty
        ? [...state.recentEvents, ...events]
        : state.recentEvents;

    final updatedEventCounter = events.isNotEmpty
        ? state.eventCounter + events.length
        : state.eventCounter;

    // Tur içi kabul edilen cevaplar
    final isNewRound = nextState.currentRoundAttempts.isEmpty;
    final updatedAcceptedAnswers = isNewRound
        ? <AcceptedAnswerUiModel>[]
        : List<AcceptedAnswerUiModel>.from(state.acceptedAnswers);

    // Tur içi tüm denemeler (kronolojik, timeout hariç, aktif turda rakibin yakın denemeleri gizli)
    final List<RoundAttemptUiModel> updatedRoundAttempts;
    if (isNewRound) {
      updatedRoundAttempts = const [];
    } else {
      final isRoundActive = nextState.phase == MatchPhase.roundActive;
      final visible = visibleAttempts(
        nextState.currentRoundRecord,
        state.myPlayerId,
        isRoundActive,
      );
      updatedRoundAttempts = visible
          .where((att) => att.resultType != AttemptResultType.timeout)
          .map((att) {
        String text;
        if (att.resultType == AttemptResultType.correct) {
          final matched = nextState.currentQuestion?.answers
              .where((a) => a.id == att.answerId)
              .firstOrNull;
          text = att.displayText ?? matched?.display ?? att.rawInput;
        } else {
          text = att.rawInput;
        }
        text = AttemptTextSanitizer.sanitize(text);
        text = _textFilter.apply(text);
        return RoundAttemptUiModel(
          playerId: att.playerId,
          text: text,
          isCorrect: att.resultType == AttemptResultType.correct,
          isClose: att.isClose,
          isRepeated: att.resultType == AttemptResultType.repeated,
          viaPowerup: att.viaPowerup,
        );
      }).toList();
    }

    MatchFeedbackType? newFeedback;
    String? newFeedbackDetail;
    int? newHighlightedIndex;
    for (final event in events) {
      if (event is AnswerAccepted) {
        if (event.playerId == 'bot') {
          _roundBotSuccessCount++;
        }
        _feedbackTracker.onAnswerResult(
          isMine: event.playerId == 'me',
          isCorrect: true,
        );
        updatedAcceptedAnswers.add(
          AcceptedAnswerUiModel(
            playerId: event.playerId,
            display: event.answerDisplay,
          ),
        );
      } else if (event is WrongAnswer && event.playerId == 'me') {
        newFeedback = MatchFeedbackType.wrong;
        newFeedbackDetail = null;
        _feedbackTracker.onAnswerResult(isMine: true, isWrong: true);
      } else if (event is AlreadySaid && event.playerId == 'me') {
        newFeedback = MatchFeedbackType.alreadySaid;
        _feedbackTracker.onAnswerResult(isMine: true, isRepeated: true);
        final isRoundActive = nextState.phase == MatchPhase.roundActive;
        final displayList = isRoundActive
            ? updatedRoundAttempts.where((a) => !a.isRepeated).toList()
            : updatedRoundAttempts;
        final matchedIndex = MatchUiState.findMatchingCorrectAttemptIndex(
          displayList,
          event.answerDisplay,
        );
        if (matchedIndex != null) {
          newFeedbackDetail = displayList[matchedIndex].text;
          newHighlightedIndex = matchedIndex;
        } else {
          newFeedbackDetail = null;
        }
      } else if (event is NearMiss && event.playerId == 'me') {
        newFeedback = MatchFeedbackType.nearMiss;
        newFeedbackDetail = null;
        _feedbackTracker.onAnswerResult(isMine: true, isNearMiss: true);
      }
    }

    final updatedFeedback = newFeedback ?? state.lastFeedback;
    final updatedFeedbackCounter = newFeedback != null
        ? state.feedbackCounter + 1
        : state.feedbackCounter;

    MatchSummary? summary;
    bool isFinal = false;
    int transitionRemaining = 0;

    if (nextState.phase == MatchPhase.matchFinished) {
      if (nextState.endedBy == 'draw_limit_reached') {
        _unregisterLifecycleObserver();
        _cancelAllTimers();
        _submitSoloMatchVoidIfTicketed(nextState, clock);
        state = state.copyWith(
          isVoided: true,
          isLoading: false,
        );
        return;
      }

      if (!_isMatchSaved) {
        _isMatchSaved = true;
        _saveMatchToHistory(nextState, clock, opponentName ?? state.opponentName);
      }

      // Solo maç sonucunu sunucuya ilet (sonuç ekranı geçişi ve animasyonlardan ÖNCE)
      _submitSoloMatchResult(nextState, clock);

      summary = MatchSummary(
        scores: nextState.scores,
        winnerId: nextState.winnerId!,
        roundHistory: nextState.roundHistory,
      );

      if (nextState.endedBy == 'normal') {
        _cancelBotTimer();
        _cancelTransitionTimer();
        _tickTimer?.cancel();
        _tickTimer = null;

        _pendingFinishedMatchState = nextState;
        _pendingSummary = summary;
        _transitionDeadlineMs = now + matchFinishDelayMs;

        final boardDisplayState = nextState.copyWith(
          phase: MatchPhase.roundActive,
          turnPlayerId: null,
          deadlineMs: 0,
        );

        state = state.copyWith(
          matchState: boardDisplayState,
          boardScores: updatedBoardScores,
          remainingMs: 0,
          recentEvents: updatedEvents,
          eventCounter: updatedEventCounter,
          opponentName: opponentName ?? state.opponentName,
          opponentFrame: opponentName != null
              ? BotFrameResolver.resolve(opponentName)
              : state.opponentFrame,
          opponentAvatarId: opponentName != null
              ? BotAvatarResolver.resolve(opponentName)
              : state.opponentAvatarId,
          summary: summary,
          isLoading: false,
          acceptedAnswers: updatedAcceptedAnswers,
          roundAttempts: updatedRoundAttempts,
          lastFeedback: updatedFeedback,
          feedbackCounter: updatedFeedbackCounter,
          isFinalReveal: false,
          roundTransitionRemainingMs: matchFinishDelayMs,
          roundTransitionTotalMs: matchFinishDelayMs,
        );

        _transitionTimer = Timer(const Duration(milliseconds: matchFinishDelayMs), () {
          _commitFinishedMatch();
        });
        return;
      } else {
        // forfeit -> tur sonunu atla, hemen maç sonucu
        _unregisterLifecycleObserver();
        _cancelAllTimers();
        _feedbackTracker.onMatchFinished(
          isDraw: nextState.winnerId == null,
          winnerIsMe: nextState.winnerId == 'me',
        );
      }
    } else if (nextState.phase == MatchPhase.roundEnded) {
      // Tur bitti: roundTransitionDelayMs sonra otomatik yeni tur başlat
      if (prevState?.phase != MatchPhase.roundEnded) {
        final lastRoundWinner = nextState.roundHistory.lastOrNull?.winnerId;
        _feedbackTracker.onRoundEnded(
          winnerIsMe: lastRoundWinner == null ? null : lastRoundWinner == 'me',
          alsoEndsMatch: false,
        );
      }
      _cancelBotTimer();
      _cancelTransitionTimer();
      final transitionDelay = roundTransitionDelayMs;
      _transitionDeadlineMs = now + transitionDelay;
      transitionRemaining = transitionDelay;
      _transitionTimer = Timer(Duration(milliseconds: transitionDelay), () {
        _startNextRound(clock, random);
      });
    } else if (nextState.phase == MatchPhase.roundActive) {
      if (prevState?.phase == null ||
          prevState?.phase == MatchPhase.roundEnded) {
        _feedbackTracker.onRoundStart(
          roundNumber: nextState.decisiveRounds + 1,
        );
      }
      _cancelTransitionTimer();
    }

    String? nextQuestionText;
    String? nextQuestionId;
    if (nextState.phase == MatchPhase.roundEnded) {
      _pendingNextQuestion ??= MatchEngine.peekNextQuestion(
        state: nextState,
        questions: _loadedQuestions,
        random: random,
        questionOrder: _questionOrder,
      );
      if (_pendingNextQuestion != null) {
        nextQuestionText = _pendingNextQuestion!.text;
        nextQuestionId = _pendingNextQuestion!.id;
      }
    } else {
      _pendingNextQuestion = null;
    }

    state = state.copyWith(
      matchState: nextState,
      boardScores: updatedBoardScores,
      remainingMs: remaining,
      recentEvents: updatedEvents,
      eventCounter: updatedEventCounter,
      opponentName: opponentName ?? state.opponentName,
      opponentFrame: opponentName != null
          ? BotFrameResolver.resolve(opponentName)
          : state.opponentFrame,
      opponentAvatarId: opponentName != null
          ? BotAvatarResolver.resolve(opponentName)
          : state.opponentAvatarId,
      summary: summary,
      isLoading: false,
      acceptedAnswers: updatedAcceptedAnswers,
      roundAttempts: updatedRoundAttempts,
      lastFeedback: updatedFeedback,
      feedbackDetail: newFeedback != null ? newFeedbackDetail : state.feedbackDetail,
      clearFeedbackDetail: newFeedback != null && newFeedbackDetail == null,
      feedbackCounter: updatedFeedbackCounter,
      highlightedAttemptIndex: newHighlightedIndex,
      clearHighlightedAttemptIndex: newFeedback == MatchFeedbackType.alreadySaid && newHighlightedIndex == null,
      highlightCounter: newHighlightedIndex != null
          ? state.highlightCounter + 1
          : state.highlightCounter,
      isFinalReveal: isFinal,
      roundTransitionRemainingMs: transitionRemaining,
      roundTransitionTotalMs: roundTransitionDelayMs,
      nextQuestionText: nextQuestionText,
      nextQuestionId: nextQuestionId,
      clearNextQuestion: nextQuestionText == null,
    );

    // Sıra bota YENİ geçtiyse bot zamanlayıcısını kur (state güncellendikten sonra)
    if (nextState.phase == MatchPhase.roundActive &&
        !wasBotActive &&
        nextState.turnPlayerId == 'bot') {
      _scheduleBotTurn(nextState, clock, random);
    }
  }

  void _scheduleBotTurn(MatchState match, GameClock clock, math.Random random) {
    _cancelBotTimer();

    final remainingTurnMs = math.max(0, match.deadlineMs - clock.nowMs());
    final decision = BotPlayer.decide(
      question: match.currentQuestion!,
      usedAnswerIds: match.usedAnswerIds,
      random: random,
      config: _botConfig,
      roundBotSuccessCount: _roundBotSuccessCount,
      humanScore: match.scores['me'] ?? 0,
      botScore: match.scores['bot'] ?? 0,
      remainingTurnMs: remainingTurnMs,
    );

    if (decision.actions.isNotEmpty) {
      _pendingBotActions = decision.actions;
      _botActionIndex = 0;
      _scheduleNextBotAction(clock, random);
    }
    // decision.actions.isEmpty ise zamanlayıcı kurulmaz; 200ms tick timer süreyi doldurur.
  }

  void _scheduleNextBotAction(GameClock clock, math.Random random) {
    if (_botActionIndex >= _pendingBotActions.length) return;
    final action = _pendingBotActions[_botActionIndex];

    final currentMatch = state.matchState;
    if (currentMatch != null &&
        clock.nowMs() + action.delayMs >
            currentMatch.deadlineMs - _botConfig.latestSubmitMarginMs) {
      // Eylemin süresi turun bitiş marjını aşıyorsa zamanlama yapılmaz; süre aşımı doğal olarak tamamlansın.
      return;
    }

    _botDeadlineMs = clock.nowMs() + action.delayMs;
    _botTimer = Timer(Duration(milliseconds: action.delayMs), () {
      _executeBotAction(clock, random);
    });
  }

  void _executeBotAction(GameClock clock, math.Random random) {
    _botTimer = null;
    _botDeadlineMs = null;
    final currentMatch = state.matchState;
    if (currentMatch == null ||
        currentMatch.phase != MatchPhase.roundActive ||
        currentMatch.turnPlayerId != 'bot') {
      return;
    }

    final now = clock.nowMs();
    if (now >= currentMatch.deadlineMs) {
      // Süre dolmuşsa eylem gönderilmez; motorun süre aşımı kontrolüne bırakılır.
      return;
    }

    if (_botActionIndex >= _pendingBotActions.length) return;
    final action = _pendingBotActions[_botActionIndex];

    final res = MatchEngine.submit(
      state: currentMatch,
      playerId: 'bot',
      rawInput: action.input,
      nowMs: now,
    );

    _applyEngineResult(
      engineResult: res,
      clock: clock,
      random: random,
    );

    // Cevap kabul edilmediyse (yanlış, tekrar, yakın ipucu) sıra hala botta kalır;
    // Bu durumda sıradaki bot eylemini zamanla
    final updatedMatch = state.matchState;
    if (updatedMatch != null &&
        updatedMatch.phase == MatchPhase.roundActive &&
        updatedMatch.turnPlayerId == 'bot') {
      _botActionIndex++;
      _scheduleNextBotAction(clock, random);
    }
  }

  void _startNextRound(GameClock clock, math.Random random) {
    _roundBotSuccessCount = 0;
    final match = state.matchState;
    if (match == null || match.phase != MatchPhase.roundEnded) return;

    final now = clock.nowMs();
    final effectiveOrder = _pendingNextQuestion != null
        ? [_pendingNextQuestion!.id]
        : _questionOrder;
    _pendingNextQuestion = null;

    final res = MatchEngine.startNextRound(
      state: match,
      questions: _loadedQuestions,
      random: random,
      nowMs: now,
      questionOrder: effectiveOrder,
    );

    _applyEngineResult(
      engineResult: res,
      clock: clock,
      random: random,
    );
  }

  void _startTickTimer(GameClock clock) {
    _tickTimer?.cancel();
    _tickTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (_isPaused || state.isUsingPowerup) return;
      final match = state.matchState;
      if (match == null) return;

      final now = clock.nowMs();

      // Geçiş süresi (roundEnded veya isFinalReveal) sayacı
      if (_transitionDeadlineMs != null) {
        final transitionRemaining = math.max(0, _transitionDeadlineMs! - now);
        state = state.copyWith(roundTransitionRemainingMs: transitionRemaining);
      }

      if (match.phase == MatchPhase.roundActive) {
        final remaining = math.max(0, match.deadlineMs - now);
        state = state.copyWith(remainingMs: remaining);
        _feedbackTracker.onTick(
          phase: match.phase,
          isMyTurn: match.turnPlayerId == 'me',
          remainingMs: remaining,
          isPaused: _isPaused,
        );

        // Süre aşımı kontrolü
        if (now >= match.deadlineMs + match.config.graceMs) {
          final res = MatchEngine.checkTimeout(state: match, nowMs: now);
          if (res.events.isNotEmpty) {
            _applyEngineResult(
              engineResult: res,
              clock: clock,
              random: _random,
            );
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _isDisposed = true;
    try {
      ref.read(presenceControllerProvider.notifier).releaseBusy('bot_match');
    } catch (_) {}
    _cancelAllTimers();
    _unregisterLifecycleObserver();
  }

  void _commitFinishedMatch() {
    try {
      ref.read(presenceControllerProvider.notifier).releaseBusy('bot_match');
    } catch (_) {}
    final finishedState = _pendingFinishedMatchState;
    final finishedSummary = _pendingSummary;
    _cancelAllTimers();
    _unregisterLifecycleObserver();

    if (finishedState != null) {
      state = state.copyWith(
        matchState: finishedState,
        boardScores: finishedState.scores,
        summary: finishedSummary,
        isFinalReveal: false,
        roundTransitionRemainingMs: 0,
      );
      _feedbackTracker.onMatchFinished(
        isDraw: finishedState.winnerId == null,
        winnerIsMe: finishedState.winnerId == 'me',
      );
    }
  }

  void _cancelAllTimers() {
    _tickTimer?.cancel();
    _tickTimer = null;
    _cancelBotTimer();
    _cancelTransitionTimer();
    _disconnectForfeitTimer?.cancel();
    _disconnectForfeitTimer = null;
    _connectionSubscription?.cancel();
    _connectionSubscription = null;
    _frozenRemainingTurnMs = null;
    _pendingFinishedMatchState = null;
    _pendingSummary = null;
  }

  void _cancelBotTimer() {
    _botTimer?.cancel();
    _botTimer = null;
    _botDeadlineMs = null;
    _frozenRemainingBotDelayMs = null;
    _pendingBotActions = const [];
    _botActionIndex = 0;
  }

  void _cancelTransitionTimer() {
    _transitionTimer?.cancel();
    _transitionTimer = null;
    _transitionDeadlineMs = null;
    _frozenRemainingTransitionMs = null;
  }

  static String _shortErrorMessage(Object error) {
    final sanitized = error
        .toString()
        .replaceAll(RegExp(r'[\r\n]+'), ' ')
        .replaceAll(RegExp(r'[A-Za-z0-9_-]{32,}'), '[redacted]')
        .trim();
    if (sanitized.length <= 80) return sanitized;
    return '${sanitized.substring(0, 80)}...';
  }

  Future<void> _saveMatchToHistory(
    MatchState finishedState,
    GameClock clock,
    String opponentName,
  ) async {
    try {
      final myScore = finishedState.scores['me'] ?? 0;
      final opponentScore = finishedState.scores['bot'] ?? 0;
      final isWinner = finishedState.winnerId == 'me';
      final isForfeit = finishedState.endedBy == 'forfeit';
      final forfeitedPlayer = isForfeit
          ? (isWinner ? 'bot' : 'me')
          : null;
      final endReason = _isDisconnectForfeit
          ? MatchEndReason.baglantiKoptu
          : (isForfeit
              ? (isWinner ? MatchEndReason.rakipTerk : MatchEndReason.terk)
              : MatchEndReason.normal);

      if (kDebugMode) {
        debugPrint(
          '[history] kayıt istendi (kaynak: ${isForfeit ? 'forfeit' : 'bot'})',
        );
      }

      final questionTexts = finishedState.roundHistory.map((r) {
        final q = _loadedQuestions.where((item) => item.id == r.questionId).firstOrNull;
        return q?.text ?? 'Soru';
      }).toList();

      final finishedAtMs = math.max(
        clock.nowMs(),
        DateTime.now().millisecondsSinceEpoch,
      );

      final entry = MatchHistoryEntry(
        id: 'match_${finishedAtMs}_${_random.nextInt(100000)}',
        matchId: _botMatchId.isNotEmpty ? _botMatchId : null,
        opponentName: opponentName.isNotEmpty ? opponentName : 'Rakip',
        finishedAtMs: finishedAtMs,
        myScore: myScore,
        opponentScore: opponentScore,
        result: isWinner ? MatchResult.win : MatchResult.lose,
        endType: isForfeit ? MatchEndType.forfeit : MatchEndType.normal,
        endReason: endReason,
        forfeitedPlayerId: forfeitedPlayer,
        roundRecords: finishedState.roundHistory,
        roundQuestionTexts: questionTexts,
        botlaOynandi: true,
        opponentFrame: BotFrameResolver.resolve(opponentName),
        opponentAvatarId: BotAvatarResolver.resolve(opponentName),
      );

      state = state.copyWith(lastSavedMatch: entry);

      final repo = ref.read(matchHistoryRepositoryProvider);
      await repo.add(entry);
      ref.invalidate(matchHistoryProvider);
      if (kDebugMode) {
        debugPrint('[history] liste yenilendi');
      }
      state = state.copyWith(lastSavedMatch: entry);
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[history] yazma HATASI: ${e.runtimeType}: ${_shortErrorMessage(e)}',
        );
      }
    }
  }

  void _submitSoloMatchResult(MatchState finishedState, GameClock clock) {
    if (_hasSubmittedSoloMatch) return;
    _hasSubmittedSoloMatch = true;

    final myScore = finishedState.scores['me'] ?? 0;
    final oppScore = finishedState.scores['bot'] ?? 0;
    final isWinner = finishedState.winnerId == 'me';
    final isForfeit = finishedState.endedBy == 'forfeit';
    final outcome = isForfeit ? 'forfeit' : (isWinner ? 'win' : 'loss');
    final endedBy = isForfeit ? 'forfeit' : 'normal';

    int correctAnswers = 0;
    for (final round in finishedState.roundHistory) {
      for (final attempt in round.attempts) {
        if (attempt.playerId == 'me' &&
            attempt.resultType == AttemptResultType.correct) {
          correctAnswers++;
        }
      }
    }
    correctAnswers = correctAnswers.clamp(0, 50);

    final durationSeconds = math.max(
      0,
      ((clock.nowMs() - _matchStartedAtMs) / 1000).round(),
    );

    final submission = SoloMatchSubmission(
      matchId: _botMatchId,
      ticketId: _soloTicketId,
      outcome: outcome,
      myScore: myScore,
      oppScore: oppScore,
      correctAnswers: correctAnswers,
      durationSeconds: durationSeconds,
      endedBy: endedBy,
      submittedAtMs:
          math.max(clock.nowMs(), DateTime.now().millisecondsSinceEpoch),
    );

    unawaited(_executeSoloMatchSubmission(submission));
  }

  void _submitSoloMatchVoidIfTicketed(
    MatchState finishedState,
    GameClock clock,
  ) {
    final ticketId = _soloTicketId;
    if (ticketId == null || ticketId.trim().isEmpty) return;
    if (_hasSubmittedSoloMatch) return;
    _hasSubmittedSoloMatch = true;

    final durationSeconds = math.max(
      0,
      ((clock.nowMs() - _matchStartedAtMs) / 1000).round(),
    );

    final submission = SoloMatchSubmission(
      matchId: _botMatchId,
      ticketId: ticketId.trim(),
      outcome: 'void',
      myScore: finishedState.scores['me'] ?? 0,
      oppScore: finishedState.scores['bot'] ?? 0,
      correctAnswers: 0,
      durationSeconds: durationSeconds,
      endedBy: 'draw_limit_reached',
      submittedAtMs:
          math.max(clock.nowMs(), DateTime.now().millisecondsSinceEpoch),
    );

    unawaited(_executeSoloMatchSubmission(submission));
  }

  Future<void> _executeSoloMatchSubmission(
    SoloMatchSubmission submission,
  ) async {
    try {
      // 1. Önce bekleyen eski kuyruğu boşaltmayı dene (kural: "bir sonraki solo maç bitişinde")
      unawaited(_soloMatchQueueManager.processQueue());

      // 2. Bu maçı gönder
      final res = await _soloMatchApiClient.submit(submission);

      if (res is SubmitSoloMatchSuccess) {
        if (submission.outcome == 'void') {
          if ((res.refunded || res.counted) && res.energy != null) {
            try {
              ref.read(profileProvider.notifier).updateEnergy(res.energy!);
            } catch (_) {}
          }
          if (res.counted && !res.voided) {
            state = state.copyWith(
              coinsAwarded: res.coinsAwarded,
              rewardBreakdown: res.rewardBreakdown,
              energyBreakdown: res.energyBreakdown,
              unlockedAchievements: res.unlockedAchievements,
            );
            if (res.unlockedAchievements.isNotEmpty) {
              try {
                ref
                    .read(achievementNotificationProvider.notifier)
                    .showAll(res.unlockedAchievements);
              } catch (_) {}
            }
          }
          if (res.refunded || res.counted) {
            try {
              unawaited(ref.read(profileProvider.notifier).syncWithServer());
            } catch (_) {}
          }
        } else if (res.counted) {
          final preProfile = ref.read(profileProvider);
          final prePending = ref.read(pendingVisualRewardProvider);
          final int preRewardCoins =
              prePending.displayedCoins(preProfile.coins);
          final int? preRewardEnergy = preProfile.energy != null
              ? prePending.displayedEnergy(preProfile.energy!.current)
              : null;
          state = state.copyWith(
            coinsAwarded: res.coinsAwarded,
            rewardBreakdown: res.rewardBreakdown,
            energyBreakdown: res.energyBreakdown,
            preRewardCoins: preRewardCoins,
            preRewardEnergy: preRewardEnergy,
            unlockedAchievements: res.unlockedAchievements,
          );
          _updateCoins(res.coins);
          if (res.energy != null) {
            try {
              ref.read(profileProvider.notifier).updateEnergy(res.energy!);
            } catch (_) {}
          }
          try {
            unawaited(ref.read(profileProvider.notifier).syncWithServer());
          } catch (_) {}
        }
      } else if (res is SubmitSoloMatchTransientError) {
        // Geçici ağ hatası: yerel bekleme kuyruğuna kaydet
        await _soloMatchQueueRepository.enqueue(submission);
      } else if (res is SubmitSoloMatchPermanentError) {
        // 400 veya 410 gibi kalıcı hata durumunda kuyruğa eklenmez
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[MatchController] _executeSoloMatchSubmission error: $e');
      }
      try {
        await _soloMatchQueueRepository.enqueue(submission);
      } catch (_) {}
    }
  }

  @visibleForTesting
  void submitSoloMatchResultForTesting(
    MatchState finishedState,
    GameClock clock,
  ) {
    _submitSoloMatchResult(finishedState, clock);
  }
}

