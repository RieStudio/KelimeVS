import '../domain/energy_breakdown.dart';
import '../domain/history/match_history_entry.dart';
import '../domain/match/match_events.dart';
import '../domain/match/match_state.dart';
import '../domain/reward_breakdown.dart';
import '../domain/text_normalizer.dart';

class MatchSummary {
  final Map<String, int> scores;
  final String winnerId;
  final List<RoundRecord> roundHistory;

  const MatchSummary({
    required this.scores,
    required this.winnerId,
    required this.roundHistory,
  });
}

class AcceptedAnswerUiModel {
  final String playerId;
  final String display;

  const AcceptedAnswerUiModel({
    required this.playerId,
    required this.display,
  });
}

class RoundAttemptUiModel {
  final String playerId;
  final String text;
  final bool isCorrect;
  final bool isClose;
  final bool isRepeated;
  final bool viaPowerup;

  const RoundAttemptUiModel({
    required this.playerId,
    required this.text,
    required this.isCorrect,
    this.isClose = false,
    this.isRepeated = false,
    this.viaPowerup = false,
  });
}

enum MatchFeedbackType {
  wrong,
  alreadySaid,
  nearMiss,
}

enum ConnectionStatus {
  connected,
  reconnecting,
  permanentDisconnected,
}

class MatchUiState {
  final MatchState? matchState;
  final int remainingMs;
  final List<MatchEvent> recentEvents;
  final int eventCounter;
  final String myPlayerId;
  final String opponentName;
  final String opponentFrame;
  final MatchSummary? summary;
  final bool isLoading;
  final String? errorMessage;
  final List<AcceptedAnswerUiModel> acceptedAnswers;
  final List<RoundAttemptUiModel> roundAttempts;
  final MatchFeedbackType? lastFeedback;
  final String? feedbackDetail;
  final int feedbackCounter;
  final int? highlightedAttemptIndex;
  final int highlightCounter;
  final bool isFinalReveal;
  final int roundTransitionRemainingMs;
  final int roundTransitionTotalMs;
  final String? nextQuestionText;
  final String? nextQuestionId;
  final MatchHistoryEntry? lastSavedMatch;
  final ConnectionStatus connectionStatus;
  final bool opponentConnected;
  final bool isVoided;
  final bool isDisconnectedPermanent;
  final bool isDisconnectedReplaced;
  final int? coinsAwarded;
  final RewardBreakdown? rewardBreakdown;
  final EnergyBreakdown? energyBreakdown;
  final int? preRewardCoins;
  final int? preRewardEnergy;
  final int? preRewardCoins;
  final int? preRewardEnergy;
  final int? preRewardCoins;
  final int? preRewardEnergy;
  final List<String> unlockedAchievements;
  final bool isFriendly;
  final int? extraTimeCost;
  final int? extraTimeSeconds;
  final int? extraTimeRemainingUses;
  final int? giveAnswerCost;
  final int? giveAnswerRemainingUses;
  final String? opponentExtraTimeBanner;
  final bool isUsingPowerup;
  final String? powerupErrorNotice;
  final int powerupErrorCounter;
  final bool isPaused;
  final Map<String, int>? boardScores;
  final bool rematchAvailable;

  const MatchUiState({
    this.matchState,
    this.remainingMs = 0,
    this.recentEvents = const [],
    this.eventCounter = 0,
    this.myPlayerId = 'me',
    this.opponentName = '',
    this.opponentFrame = 'classic',
    this.summary,
    this.isLoading = false,
    this.errorMessage,
    this.acceptedAnswers = const [],
    this.roundAttempts = const [],
    this.lastFeedback,
    this.feedbackDetail,
    this.feedbackCounter = 0,
    this.highlightedAttemptIndex,
    this.highlightCounter = 0,
    this.isFinalReveal = false,
    this.roundTransitionRemainingMs = 0,
    this.roundTransitionTotalMs = 3500,
    this.nextQuestionText,
    this.nextQuestionId,
    this.lastSavedMatch,
    this.connectionStatus = ConnectionStatus.connected,
    this.opponentConnected = true,
    this.isVoided = false,
    this.isDisconnectedPermanent = false,
    this.isDisconnectedReplaced = false,
    this.coinsAwarded,
    this.rewardBreakdown,
    this.energyBreakdown,
    this.preRewardCoins,
    this.preRewardEnergy,
    this.preRewardCoins,
    this.preRewardEnergy,
    this.preRewardCoins,
    this.preRewardEnergy,
    this.unlockedAchievements = const [],
    this.isFriendly = false,
    this.extraTimeCost,
    this.extraTimeSeconds,
    this.extraTimeRemainingUses,
    this.giveAnswerCost,
    this.giveAnswerRemainingUses,
    this.opponentExtraTimeBanner,
    this.isUsingPowerup = false,
    this.powerupErrorNotice,
    this.powerupErrorCounter = 0,
    this.isPaused = false,
    this.boardScores,
    this.rematchAvailable = false,
  });

  ConnectionStatus get kendiBaglanti => connectionStatus;
  bool get rakipBagli => opponentConnected;

  /// Maç ekranındaki (soru/cevap alanı) oyuncu kartlarında gösterilecek skor.
  /// Tur bittiğinde, tur sonu ekranı çıkana kadar önceki turun skorunu korur;
  /// yeni tura geçildiğinde güncel skor gösterilir.
  Map<String, int> get displayedScores =>
      boardScores ?? matchState?.scores ?? const {'me': 0, 'bot': 0};

  /// Güçlendirici ve tur süresinden türetilen dinamik tavan saniye (varsayılan: 20).
  ///
  /// Turun standart tavanı [base] süresidir (örn. 20 sn). Kullanıcı henüz ek süre
  /// kullanmamışken (veya sıra rakipteyken) tavan yapay olarak [extraTimeSeconds] kadar artırılmaz;
  /// aksi takdirde henüz ek süre basılmamış tur başında süre çubuğu %100 yerine
  /// base / (base + extra) oranından (örn. 20 / 25 = %80) başlar.
  /// Yalnızca kalan süre tur temel süresini aştığında (örn. tur başında ek süre basıldığında)
  /// tavan süre kalan saniyeye dinamik genişler.
  int get maxAllowedSeconds {
    final base = matchState?.config.answerSeconds ?? 20;
    final remainingSec = (remainingMs / 1000).ceil();
    return remainingSec > base ? remainingSec : base;
  }

  bool get isMyTurn =>
      matchState?.phase == MatchPhase.roundActive &&
      matchState?.turnPlayerId == myPlayerId;

  bool get isMatchFinished =>
      matchState?.phase == MatchPhase.matchFinished;
  bool get isRoundActive => matchState?.phase == MatchPhase.roundActive;
  bool get isRoundEnded =>
      matchState?.phase == MatchPhase.roundEnded;

  List<RoundAttemptUiModel> get displayAttempts {
    final list = roundAttempts.isNotEmpty
        ? roundAttempts
        : acceptedAnswers
            .map((a) => RoundAttemptUiModel(
                  playerId: a.playerId,
                  text: a.display,
                  isCorrect: true,
                ))
            .toList();
    if (isRoundActive) {
      return list.where((a) => !a.isRepeated).toList();
    }
    return list;
  }

  /// Görünür [displayAttempts] içinde [answerDisplay] ile eşleşen doğru (`isCorrect`)
  /// balonun indeksini döner (önce birebir, sonra normalize karşılaştırma; birden fazlaysa en sonuncusu).
  /// Eşleşme yoksa `null` döner.
  static int? findMatchingCorrectAttemptIndex(
    List<RoundAttemptUiModel> displayAttempts,
    String? answerDisplay,
  ) {
    if (answerDisplay == null) return null;
    final trimmed = answerDisplay.trim();
    if (trimmed.isEmpty) return null;

    for (int i = displayAttempts.length - 1; i >= 0; i--) {
      final attempt = displayAttempts[i];
      if (attempt.isCorrect && attempt.text == trimmed) {
        return i;
      }
    }

    final normalizedTarget = TextNormalizer.normalize(trimmed);
    if (normalizedTarget.isEmpty) return null;

    for (int i = displayAttempts.length - 1; i >= 0; i--) {
      final attempt = displayAttempts[i];
      if (attempt.isCorrect &&
          TextNormalizer.normalize(attempt.text) == normalizedTarget) {
        return i;
      }
    }

    return null;
  }

  MatchUiState copyWith({
    MatchState? matchState,
    int? remainingMs,
    List<MatchEvent>? recentEvents,
    int? eventCounter,
    String? myPlayerId,
    String? opponentName,
    String? opponentFrame,
    MatchSummary? summary,
    bool? isLoading,
    String? errorMessage,
    List<AcceptedAnswerUiModel>? acceptedAnswers,
    List<RoundAttemptUiModel>? roundAttempts,
    MatchFeedbackType? lastFeedback,
    String? feedbackDetail,
    bool clearFeedbackDetail = false,
    int? feedbackCounter,
    int? highlightedAttemptIndex,
    bool clearHighlightedAttemptIndex = false,
    int? highlightCounter,
    bool? isFinalReveal,
    int? roundTransitionRemainingMs,
    int? roundTransitionTotalMs,
    String? nextQuestionText,
    String? nextQuestionId,
    bool clearNextQuestion = false,
    MatchHistoryEntry? lastSavedMatch,
    ConnectionStatus? connectionStatus,
    bool? opponentConnected,
    bool? isVoided,
    bool? isDisconnectedPermanent,
    bool? isDisconnectedReplaced,
    int? coinsAwarded,
    bool clearCoinsAwarded = false,
    RewardBreakdown? rewardBreakdown,
    bool clearRewardBreakdown = false,
    EnergyBreakdown? energyBreakdown,
    bool clearEnergyBreakdown = false,
    int? preRewardCoins,
    int? preRewardEnergy,
    int? preRewardCoins,
    int? preRewardEnergy,
    int? preRewardCoins,
    int? preRewardEnergy,
    List<String>? unlockedAchievements,
    bool? isFriendly,
    int? extraTimeCost,
    int? extraTimeSeconds,
    int? extraTimeRemainingUses,
    int? giveAnswerCost,
    int? giveAnswerRemainingUses,
    String? opponentExtraTimeBanner,
    bool clearOpponentExtraTimeBanner = false,
    bool? isUsingPowerup,
    String? powerupErrorNotice,
    int? powerupErrorCounter,
    bool? isPaused,
    Map<String, int>? boardScores,
    bool clearBoardScores = false,
    bool? rematchAvailable,
  }) {
    return MatchUiState(
      matchState: matchState ?? this.matchState,
      remainingMs: remainingMs ?? this.remainingMs,
      recentEvents: recentEvents ?? this.recentEvents,
      eventCounter: eventCounter ?? this.eventCounter,
      myPlayerId: myPlayerId ?? this.myPlayerId,
      opponentName: opponentName ?? this.opponentName,
      opponentFrame: opponentFrame ?? this.opponentFrame,
      summary: summary ?? this.summary,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage ?? this.errorMessage,
      acceptedAnswers: acceptedAnswers ?? this.acceptedAnswers,
      roundAttempts: roundAttempts ?? this.roundAttempts,
      lastFeedback: lastFeedback ?? this.lastFeedback,
      feedbackDetail: clearFeedbackDetail
          ? null
          : (feedbackDetail ?? this.feedbackDetail),
      feedbackCounter: feedbackCounter ?? this.feedbackCounter,
      highlightedAttemptIndex: clearHighlightedAttemptIndex
          ? null
          : (highlightedAttemptIndex ?? this.highlightedAttemptIndex),
      highlightCounter: highlightCounter ?? this.highlightCounter,
      isFinalReveal: isFinalReveal ?? this.isFinalReveal,
      roundTransitionRemainingMs:
          roundTransitionRemainingMs ?? this.roundTransitionRemainingMs,
      roundTransitionTotalMs:
          roundTransitionTotalMs ?? this.roundTransitionTotalMs,
      nextQuestionText: clearNextQuestion
          ? null
          : (nextQuestionText ?? this.nextQuestionText),
      nextQuestionId: clearNextQuestion
          ? null
          : (nextQuestionId ?? this.nextQuestionId),
      lastSavedMatch: lastSavedMatch ?? this.lastSavedMatch,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      opponentConnected: opponentConnected ?? this.opponentConnected,
      isVoided: isVoided ?? this.isVoided,
      isDisconnectedPermanent:
          isDisconnectedPermanent ?? this.isDisconnectedPermanent,
      isDisconnectedReplaced:
          isDisconnectedReplaced ?? this.isDisconnectedReplaced,
      coinsAwarded: clearCoinsAwarded
          ? null
          : (coinsAwarded ?? this.coinsAwarded),
      rewardBreakdown: clearRewardBreakdown
          ? null
          : (rewardBreakdown ?? this.rewardBreakdown),
      energyBreakdown: clearEnergyBreakdown
          ? null
          : (energyBreakdown ?? this.energyBreakdown),
      preRewardCoins: clearCoinsAwarded
          ? null
          : (preRewardCoins ?? this.preRewardCoins),
      preRewardEnergy: clearEnergyBreakdown
          ? null
          : (preRewardEnergy ?? this.preRewardEnergy),
      preRewardCoins: clearCoinsAwarded
          ? null
          : (preRewardCoins ?? this.preRewardCoins),
      preRewardEnergy: clearEnergyBreakdown
          ? null
          : (preRewardEnergy ?? this.preRewardEnergy),
      preRewardCoins: clearCoinsAwarded
          ? null
          : (preRewardCoins ?? this.preRewardCoins),
      preRewardEnergy: clearEnergyBreakdown
          ? null
          : (preRewardEnergy ?? this.preRewardEnergy),
      unlockedAchievements:
          unlockedAchievements ?? this.unlockedAchievements,
      isFriendly: isFriendly ?? this.isFriendly,
      extraTimeCost: extraTimeCost ?? this.extraTimeCost,
      extraTimeSeconds: extraTimeSeconds ?? this.extraTimeSeconds,
      extraTimeRemainingUses:
          extraTimeRemainingUses ?? this.extraTimeRemainingUses,
      giveAnswerCost: giveAnswerCost ?? this.giveAnswerCost,
      giveAnswerRemainingUses:
          giveAnswerRemainingUses ?? this.giveAnswerRemainingUses,
      opponentExtraTimeBanner: clearOpponentExtraTimeBanner
          ? null
          : (opponentExtraTimeBanner ?? this.opponentExtraTimeBanner),
      isUsingPowerup: isUsingPowerup ?? this.isUsingPowerup,
      powerupErrorNotice: powerupErrorNotice ?? this.powerupErrorNotice,
      powerupErrorCounter: powerupErrorCounter ?? this.powerupErrorCounter,
      isPaused: isPaused ?? this.isPaused,
      // clearBoardScores=true ise sıfırla (yeni maç başlarken kullanılır),
      // aksi hâlde verilen değeri al, o da null ise mevcut değeri koru.
      boardScores: clearBoardScores ? null : (boardScores ?? this.boardScores),
      rematchAvailable: rematchAvailable ?? this.rematchAvailable,
    );
  }
}

