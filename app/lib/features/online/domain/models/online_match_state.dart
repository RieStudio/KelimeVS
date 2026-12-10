// Saf Dart - Flutter veya harici paket bağımlılığı yoktur.

import '../../../../core/utils/avatar_ids.dart';
import '../../../../core/utils/photo_url_helper.dart';

/// Canlı maç fazı.
enum OnlineMatchPhase {
  roundActive,
  roundEnded,
  matchFinished,
  unknown;

  static OnlineMatchPhase fromString(String? value) {
    switch (value) {
      case 'roundActive':
        return OnlineMatchPhase.roundActive;
      case 'roundEnded':
        return OnlineMatchPhase.roundEnded;
      case 'matchFinished':
        return OnlineMatchPhase.matchFinished;
      default:
        return OnlineMatchPhase.unknown;
    }
  }
}

/// İstemciye gelen tek bir deneme / cevap balonu.
class OnlineAttempt {
  final bool mine;
  final String text;
  final String result; // 'correct', 'repeated', 'wrong', 'nearMiss', 'timeout'
  final bool hintShown;
  final String? displayText;
  final bool viaPowerup;

  const OnlineAttempt({
    required this.mine,
    required this.text,
    required this.result,
    this.hintShown = false,
    this.displayText,
    this.viaPowerup = false,
  });

  factory OnlineAttempt.fromJson(Map<String, dynamic> json) {
    return OnlineAttempt(
      mine: json['mine'] as bool? ?? false,
      text: json['text'] as String? ?? '',
      result: json['result'] as String? ?? 'wrong',
      hintShown: json['hintShown'] as bool? ?? false,
      displayText: json['displayText'] as String?,
      viaPowerup: json['viaPowerup'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'mine': mine,
    'text': text,
    'result': result,
    if (hintShown) 'hintShown': true,
    if (displayText != null) 'displayText': displayText,
    if (viaPowerup) 'viaPowerup': true,
  };
}

/// Soru bilgisi.
class OnlineQuestion {
  final String id;
  final String text;

  const OnlineQuestion({required this.id, required this.text});

  factory OnlineQuestion.fromJson(Map<String, dynamic> json) {
    return OnlineQuestion(
      id: json['id'] as String? ?? '',
      text: json['text'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'text': text};
}

/// Son tur özeti.
class OnlineLastRound {
  final bool winnerIsMe;
  final bool draw;
  final String reason;

  const OnlineLastRound({
    required this.winnerIsMe,
    required this.draw,
    required this.reason,
  });

  factory OnlineLastRound.fromJson(Map<String, dynamic> json) {
    return OnlineLastRound(
      winnerIsMe: json['winnerIsMe'] as bool? ?? false,
      draw: json['draw'] as bool? ?? false,
      reason: json['reason'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'winnerIsMe': winnerIsMe,
    'draw': draw,
    'reason': reason,
  };
}

/// Güçlendirici konfigürasyon ve kullanım bilgisi.
class OnlinePowerupConfig {
  final int cost;
  final int seconds;
  final int remainingUses;

  const OnlinePowerupConfig({
    required this.cost,
    required this.seconds,
    required this.remainingUses,
  });

  factory OnlinePowerupConfig.fromJson(Map<String, dynamic> json) {
    return OnlinePowerupConfig(
      cost: (json['cost'] as num?)?.toInt() ?? 30,
      seconds: (json['seconds'] as num?)?.toInt() ?? 5,
      remainingUses: (json['remainingUses'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Cevap Ver (give_answer) güçlendirici konfigürasyon ve kullanım bilgisi.
class OnlineGiveAnswerPowerupConfig {
  final int cost;
  final int remainingUses;

  const OnlineGiveAnswerPowerupConfig({
    required this.cost,
    required this.remainingUses,
  });

  factory OnlineGiveAnswerPowerupConfig.fromJson(Map<String, dynamic> json) {
    return OnlineGiveAnswerPowerupConfig(
      cost: (json['cost'] as num?)?.toInt() ?? 60,
      remainingUses: (json['remainingUses'] as num?)?.toInt() ?? 1,
    );
  }
}

/// Sunucu durum mesajının (`state`) güçlü tipli modeli.
class OnlineMatchState {
  final int serverNowMs;
  final int receivedLocalMs;
  final OnlineMatchPhase phase;
  final int roundNumber;
  final int myScore;
  final int opponentScore;
  final OnlineQuestion? question;
  final OnlineQuestion? nextQuestion;
  final bool turnIsMine;
  final int deadlineMs;
  final int myHintsLeft;
  final List<OnlineAttempt> attempts;
  final String opponentName;
  final String opponentFrame;
  final String opponentAvatarId;
  final String? opponentPhotoUrl;
  final bool opponentConnected;
  final String? endedBy;
  final bool? winnerIsMe;
  final OnlineLastRound? lastRound;
  final int? nextRoundAtMs;
  final int answerSeconds;
  final OnlinePowerupConfig? extraTimePowerup;
  final OnlineGiveAnswerPowerupConfig? giveAnswerPowerup;

  const OnlineMatchState({
    required this.serverNowMs,
    required this.receivedLocalMs,
    required this.phase,
    required this.roundNumber,
    required this.myScore,
    required this.opponentScore,
    this.question,
    this.nextQuestion,
    required this.turnIsMine,
    required this.deadlineMs,
    required this.myHintsLeft,
    required this.attempts,
    required this.opponentName,
    this.opponentFrame = 'classic',
    this.opponentAvatarId = AvatarIds.defaultId,
    this.opponentPhotoUrl,
    required this.opponentConnected,
    this.endedBy,
    this.winnerIsMe,
    this.lastRound,
    this.nextRoundAtMs,
    this.answerSeconds = 20,
    this.extraTimePowerup,
    this.giveAnswerPowerup,
  });

  /// Sunucu saati ile istemcinin yerel saati arasındaki fark:
  /// serverNowMs = receivedLocalMs + clockOffsetMs
  int get clockOffsetMs => serverNowMs - receivedLocalMs;

  /// Güçlendirici ve tur süresinden türetilen dinamik tavan (ms).
  int get maxAllowedDurationMs {
    final extraSec = extraTimePowerup?.seconds ?? 0;
    return (answerSeconds + extraSec) * 1000;
  }

  /// Verilen yerel zamana göre ([nowLocalMs]) kalan hamle süresini (milisaniye)
  /// sunucu saat sapmasını ([clockOffsetMs]) hesaba katarak hesaplar.
  /// Tur süresi üst sınırı [maxDurationMs] (varsayılan: [maxAllowedDurationMs]) ile 0 arasında sınırlandırılır (clamp).
  int kalanSureMs(int nowLocalMs, {int? maxDurationMs}) {
    final limit = maxDurationMs ?? maxAllowedDurationMs;
    final estimatedServerNow = nowLocalMs + clockOffsetMs;
    final remaining = deadlineMs - estimatedServerNow;
    if (remaining <= 0) return 0;
    return remaining > limit ? limit : remaining;
  }

  /// [kalanSureMs] için takma ad.
  int remainingDeadlineMs(int nowLocalMs, {int? maxDurationMs}) =>
      kalanSureMs(nowLocalMs, maxDurationMs: maxDurationMs);

  factory OnlineMatchState.fromJson(
    Map<String, dynamic> json, {
    int? receivedLocalMs,
  }) {
    final serverNow = (json['serverNowMs'] as num?)?.toInt() ?? 0;
    final localTime = receivedLocalMs ?? DateTime.now().millisecondsSinceEpoch;

    final scoresMap = json['scores'] as Map<String, dynamic>?;
    final myScore = (scoresMap?['me'] as num?)?.toInt() ?? 0;
    final oppScore = (scoresMap?['opponent'] as num?)?.toInt() ?? 0;

    final qMap = json['question'] as Map<String, dynamic>?;
    final question = qMap != null ? OnlineQuestion.fromJson(qMap) : null;

    final nextQMap = json['nextQuestion'] as Map<String, dynamic>?;
    final nextQuestion =
        nextQMap != null ? OnlineQuestion.fromJson(nextQMap) : null;

    final attemptsList = (json['attempts'] as List<dynamic>?)
            ?.map((e) => OnlineAttempt.fromJson(e as Map<String, dynamic>))
            .toList() ??
        const [];

    final lastRoundMap = json['lastRound'] as Map<String, dynamic>?;
    final lastRound =
        lastRoundMap != null ? OnlineLastRound.fromJson(lastRoundMap) : null;

    final ansSec = (json['answerSeconds'] as num?)?.toInt() ?? 20;
    final powerupsMap = json['powerups'] as Map<String, dynamic>?;
    final extraTimeMap = powerupsMap?['extraTime'] as Map<String, dynamic>?;
    final extraTimePowerup = extraTimeMap != null
        ? OnlinePowerupConfig.fromJson(extraTimeMap)
        : null;
    final giveAnswerMap = powerupsMap?['giveAnswer'] as Map<String, dynamic>?;
    final giveAnswerPowerup = giveAnswerMap != null
        ? OnlineGiveAnswerPowerupConfig.fromJson(giveAnswerMap)
        : null;

    return OnlineMatchState(
      serverNowMs: serverNow,
      receivedLocalMs: localTime,
      phase: OnlineMatchPhase.fromString(json['phase'] as String?),
      roundNumber: (json['roundNumber'] as num?)?.toInt() ?? 1,
      myScore: myScore,
      opponentScore: oppScore,
      question: question,
      nextQuestion: nextQuestion,
      turnIsMine: json['turnIsMine'] as bool? ?? false,
      deadlineMs: (json['deadlineMs'] as num?)?.toInt() ?? 0,
      myHintsLeft: (json['myHintsLeft'] as num?)?.toInt() ?? 0,
      attempts: attemptsList,
      opponentName: json['opponentName'] as String? ?? '',
      opponentFrame: json['opponentFrame'] as String? ?? 'classic',
      opponentAvatarId: AvatarIds.normalize(json['opponentAvatarId'] as String?),
      opponentPhotoUrl:
          PhotoUrlHelper.sanitize(json['opponentPhotoUrl'] as String?),
      opponentConnected: json['opponentConnected'] as bool? ?? false,
      endedBy: json['endedBy'] as String?,
      winnerIsMe: json['winnerIsMe'] as bool?,
      lastRound: lastRound,
      nextRoundAtMs: (json['nextRoundAtMs'] as num?)?.toInt(),
      answerSeconds: ansSec,
      extraTimePowerup: extraTimePowerup,
      giveAnswerPowerup: giveAnswerPowerup,
    );
  }
}

