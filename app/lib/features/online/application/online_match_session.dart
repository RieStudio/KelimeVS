import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/audio/feedback_provider.dart';
import '../../../core/audio/feedback_service.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/utils/avatar_ids.dart';
import '../../../core/utils/photo_url_helper.dart';
import '../../auth/application/auth_notifier.dart';
import '../../game/application/match_controller.dart';
import '../../game/application/match_feedback_tracker.dart';
import '../../game/application/match_history_provider.dart';
import '../../game/application/match_providers.dart';
import '../../game/application/match_session.dart';
import '../../game/application/match_ui_state.dart';
import '../../game/domain/attempt_text_sanitizer.dart';
import '../../game/domain/history/match_history_entry.dart';
import '../../game/domain/match/match_config.dart';
import '../../game/domain/match/match_events.dart';
import '../../game/domain/match/match_state.dart';
import '../../game/domain/models.dart';
import '../../game/domain/text_filter.dart';
import '../../profile/application/profile_notifier.dart';
import '../data/online_match_client.dart';
import '../domain/models/online_match_state.dart';
import '../domain/models/online_messages.dart';
import '../../leaderboard/application/leaderboard_providers.dart';
import '../../match_request/application/presence_controller.dart';
import '../../store/application/store_notifier.dart';

/// Sunucudan gelen `final` mesajını yerel [MatchHistoryEntry] ve [RoundRecord]
/// modellerine dönüştüren yardımcı sınıf.
abstract final class OnlineMatchHistoryMapper {
  static RoundEndReason mapRoundReason(String rawReason) {
    switch (rawReason) {
      case 'exhausted':
      case 'allAnswersFound':
        return RoundEndReason.exhausted;
      case 'forfeit':
        return RoundEndReason.forfeit;
      case 'timeout':
      default:
        return RoundEndReason.timeout;
    }
  }

  static AttemptResultType mapAttemptResultType(String rawResult) {
    switch (rawResult) {
      case 'correct':
        return AttemptResultType.correct;
      case 'repeated':
        return AttemptResultType.repeated;
      case 'nearMiss':
        return AttemptResultType.nearMiss;
      case 'timeout':
        return AttemptResultType.timeout;
      case 'wrong':
      default:
        return AttemptResultType.wrong;
    }
  }

  static TurnAttempt mapAttempt(OnlineAttempt attempt) {
    final resultType = mapAttemptResultType(attempt.result);
    return TurnAttempt(
      playerId: attempt.mine ? 'me' : 'bot',
      rawInput: attempt.text,
      resultType: resultType,
      answerId: null,
      displayText: attempt.displayText ??
          (resultType == AttemptResultType.correct ? attempt.text : null),
      nowMs: 0,
      isClose: attempt.result == 'nearMiss' || attempt.hintShown,
      hintShown: attempt.hintShown,
    );
  }

  static RoundRecord mapRoundRecord(OnlineRoundRecord round, int roundIndex) {
    final attempts = round.attempts.map(mapAttempt).toList();
    final starterPlayerId = attempts.isNotEmpty
        ? attempts.first.playerId
        : (roundIndex.isEven ? 'me' : 'bot');
    final String? winnerId;
    if (round.winnerIsMe == null) {
      winnerId = null;
    } else {
      winnerId = round.winnerIsMe! ? 'me' : 'bot';
    }

    return RoundRecord(
      questionId: round.questionId,
      starterPlayerId: starterPlayerId,
      attempts: attempts,
      winnerId: winnerId,
      reason: mapRoundReason(round.reason),
    );
  }

  static MatchHistoryEntry toHistoryEntry({
    required FinalServerMessage finalMessage,
    required String matchId,
    required String opponentName,
    String? opponentUid,
    String opponentFrame = 'classic',
    String opponentAvatarId = AvatarIds.defaultId,
    String? opponentPhotoUrl,
    required int finishedAtMs,
    required Map<String, String> questionTextsById,
    MatchEndReason? endReason,
    bool isFriendly = false,
  }) {
    final roundRecords = <RoundRecord>[];
    final roundQuestionTexts = <String>[];

    for (var i = 0; i < finalMessage.rounds.length; i++) {
      final onlineRound = finalMessage.rounds[i];
      roundRecords.add(mapRoundRecord(onlineRound, i));
      roundQuestionTexts.add(
        questionTextsById[onlineRound.questionId] ??
            AppStrings.defaultQuestionText,
      );
    }

    final isWinner = finalMessage.winnerIsMe;
    final isForfeit = finalMessage.endedBy == 'forfeit';
    final forfeitedPlayerId = isForfeit ? (isWinner ? 'bot' : 'me') : null;

    final resolvedEndReason =
        endReason ??
        (isForfeit
            ? (isWinner ? MatchEndReason.rakipTerk : MatchEndReason.terk)
            : MatchEndReason.normal);

    return MatchHistoryEntry(
      id: matchId,
      matchId: matchId,
      opponentName: opponentName.isNotEmpty
          ? opponentName
          : AppStrings.opponent,
      opponentUid: opponentUid ?? finalMessage.opponentUid,
      finishedAtMs: finishedAtMs,
      myScore: finalMessage.myScore,
      opponentScore: finalMessage.opponentScore,
      result: isWinner ? MatchResult.win : MatchResult.lose,
      endType: isForfeit ? MatchEndType.forfeit : MatchEndType.normal,
      endReason: resolvedEndReason,
      forfeitedPlayerId: forfeitedPlayerId,
      roundRecords: roundRecords,
      roundQuestionTexts: roundQuestionTexts,
      botlaOynandi: false,
      isFriendly: isFriendly,
      opponentFrame: opponentFrame,
      opponentAvatarId: opponentAvatarId,
      opponentPhotoUrl: PhotoUrlHelper.sanitize(
        opponentPhotoUrl ?? finalMessage.opponentPhotoUrl,
      ),
    );
  }
}

/// Çevrimiçi sunucu maçını yöneten ve [MatchUiState] üreten oturum sınıfı.
class OnlineMatchSession extends Notifier<MatchUiState>
    with WidgetsBindingObserver
    implements MatchSession {
  final GameClock? _injectedClock;
  final math.Random? _injectedRandom;
  final TextFilter? _injectedTextFilter;
  final FeedbackService? _injectedFeedbackService;
  final Duration leaveTimeoutDuration;
  final Duration initialStateSyncInterval;
  final int maxInitialStateSyncRetries;
  final Timer Function(Duration duration, void Function() callback)?
  _injectedTimerFactory;

  OnlineMatchSession({
    GameClock? clock,
    math.Random? random,
    TextFilter? textFilter,
    FeedbackService? feedbackService,
    this.leaveTimeoutDuration = const Duration(seconds: 3),
    this.initialStateSyncInterval = const Duration(seconds: 4),
    this.maxInitialStateSyncRetries = 4,
    Timer Function(Duration duration, void Function() callback)? timerFactory,
  }) : _injectedClock = clock,
       _injectedRandom = random,
       _injectedTextFilter = textFilter,
       _injectedFeedbackService = feedbackService,
       _injectedTimerFactory = timerFactory;

  OnlineMatchClient? _client;
  StreamSubscription<OnlineMatchEvent>? _subscription;
  Timer? _tickTimer;
  Timer? _leaveTimeoutTimer;
  Timer? _opponentBannerTimer;
  Timer? _initialStateTimer;

  OnlineMatchState? _lastOnlineState;
  String? _currentMatchId;
  String? _opponentUid;
  bool _isMatchSaved = false;
  bool _hasReceivedFinal = false;
  bool _hasReceivedFirstState = false;
  int _initialStateSyncAttempts = 0;
  int _matchStartMs = 0;
  bool _isLeaving = false;
  bool _wasReconnecting = false;
  bool _opponentEverDisconnected = false;
  bool _isObserverRegistered = false;

  /// Maç boyunca `state` mesajlarından gelen soru metinlerinin önbelleği (`questionId -> text`).
  final Map<String, String> _questionTextCache = {};

  /// Sunucudan `final` gelmeden yerel terk zaman aşımı olursa kullanılacak tamamlanmış turlar.
  final List<OnlineRoundRecord> _observedRounds = [];
  int _lastObservedRoundCount = 0;
  int _lastProcessedAttemptCount = 0;
  int _lastProcessedRoundNumber = 0;
  MatchPhase? _lastProcessedPhase;
  late final MatchFeedbackTracker _feedbackTracker = MatchFeedbackTracker(
    () => _feedbackService,
  );

  @override
  MatchUiState build() {
    ref.onDispose(() {
      dispose();
    });
    return const MatchUiState();
  }

  GameClock get _clock => _injectedClock ?? ref.read(gameClockProvider);
  math.Random get _random => _injectedRandom ?? ref.read(randomProvider);
  TextFilter get _textFilter =>
      _injectedTextFilter ?? ref.read(textFilterProvider);
  FeedbackService get _feedbackService =>
      _injectedFeedbackService ?? ref.read(feedbackServiceProvider);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      handleAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      handleAppResumed();
    }
  }

  /// Yaşam döngüsü: uygulama arka plana geçtiğinde (paused/inactive) maçı terk etmez.
  void handleAppPaused() {
    _client?.handleAppPaused();
  }

  /// Yaşam döngüsü: uygulama öne geldiğinde (resumed) sync gönderir veya derhal bağlanır.
  void handleAppResumed() {
    _client?.handleAppResumed();
  }

  bool _isFriendly = false;

  /// Yeni bir çevrimiçi maç oturumu başlatır ve [matchId] odasına bağlanır.
  Future<void> startOnlineMatch({
    required String matchId,
    required String opponentName,
    String? opponentUid,
    String opponentFrame = 'classic',
    String opponentAvatarId = AvatarIds.defaultId,
    String? opponentPhotoUrl,
    bool isFriendly = false,
    OnlineMatchClient? client,
  }) async {
    _cleanupSession();

    try {
      ref.read(activeMatchSessionModeProvider.notifier).setMode(MatchSessionMode.online);
    } catch (_) {}
    try {
      ref.read(presenceControllerProvider.notifier).acquireBusy('online_match');
    } catch (_) {}

    if (!_isObserverRegistered) {
      WidgetsBinding.instance.addObserver(this);
      _isObserverRegistered = true;
    }

    _currentMatchId = matchId;
    _opponentUid = opponentUid;
    _isFriendly = isFriendly;
    _isMatchSaved = false;
    _hasReceivedFinal = false;
    _hasReceivedFirstState = false;
    _initialStateSyncAttempts = 0;
    _matchStartMs = _clock.nowMs();
    _isLeaving = false;
    _wasReconnecting = false;
    _opponentEverDisconnected = false;
    _lastOnlineState = null;
    _questionTextCache.clear();
    _observedRounds.clear();
    _lastObservedRoundCount = 0;
    _lastProcessedAttemptCount = 0;
    _lastProcessedRoundNumber = 0;
    _lastProcessedPhase = null;
    _feedbackTracker.reset();

    if (kDebugMode) {
      debugPrint(
        '[MatchDiag] start mid=${_shortMid(matchId)} friendly=$isFriendly ts=$_matchStartMs',
      );
    }

    state = MatchUiState(
      isLoading: true,
      opponentName: opponentName,
      connectionStatus: ConnectionStatus.connected,
      opponentConnected: true,
      isVoided: false,
      isStartTimedOut: false,
      isDisconnectedPermanent: false,
      isDisconnectedReplaced: false,
      isFriendly: isFriendly,
      opponentFrame: opponentFrame,
      opponentAvatarId: AvatarIds.normalize(opponentAvatarId),
      opponentPhotoUrl: PhotoUrlHelper.sanitize(opponentPhotoUrl),
    );

    final activeClient = client ?? ref.read(onlineMatchClientFactoryProvider)();
    _client = activeClient;

    _subscription = activeClient.events.listen(_handleEvent);
    _startTickTimer();
    _startInitialStateWatchdog();
    _feedbackTracker.onRoundStart(roundNumber: 1);

    await activeClient.connect(matchId);
  }

  static String _shortMid(String? id) {
    if (id == null || id.isEmpty) return 'none';
    return id.length <= 8 ? id : id.substring(0, 8);
  }

  void _startInitialStateWatchdog() {
    _cancelInitialStateWatchdog();
    _initialStateTimer = Timer.periodic(initialStateSyncInterval, (_) {
      if (_hasReceivedFirstState ||
          _hasReceivedFinal ||
          state.isVoided ||
          state.isStartTimedOut ||
          state.isDisconnectedPermanent ||
          state.isDisconnectedReplaced) {
        _cancelInitialStateWatchdog();
        return;
      }

      if (_initialStateSyncAttempts < maxInitialStateSyncRetries) {
        _initialStateSyncAttempts++;
        unawaited(_client?.sync());
      } else {
        _handleInitialStateTimeout();
      }
    });
  }

  void _cancelInitialStateWatchdog() {
    _initialStateTimer?.cancel();
    _initialStateTimer = null;
  }

  void _handleInitialStateTimeout() {
    _cancelInitialStateWatchdog();
    if (_hasReceivedFirstState ||
        _hasReceivedFinal ||
        state.isVoided ||
        state.isDisconnectedPermanent ||
        state.isDisconnectedReplaced) {
      return;
    }

    if (kDebugMode) {
      debugPrint(
        '[MatchDiag] exit_event mid=${_shortMid(_currentMatchId)} type=initial_state_timeout elapsedMs=${_clock.nowMs() - _matchStartMs}',
      );
    }

    try {
      ref.read(presenceControllerProvider.notifier).releaseBusy('online_match');
    } catch (_) {}
    _cancelAllTimers();
    final client = _client;
    _client = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    if (client != null) {
      unawaited(client.close());
    }

    state = state.copyWith(
      isLoading: false,
      isStartTimedOut: true,
      errorMessage: AppStrings.matchStartTimeoutNotice,
    );
  }

  void _handleEvent(OnlineMatchEvent event) {
    if (event is OnlineMatchReconnecting) {
      _wasReconnecting = true;
      state = state.copyWith(connectionStatus: ConnectionStatus.reconnecting);
    } else if (event is OnlineMatchConnected) {
      state = state.copyWith(connectionStatus: ConnectionStatus.connected);
    } else if (event is OnlineMatchStateUpdate) {
      _handleStateUpdate(event.state);
    } else if (event is OnlineMatchFeedback) {
      _handleFeedback(event);
    } else if (event is OnlineMatchFinal) {
      _handleFinal(event.result);
    } else if (event is OnlineMatchVoided) {
      _handleVoided();
    } else if (event is OnlineMatchPowerupAck) {
      _handlePowerupAck(event.message);
    } else if (event is OnlineMatchOpponentPowerup) {
      _handleOpponentPowerup(event.message);
    } else if (event is OnlineMatchError) {
      if (kDebugMode) {
        debugPrint(
          '[MatchDiag] connect_fail mid=${_shortMid(_currentMatchId)} stage=event errType=${event.runtimeType}',
        );
      }
    } else if (event is OnlineMatchDisconnected) {
      _handleDisconnected(event.reason, closeCode: event.closeCode);
    }
  }

  void _handleStateUpdate(OnlineMatchState onlineState) {
    if (!_hasReceivedFirstState) {
      _hasReceivedFirstState = true;
      _cancelInitialStateWatchdog();
      if (kDebugMode) {
        debugPrint(
          '[MatchDiag] first_state mid=${_shortMid(_currentMatchId)} phase=${onlineState.phase.name} hasQ=${onlineState.question != null} elapsedMs=${_clock.nowMs() - _matchStartMs}',
        );
      }
    }
    final prevOnlineState = _lastOnlineState;
    _lastOnlineState = onlineState;

    if (!onlineState.opponentConnected) {
      _opponentEverDisconnected = true;
    }

    if (onlineState.question != null &&
        onlineState.question!.id.isNotEmpty &&
        onlineState.question!.text.isNotEmpty) {
      _questionTextCache[onlineState.question!.id] = onlineState.question!.text;
    }

    // Tur sonlarında yerel terk yedeklemesi için tur bilgisini sakla
    if ((onlineState.phase == OnlineMatchPhase.roundEnded ||
            onlineState.phase == OnlineMatchPhase.matchFinished) &&
        onlineState.lastRound != null &&
        onlineState.roundNumber > _lastObservedRoundCount) {
      _lastObservedRoundCount = onlineState.roundNumber;
      _observedRounds.add(
        OnlineRoundRecord(
          questionId: onlineState.question?.id ?? '',
          attempts: onlineState.attempts,
          winnerIsMe: onlineState.lastRound!.draw
              ? null
              : onlineState.lastRound!.winnerIsMe,
          reason: onlineState.lastRound!.reason,
        ),
      );
    }

    final nowLocalMs = _clock.nowMs();
    final MatchPhase mappedPhase;
    switch (onlineState.phase) {
      case OnlineMatchPhase.roundActive:
        mappedPhase = MatchPhase.roundActive;
      case OnlineMatchPhase.roundEnded:
        mappedPhase = MatchPhase.roundEnded;
      case OnlineMatchPhase.matchFinished:
        mappedPhase = MatchPhase.matchFinished;
      case OnlineMatchPhase.unknown:
        mappedPhase = state.matchState?.phase ?? MatchPhase.roundActive;
    }

    final isDraw = onlineState.lastRound?.draw ?? false;
    final int decisiveRounds;
    if (mappedPhase == MatchPhase.roundActive) {
      decisiveRounds = math.max(0, onlineState.roundNumber - 1);
    } else if (isDraw) {
      decisiveRounds = onlineState.myScore + onlineState.opponentScore;
    } else {
      decisiveRounds = math.max(
        onlineState.roundNumber,
        onlineState.myScore + onlineState.opponentScore,
      );
    }

    final Question? currentQuestion = onlineState.question != null
        ? Question(
            id: onlineState.question!.id,
            categoryId: '',
            text: onlineState.question!.text,
            answers: const [],
          )
        : state.matchState?.currentQuestion;

    // Sunucu visibleAttempts kurallarını zaten uyguladığı için yeniden filtreleme yapılmaz;
    // yalnızca görüntü metin temizliği uygulanır.
    final roundAttempts = onlineState.attempts.map((a) {
      final textSource = a.displayText ?? a.text;
      var cleanText = AttemptTextSanitizer.sanitize(textSource);
      cleanText = _textFilter.apply(cleanText);
      return RoundAttemptUiModel(
        playerId: a.mine ? 'me' : 'bot',
        text: cleanText,
        isCorrect: a.result == 'correct',
        isClose: a.result == 'nearMiss' || a.hintShown,
        isRepeated: a.result == 'repeated',
        viaPowerup: a.viaPowerup,
      );
    }).toList();

    final acceptedAnswers = onlineState.attempts
        .where((a) => a.result == 'correct')
        .map((a) {
          final textSource = a.displayText ?? a.text;
          var cleanText = AttemptTextSanitizer.sanitize(textSource);
          cleanText = _textFilter.apply(cleanText);
          return AcceptedAnswerUiModel(
            playerId: a.mine ? 'me' : 'bot',
            display: cleanText,
          );
        })
        .toList();

    final List<RoundRecord> roundHistory;
    if (onlineState.lastRound != null) {
      final lr = onlineState.lastRound!;
      roundHistory = [
        RoundRecord(
          questionId: onlineState.question?.id ?? '',
          starterPlayerId: 'me',
          attempts: onlineState.attempts
              .map(OnlineMatchHistoryMapper.mapAttempt)
              .toList(),
          winnerId: lr.draw ? null : (lr.winnerIsMe ? 'me' : 'bot'),
          reason: OnlineMatchHistoryMapper.mapRoundReason(lr.reason),
        ),
      ];
    } else {
      roundHistory = state.matchState?.roundHistory ?? const [];
    }

    final String? winnerId;
    if (mappedPhase == MatchPhase.matchFinished) {
      if (onlineState.winnerIsMe != null) {
        winnerId = onlineState.winnerIsMe! ? 'me' : 'bot';
      } else {
        winnerId =
            state.matchState?.winnerId ??
            (onlineState.myScore >= onlineState.opponentScore ? 'me' : 'bot');
      }
    } else {
      winnerId = null;
    }

    final extraTimeCfg = onlineState.extraTimePowerup;
    final extraTimeCost = extraTimeCfg?.cost ?? state.extraTimeCost;
    final extraTimeSeconds = extraTimeCfg?.seconds ?? state.extraTimeSeconds;
    final extraTimeRemainingUses =
        extraTimeCfg?.remainingUses ?? state.extraTimeRemainingUses;

    final giveAnswerCfg = onlineState.giveAnswerPowerup;
    final giveAnswerCost = giveAnswerCfg?.cost ?? state.giveAnswerCost;
    final giveAnswerRemainingUses =
        giveAnswerCfg?.remainingUses ?? state.giveAnswerRemainingUses;

    final mappedMatchState = MatchState(
      config: MatchConfig(answerSeconds: onlineState.answerSeconds),
      playerIds: const ['me', 'bot'],
      scores: {'me': onlineState.myScore, 'bot': onlineState.opponentScore},
      decisiveRounds: decisiveRounds,
      totalRoundsPlayed: decisiveRounds,
      phase: mappedPhase,
      currentQuestion: currentQuestion,
      usedAnswerIds: const {},
      turnPlayerId: mappedPhase == MatchPhase.roundActive
          ? (onlineState.turnIsMine ? 'me' : 'bot')
          : null,
      deadlineMs: onlineState.deadlineMs,
      remainingNearMisses: {'me': onlineState.myHintsLeft, 'bot': 0},
      usedQuestionIds: const {},
      currentRoundAttempts: const [],
      roundHistory: roundHistory,
      winnerId: winnerId,
      endedBy: onlineState.endedBy ?? state.matchState?.endedBy,
    );

    final int remainingMs = mappedPhase == MatchPhase.roundActive
        ? onlineState.kalanSureMs(nowLocalMs)
        : 0;

    int transitionRemainingMs = 0;
    int transitionTotalMs = state.roundTransitionTotalMs;
    if (mappedPhase == MatchPhase.roundEnded &&
        onlineState.nextRoundAtMs != null) {
      final estimatedServerNow = nowLocalMs + onlineState.clockOffsetMs;
      transitionRemainingMs = math.max(
        0,
        onlineState.nextRoundAtMs! - estimatedServerNow,
      );
      final totalFromServer =
          onlineState.nextRoundAtMs! - onlineState.serverNowMs;
      if (totalFromServer > 0) {
        transitionTotalMs = totalFromServer;
      }
    }

    final updatedOpponentName = onlineState.opponentName.isNotEmpty
        ? onlineState.opponentName
        : state.opponentName;
    final updatedOpponentFrame = onlineState.opponentFrame;
    final updatedOpponentAvatarId = onlineState.opponentAvatarId;
    final updatedOpponentPhotoUrl =
        onlineState.opponentPhotoUrl ?? state.opponentPhotoUrl;

    final String? nextQText;
    final String? nextQId;
    if (mappedPhase == MatchPhase.roundEnded &&
        onlineState.nextQuestion != null) {
      nextQText = onlineState.nextQuestion!.text;
      nextQId = onlineState.nextQuestion!.id;
    } else {
      nextQText = null;
      nextQId = null;
    }

    // Maç ekranı skor kartı (soru/cevap alanı) skorunun gecikmeli güncellenmesi:
    // Tur sonu ekranı (RoundEndView) gösterilene kadar maç ekranında eski skor gösterilir.
    // Yeni tura geçildiğinde (roundActive) veya ilk tur başında güncel skor gösterilir.
    final Map<String, int> updatedBoardScores;
    if (mappedPhase == MatchPhase.roundActive) {
      if (state.matchState?.phase == MatchPhase.roundEnded ||
          state.boardScores == null) {
        updatedBoardScores = {
          'me': onlineState.myScore,
          'bot': onlineState.opponentScore,
        };
      } else {
        updatedBoardScores = state.boardScores!;
      }
    } else if (mappedPhase == MatchPhase.roundEnded) {
      if (state.boardScores != null) {
        updatedBoardScores = state.boardScores!;
      } else {
        // Yeniden bağlanma senaryosu: lastRound'dan önceki skor hesaplanır
        final lr = onlineState.lastRound;
        final prevMy = (lr != null && lr.winnerIsMe && !lr.draw)
            ? math.max(0, onlineState.myScore - 1)
            : onlineState.myScore;
        final prevOpp = (lr != null && !lr.winnerIsMe && !lr.draw)
            ? math.max(0, onlineState.opponentScore - 1)
            : onlineState.opponentScore;
        updatedBoardScores = {'me': prevMy, 'bot': prevOpp};
      }
    } else {
      updatedBoardScores = state.boardScores ??
          {'me': onlineState.myScore, 'bot': onlineState.opponentScore};
    }

    state = state.copyWith(
      matchState: mappedMatchState,
      boardScores: updatedBoardScores,
      remainingMs: remainingMs,
      opponentName: updatedOpponentName,
      opponentFrame: updatedOpponentFrame,
      opponentAvatarId: updatedOpponentAvatarId,
      opponentPhotoUrl: updatedOpponentPhotoUrl,
      clearOpponentPhotoUrl: updatedOpponentPhotoUrl == null,
      connectionStatus: ConnectionStatus.connected,
      opponentConnected: onlineState.opponentConnected,
      isLoading: false,
      acceptedAnswers: acceptedAnswers,
      roundAttempts: roundAttempts,
      isFinalReveal: false,
      roundTransitionRemainingMs: transitionRemainingMs,
      roundTransitionTotalMs: transitionTotalMs,
      nextQuestionText: nextQText,
      nextQuestionId: nextQId,
      clearNextQuestion: nextQText == null,
      extraTimeCost: extraTimeCost,
      extraTimeSeconds: extraTimeSeconds,
      extraTimeRemainingUses: extraTimeRemainingUses,
      giveAnswerCost: giveAnswerCost,
      giveAnswerRemainingUses: giveAnswerRemainingUses,
    );

    _processOnlineFeedbackEvents(
      onlineState: onlineState,
      mappedPhase: mappedPhase,
      isInitialSnapshot: prevOnlineState == null,
    );
  }

  void _processOnlineFeedbackEvents({
    required OnlineMatchState onlineState,
    required MatchPhase mappedPhase,
    required bool isInitialSnapshot,
  }) {
    final bool isReconnectSync = _wasReconnecting;
    if (_wasReconnecting) {
      _wasReconnecting = false;
    }

    // Yeniden bağlanma veya ilk snapshot senkronizasyonunda geçmiş olaylar
    // yeniden seslendirilmez; 1. tur sesi oturum açılışında zaten çalınmıştır.
    if (isReconnectSync || isInitialSnapshot) {
      _feedbackTracker.markRoundStarted(onlineState.roundNumber);
      _lastProcessedAttemptCount = onlineState.attempts.length;
      _lastProcessedRoundNumber = onlineState.roundNumber;
      _lastProcessedPhase = mappedPhase;
      return;
    }

    final bool roundChanged =
        onlineState.roundNumber != _lastProcessedRoundNumber;
    if (roundChanged) {
      _lastProcessedAttemptCount = 0;
    }

    if (mappedPhase == MatchPhase.roundActive &&
        (roundChanged || _lastProcessedPhase == MatchPhase.roundEnded)) {
      _feedbackTracker.onRoundStart(roundNumber: onlineState.roundNumber);
    }

    if (onlineState.attempts.length > _lastProcessedAttemptCount) {
      for (var i = _lastProcessedAttemptCount;
          i < onlineState.attempts.length;
          i++) {
        final attempt = onlineState.attempts[i];
        if (attempt.result == 'correct') {
          _feedbackTracker.onAnswerResult(
            isMine: attempt.mine,
            isCorrect: true,
          );
        }
      }
    }

    if (mappedPhase == MatchPhase.roundEnded &&
        _lastProcessedPhase != MatchPhase.roundEnded) {
      final lr = onlineState.lastRound;
      final bool? winnerIsMe =
          (lr == null || lr.draw) ? null : lr.winnerIsMe;
      _feedbackTracker.onRoundEnded(
        winnerIsMe: winnerIsMe,
        alsoEndsMatch: false,
      );
    } else if (mappedPhase == MatchPhase.matchFinished &&
        onlineState.endedBy != 'draw_limit_reached' &&
        !state.isVoided) {
      _feedbackTracker.onMatchFinished(
        isDraw: onlineState.winnerIsMe == null,
        winnerIsMe: onlineState.winnerIsMe,
        isVoided: state.isVoided,
      );
    }

    _lastProcessedAttemptCount = onlineState.attempts.length;
    _lastProcessedRoundNumber = onlineState.roundNumber;
    _lastProcessedPhase = mappedPhase;
  }

  void _handleFeedback(OnlineMatchFeedback feedback) {
    final MatchFeedbackType? feedbackType;
    switch (feedback.kind) {
      case 'wrong':
        feedbackType = MatchFeedbackType.wrong;
      case 'alreadySaid':
        feedbackType = MatchFeedbackType.alreadySaid;
      case 'nearMiss':
        feedbackType = MatchFeedbackType.nearMiss;
      case 'ignored':
      default:
        // Cooldown vb. ignored mesajlarında kullanıcıya hata gösterilmez.
        return;
    }

    if (feedbackType == MatchFeedbackType.alreadySaid) {
      _feedbackTracker.onAnswerResult(isMine: true, isRepeated: true);
      final matchedIndex = MatchUiState.findMatchingCorrectAttemptIndex(
        state.displayAttempts,
        feedback.answerDisplay,
      );
      if (matchedIndex != null) {
        state = state.copyWith(
          lastFeedback: feedbackType,
          feedbackDetail: state.displayAttempts[matchedIndex].text,
          feedbackCounter: state.feedbackCounter + 1,
          highlightedAttemptIndex: matchedIndex,
          highlightCounter: state.highlightCounter + 1,
        );
      } else {
        state = state.copyWith(
          lastFeedback: feedbackType,
          clearFeedbackDetail: true,
          feedbackCounter: state.feedbackCounter + 1,
          clearHighlightedAttemptIndex: true,
        );
      }
      return;
    }

    _feedbackTracker.onAnswerResult(
      isMine: true,
      isWrong: feedbackType == MatchFeedbackType.wrong,
      isNearMiss: feedbackType == MatchFeedbackType.nearMiss,
    );

    state = state.copyWith(
      lastFeedback: feedbackType,
      clearFeedbackDetail: true,
      feedbackCounter: state.feedbackCounter + 1,
    );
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

  void _handleFinal(FinalServerMessage finalMsg) {
    try {
      ref.read(presenceControllerProvider.notifier).releaseBusy('online_match');
    } catch (_) {}
    _leaveTimeoutTimer?.cancel();
    _leaveTimeoutTimer = null;
    _cancelTickTimer();

    final isWinner = finalMsg.winnerIsMe;
    final isForfeit = finalMsg.endedBy == 'forfeit';
    final MatchEndReason endReason;
    if (!isForfeit) {
      endReason = MatchEndReason.normal;
    } else {
      if (!isWinner) {
        if (_isLeaving) {
          endReason = MatchEndReason.terk;
        } else if (_wasReconnecting ||
            state.connectionStatus == ConnectionStatus.permanentDisconnected) {
          endReason = MatchEndReason.baglantiKoptu;
        } else {
          endReason = MatchEndReason.baglantiKoptu;
        }
      } else {
        if (_opponentEverDisconnected || !state.opponentConnected) {
          endReason = MatchEndReason.rakipBaglantiKoptu;
        } else {
          endReason = MatchEndReason.rakipTerk;
        }
      }
    }

    _isLeaving = false;

    final finishedAtMs = math.max(
      _clock.nowMs(),
      DateTime.now().millisecondsSinceEpoch,
    );
    final matchId =
        _currentMatchId ?? 'online_${finishedAtMs}_${_random.nextInt(100000)}';
    final resolvedOpponentName =
        (finalMsg.opponentName != null &&
            finalMsg.opponentName!.trim().isNotEmpty)
        ? finalMsg.opponentName!.trim()
        : (state.opponentName.trim().isNotEmpty
              ? state.opponentName.trim()
              : AppStrings.opponent);
    final resolvedOpponentFrame = finalMsg.opponentFrame;
    final resolvedOpponentAvatarId = finalMsg.opponentAvatarId;
    final resolvedOpponentPhotoUrl =
        finalMsg.opponentPhotoUrl ?? state.opponentPhotoUrl;
    final entry = OnlineMatchHistoryMapper.toHistoryEntry(
      finalMessage: finalMsg,
      matchId: matchId,
      opponentName: resolvedOpponentName,
      opponentUid: finalMsg.opponentUid ?? _opponentUid,
      opponentFrame: resolvedOpponentFrame,
      opponentAvatarId: resolvedOpponentAvatarId,
      opponentPhotoUrl: resolvedOpponentPhotoUrl,
      finishedAtMs: finishedAtMs,
      questionTextsById: _questionTextCache,
      endReason: endReason,
      isFriendly: _isFriendly,
    );

    final winnerId = finalMsg.winnerIsMe ? 'me' : 'bot';
    final scores = {'me': finalMsg.myScore, 'bot': finalMsg.opponentScore};

    final prevMatchState = state.matchState;
    final finishedMatchState = MatchState(
      config: prevMatchState?.config ?? const MatchConfig(),
      playerIds: const ['me', 'bot'],
      scores: scores,
      decisiveRounds: finalMsg.myScore + finalMsg.opponentScore,
      totalRoundsPlayed: entry.roundRecords.length,
      phase: MatchPhase.matchFinished,
      currentQuestion: prevMatchState?.currentQuestion,
      usedAnswerIds: const {},
      turnPlayerId: null,
      deadlineMs: 0,
      remainingNearMisses:
          prevMatchState?.remainingNearMisses ?? const {'me': 0, 'bot': 0},
      usedQuestionIds: const {},
      currentRoundAttempts: const [],
      roundHistory: entry.roundRecords,
      winnerId: winnerId,
      endedBy: finalMsg.endedBy,
    );

    final bool canRematch =
        finalMsg.rematchAvailable && !isForfeit && !state.isVoided;

    final preProfile = ref.read(profileProvider);
    final prePending = ref.read(pendingVisualRewardProvider);
    final int preRewardCoins = prePending.displayedCoins(preProfile.coins);
    final int? preRewardEnergy = preProfile.energy != null
        ? prePending.displayedEnergy(preProfile.energy!.current)
        : null;

    state = state.copyWith(
      matchState: finishedMatchState,
      boardScores: scores,
      remainingMs: 0,
      isLoading: false,
      isFinalReveal: false,
      roundTransitionRemainingMs: 0,
      lastSavedMatch: entry,
      summary: MatchSummary(
        scores: scores,
        winnerId: winnerId,
        roundHistory: entry.roundRecords,
      ),
      coinsAwarded: finalMsg.coinsAwarded,
      rewardBreakdown: finalMsg.rewardBreakdown,
      energyBreakdown: finalMsg.energyBreakdown,
      preRewardCoins: preRewardCoins,
      preRewardEnergy: preRewardEnergy,
      unlockedAchievements: finalMsg.unlockedAchievements ?? const [],
      opponentFrame: resolvedOpponentFrame,
      opponentAvatarId: resolvedOpponentAvatarId,
      opponentPhotoUrl: resolvedOpponentPhotoUrl,
      clearOpponentPhotoUrl: resolvedOpponentPhotoUrl == null,
      rematchAvailable: canRematch,
    );

    _feedbackTracker.onMatchFinished(
      isDraw: false,
      winnerIsMe: finalMsg.winnerIsMe,
      isVoided: state.isVoided,
    );

    if (finalMsg.coins != null) {
      unawaited(
        ref.read(profileProvider.notifier).updateCoins(finalMsg.coins!),
      );
    }
    // Maç bittiğinde profil ve mağaza durumunu sunucudan tazele (iade durumları dahil)
    unawaited(ref.read(profileProvider.notifier).syncWithServer());
    ref.invalidate(storeNotifierProvider);
    ref.invalidate(leaderboardNotifierProvider);

    if (!_hasReceivedFinal) {
      _hasReceivedFinal = true;
      _isMatchSaved = true;
      unawaited(_persistHistoryEntry(entry));
    }
  }

  Future<void> _persistHistoryEntry(MatchHistoryEntry entry) async {
    try {
      final isForfeit = entry.endType == MatchEndType.forfeit;
      if (kDebugMode) {
        debugPrint(
          '[history] kayıt istendi (kaynak: ${isForfeit ? 'forfeit' : 'online'}, sebep: ${entry.endReason.name})',
        );
      }
      final repo = ref.read(matchHistoryRepositoryProvider);
      await repo.add(entry);
      ref.invalidate(matchHistoryProvider);
      if (kDebugMode) {
        debugPrint('[history] liste yenilendi');
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[history] yazma HATASI: ${e.runtimeType}: ${_shortErrorMessage(e)}',
        );
      }
    }
  }

  void _handleVoided() {
    if (kDebugMode) {
      debugPrint(
        '[MatchDiag] exit_event mid=${_shortMid(_currentMatchId)} type=voided elapsedMs=${_clock.nowMs() - _matchStartMs}',
      );
    }
    try {
      ref.read(presenceControllerProvider.notifier).releaseBusy('online_match');
    } catch (_) {}
    _cancelAllTimers();
    final client = _client;
    _client = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    if (client != null) {
      unawaited(client.close());
    }

    state = state.copyWith(isLoading: false, isVoided: true);
  }

  void _saveLocalDisconnectLoss() {
    if (_isMatchSaved) return;
    _isMatchSaved = true;

    final finishedAtMs = math.max(
      _clock.nowMs(),
      DateTime.now().millisecondsSinceEpoch,
    );
    final matchId =
        _currentMatchId ?? 'online_${finishedAtMs}_${_random.nextInt(100000)}';
    final lastOnline = _lastOnlineState;
    final myScore = state.matchState?.scores['me'] ?? lastOnline?.myScore ?? 0;
    final opponentScore =
        state.matchState?.scores['bot'] ?? lastOnline?.opponentScore ?? 0;

    final rounds = List<OnlineRoundRecord>.from(_observedRounds);
    if (lastOnline != null &&
        lastOnline.phase == OnlineMatchPhase.roundActive &&
        lastOnline.question != null) {
      rounds.add(
        OnlineRoundRecord(
          questionId: lastOnline.question!.id,
          attempts: lastOnline.attempts,
          winnerIsMe: false,
          reason: 'timeout',
        ),
      );
    }

    final roundRecords = <RoundRecord>[];
    final roundQuestionTexts = <String>[];
    for (var i = 0; i < rounds.length; i++) {
      final r = rounds[i];
      roundRecords.add(OnlineMatchHistoryMapper.mapRoundRecord(r, i));
      roundQuestionTexts.add(
        _questionTextCache[r.questionId] ?? AppStrings.defaultQuestionText,
      );
    }

    final entry = MatchHistoryEntry(
      id: matchId,
      matchId: _currentMatchId,
      opponentName: state.opponentName.isNotEmpty
          ? state.opponentName
          : AppStrings.opponent,
      opponentUid: _opponentUid,
      finishedAtMs: finishedAtMs,
      myScore: myScore,
      opponentScore: opponentScore,
      result: MatchResult.lose,
      endType: MatchEndType.forfeit,
      endReason: MatchEndReason.baglantiKoptu,
      forfeitedPlayerId: 'me',
      roundRecords: roundRecords,
      roundQuestionTexts: roundQuestionTexts,
      botlaOynandi: false,
      isFinal: false,
      isFriendly: _isFriendly,
    );

    state = state.copyWith(lastSavedMatch: entry);
    unawaited(_persistHistoryEntry(entry));
  }

  void _handleDisconnected(DisconnectReason reason, {int? closeCode}) {
    if (reason == DisconnectReason.rematchStarted) {
      // Rövanş başladı, eski oda soketi beklenen şekilde kapandı. Hata üretme.
      return;
    }

    // Maç zaten tamamlandıysa maç sonu ekranını bozma
    if (state.matchState?.phase == MatchPhase.matchFinished) {
      return;
    }

    // Terk sonucu bekleniyorsa veya voided ise kopma olayını yok say
    if (_isLeaving || state.isVoided) {
      return;
    }

    if (reason == DisconnectReason.permanent ||
        reason == DisconnectReason.replaced) {
      if (kDebugMode) {
        debugPrint(
          '[MatchDiag] exit_event mid=${_shortMid(_currentMatchId)} type=${reason.name} code=$closeCode elapsedMs=${_clock.nowMs() - _matchStartMs}',
        );
      }
      _cancelAllTimers();
      final client = _client;
      _client = null;
      unawaited(_subscription?.cancel());
      _subscription = null;
      if (client != null) {
        unawaited(client.close());
      }

      final isReplaced = reason == DisconnectReason.replaced;

      if (reason == DisconnectReason.permanent && !_isMatchSaved) {
        _saveLocalDisconnectLoss();
      }

      state = state.copyWith(
        isLoading: false,
        connectionStatus: ConnectionStatus.permanentDisconnected,
        isDisconnectedPermanent: true,
        isDisconnectedReplaced: isReplaced,
      );
    }
  }

  void _handlePowerupAck(PowerupAckServerMessage ack) {
    if (ack.success) {
      if (ack.coins != null) {
        unawaited(ref.read(profileProvider.notifier).updateCoins(ack.coins!));
      }
      if (ack.powerupType == 'give_answer') {
        state = state.copyWith(
          isUsingPowerup: false,
          giveAnswerRemainingUses: ack.remainingUses ?? 0,
        );
      } else {
        int? newRemainingMs;
        if (ack.deadlineMs != null && _lastOnlineState != null) {
          final estimatedServerNow =
              _clock.nowMs() + _lastOnlineState!.clockOffsetMs;
          newRemainingMs = math.max(0, ack.deadlineMs! - estimatedServerNow);
        }
        state = state.copyWith(
          isUsingPowerup: false,
          extraTimeRemainingUses: ack.remainingUses ?? 0,
          remainingMs: newRemainingMs ?? state.remainingMs,
        );
      }
    } else {
      final String errorMsg;
      if (ack.powerupType == 'give_answer') {
        switch (ack.code) {
          case 'temporary_error':
            errorMsg = AppStrings.powerupTemporaryError;
          case 'not_enough_coins':
            errorMsg = AppStrings.notEnoughCoinsForGiveAnswer(
              state.giveAnswerCost ??
                  ref.read(economyConfigProvider).powerups.giveAnswerCost,
            );
          case 'already_used':
            errorMsg = AppStrings.giveAnswerAlreadyUsed;
          case 'not_your_turn':
            errorMsg = AppStrings.notYourTurnGiveAnswer;
          case 'no_answers_left':
            errorMsg = AppStrings.noAnswersLeft;
          case 'round_not_active':
          case 'not_allowed_in_match_type':
          default:
            errorMsg = AppStrings.giveAnswerGenericError;
        }
      } else {
        switch (ack.code) {
          case 'temporary_error':
            errorMsg = AppStrings.powerupTemporaryError;
          case 'not_enough_coins':
            errorMsg = AppStrings.notEnoughCoinsForExtraTime(
              state.extraTimeCost ??
                  ref.read(economyConfigProvider).powerups.extraTimeCost,
            );
          case 'already_used':
            errorMsg = AppStrings.extraTimeAlreadyUsed;
          case 'not_your_turn':
            errorMsg = AppStrings.notYourTurnPowerup;
          case 'round_not_active':
            errorMsg = AppStrings.powerupGenericError;
          default:
            errorMsg = ack.message?.isNotEmpty == true
                ? ack.message!
                : AppStrings.powerupGenericError;
        }
      }
      state = state.copyWith(
        isUsingPowerup: false,
        powerupErrorNotice: errorMsg,
        powerupErrorCounter: state.powerupErrorCounter + 1,
      );
      if (ack.code == 'account_deleted') {
        ref.read(accountDeletedHandlerProvider)();
      }
    }
  }

  void _handleOpponentPowerup(OpponentPowerupServerMessage msg) {
    _opponentBannerTimer?.cancel();
    final bannerText = msg.seconds == 5
        ? AppStrings.opponentUsedExtraTime
        : AppStrings.opponentUsedExtraTimeSec(msg.seconds);
    state = state.copyWith(opponentExtraTimeBanner: bannerText);
    _opponentBannerTimer = Timer(const Duration(seconds: 2), () {
      state = state.copyWith(clearOpponentExtraTimeBanner: true);
    });
  }

  @override
  void useExtraTime() {
    if (state.isUsingPowerup) return;
    if ((state.extraTimeRemainingUses ?? 0) <= 0) return;
    if (!state.isMyTurn) return;

    state = state.copyWith(isUsingPowerup: true);
    final sent = _client?.usePowerup('extra_time') ?? false;
    if (!sent) {
      state = state.copyWith(
        isUsingPowerup: false,
        powerupErrorNotice: AppStrings.powerupTemporaryError,
        powerupErrorCounter: state.powerupErrorCounter + 1,
      );
    }
  }

  @override
  void useGiveAnswer() {
    if (state.isUsingPowerup) return;
    if ((state.giveAnswerRemainingUses ?? 0) <= 0) return;
    if (!state.isMyTurn) return;

    state = state.copyWith(isUsingPowerup: true);
    final sent = _client?.usePowerup('give_answer') ?? false;
    if (!sent) {
      state = state.copyWith(
        isUsingPowerup: false,
        powerupErrorNotice: AppStrings.powerupTemporaryError,
        powerupErrorCounter: state.powerupErrorCounter + 1,
      );
    }
  }

  @override
  void submit(String text) {
    final sanitized = AttemptTextSanitizer.sanitize(text);
    if (sanitized.isEmpty) return;

    final match = state.matchState;
    if (match == null || match.phase != MatchPhase.roundActive) return;
    if (match.turnPlayerId != 'me') return;

    _client?.submit(sanitized);
  }

  @override
  void leaveMatch() {
    if (_isLeaving ||
        _isMatchSaved ||
        state.matchState?.phase == MatchPhase.matchFinished) {
      return;
    }

    _isLeaving = true;
    unawaited(_client?.leave());

    _leaveTimeoutTimer?.cancel();
    void onLeaveTimeout() {
      if (_isMatchSaved) {
        return;
      }
      _synthesizeLocalForfeit();
    }

    if (_injectedTimerFactory != null) {
      _leaveTimeoutTimer = _injectedTimerFactory(
        leaveTimeoutDuration,
        onLeaveTimeout,
      );
    } else {
      _leaveTimeoutTimer = Timer(leaveTimeoutDuration, onLeaveTimeout);
    }
  }

  void _synthesizeLocalForfeit() {
    _leaveTimeoutTimer?.cancel();
    _leaveTimeoutTimer = null;
    _cancelTickTimer();

    final lastOnline = _lastOnlineState;
    final rounds = List<OnlineRoundRecord>.from(_observedRounds);
    if (lastOnline != null &&
        lastOnline.phase == OnlineMatchPhase.roundActive &&
        lastOnline.question != null) {
      rounds.add(
        OnlineRoundRecord(
          questionId: lastOnline.question!.id,
          attempts: lastOnline.attempts,
          winnerIsMe: false,
          reason: 'forfeit',
        ),
      );
    }

    final myScore = state.matchState?.scores['me'] ?? lastOnline?.myScore ?? 0;
    final opponentScore =
        state.matchState?.scores['bot'] ?? lastOnline?.opponentScore ?? 0;

    final syntheticFinal = FinalServerMessage(
      rounds: rounds,
      myScore: myScore,
      opponentScore: opponentScore,
      winnerIsMe: false,
      endedBy: 'forfeit',
    );

    _handleFinal(syntheticFinal);

    final client = _client;
    _client = null;
    unawaited(_subscription?.cancel());
    _subscription = null;
    if (client != null) {
      unawaited(client.close());
    }
  }

  void _startTickTimer() {
    _cancelTickTimer();
    _tickTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final onlineState = _lastOnlineState;
      final match = state.matchState;
      if (onlineState == null || match == null) return;

      final nowLocalMs = _clock.nowMs();

      // Yalnızca görüntü amaçlı geri sayım güncellemesi; zaman aşımına sunucu karar verir.
      if (match.phase == MatchPhase.roundActive) {
        final remaining = onlineState.kalanSureMs(nowLocalMs);
        if (remaining != state.remainingMs) {
          state = state.copyWith(remainingMs: remaining);
        }
        _feedbackTracker.onTick(
          phase: match.phase,
          isMyTurn: match.turnPlayerId == 'me',
          remainingMs: remaining,
          isPaused: false,
        );
      } else if (match.phase == MatchPhase.roundEnded &&
          onlineState.nextRoundAtMs != null) {
        final estimatedServerNow = nowLocalMs + onlineState.clockOffsetMs;
        final transitionRemaining = math.max(
          0,
          onlineState.nextRoundAtMs! - estimatedServerNow,
        );
        if (transitionRemaining != state.roundTransitionRemainingMs) {
          state = state.copyWith(
            roundTransitionRemainingMs: transitionRemaining,
          );
        }
      }
    });
  }

  void _cancelTickTimer() {
    _tickTimer?.cancel();
    _tickTimer = null;
  }

  void _cancelAllTimers() {
    _cancelTickTimer();
    _cancelInitialStateWatchdog();
    _leaveTimeoutTimer?.cancel();
    _leaveTimeoutTimer = null;
    _opponentBannerTimer?.cancel();
    _opponentBannerTimer = null;
  }

  void _cleanupSession() {
    try {
      ref.read(presenceControllerProvider.notifier).releaseBusy('online_match');
    } catch (_) {}
    _cancelAllTimers();
    _wasReconnecting = false;
    _opponentEverDisconnected = false;
    _hasReceivedFinal = false;
    _currentMatchId = null;
    _opponentUid = null;
    if (_isObserverRegistered) {
      WidgetsBinding.instance.removeObserver(this);
      _isObserverRegistered = false;
    }
    final sub = _subscription;
    _subscription = null;
    if (sub != null) {
      unawaited(sub.cancel());
    }
    final client = _client;
    _client = null;
    if (client != null) {
      unawaited(client.close());
    }
  }

  @override
  void dispose() {
    _cleanupSession();
  }
}
