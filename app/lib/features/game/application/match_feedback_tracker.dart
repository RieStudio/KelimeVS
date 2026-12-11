import 'dart:async';

import '../../../core/audio/feedback_service.dart';
import '../domain/match/match_state.dart';

/// Solo ve çevrimiçi (ranked/dostluk) maç oturumları için ortak ses ve
/// titreşim koordinatörü.
///
/// - Cevap sonuçlarını (kendi/rakip, doğru/yanlış/yakın/tekrar) tek yerden
///   [GameSoundEvent] olaylarına eşler.
/// - Son 5 saniye geri sayım tikini yalnızca sıra oyuncudayken ve saniye
///   başına en fazla bir kez tetikler.
/// - Tur sonu aynı zamanda maçı bitiriyorsa tur sesini bastırır; maç sonu
///   sesinin oturum başına yalnızca bir kez çalmasını güvenceye alır.
class MatchFeedbackTracker {
  final FeedbackService Function() _readFeedback;

  bool _matchEndPlayed = false;
  int? _lastTickSecond;
  int? _lastRoundStartRound;

  MatchFeedbackTracker(this._readFeedback);

  /// Yeni bir maç başladığında oturum bayraklarını sıfırlar.
  void reset() {
    _matchEndPlayed = false;
    _lastTickSecond = null;
    _lastRoundStartRound = null;
  }

  /// Canlı gelen bir cevap sonucunu ses/titreşim olayına dönüştürür.
  void onAnswerResult({
    required bool isMine,
    bool isCorrect = false,
    bool isWrong = false,
    bool isNearMiss = false,
    bool isRepeated = false,
  }) {
    if (isCorrect) {
      // Cevap kabul edildiğinde kalan süre tikleri durur.
      _lastTickSecond = null;
      _play(isMine ? GameSoundEvent.correct : GameSoundEvent.opponentCorrect);
      return;
    }
    if (!isMine) return;

    if (isNearMiss) {
      _play(GameSoundEvent.near);
    } else if (isRepeated) {
      _play(GameSoundEvent.repeated);
    } else if (isWrong) {
      _play(GameSoundEvent.wrong);
    }
  }

  /// Aktif turdaki kalan süreyi izleyerek son 5 saniyede saniye başına
  /// bir kez `tick` tetikler.
  void onTick({
    required MatchPhase? phase,
    required bool isMyTurn,
    required int remainingMs,
    bool isPaused = false,
  }) {
    if (phase != MatchPhase.roundActive ||
        !isMyTurn ||
        isPaused ||
        remainingMs <= 0) {
      _lastTickSecond = null;
      return;
    }

    final remainingSec = (remainingMs / 1000).ceil();
    if (remainingSec <= 5 && remainingSec >= 1) {
      if (_lastTickSecond != remainingSec) {
        _lastTickSecond = remainingSec;
        _play(GameSoundEvent.tick);
      }
    } else {
      _lastTickSecond = null;
    }
  }

  /// Yeni tur başladığında çağrılır.
  ///
  /// [roundNumber] verilirse aynı tur için ikinci kez tetiklenmesini engeller.
  void onRoundStart({int? roundNumber}) {
    if (roundNumber != null && _lastRoundStartRound == roundNumber) {
      return;
    }
    if (roundNumber != null) {
      _lastRoundStartRound = roundNumber;
    }
    _lastTickSecond = null;
    _play(GameSoundEvent.roundStart);
  }

  /// Yeniden bağlanma veya maç ortası snapshot senkronizasyonunda mevcut turun
  /// zaten başladığını ses çalmadan işaretler.
  void markRoundStarted(int roundNumber) {
    _lastRoundStartRound = roundNumber;
  }

  /// Tur bittiğinde çağrılır.
  ///
  /// [alsoEndsMatch] `true` ise tur sesi çalınmaz; yalnızca maç sonu sesi çalar.
  void onRoundEnded({
    required bool? winnerIsMe,
    required bool alsoEndsMatch,
  }) {
    _lastTickSecond = null;
    if (alsoEndsMatch || winnerIsMe == null) return;
    _play(winnerIsMe ? GameSoundEvent.roundWin : GameSoundEvent.roundLose);
  }

  /// Maç sona erdiğinde çağrılır; oturum boyunca yalnızca bir kez çalar.
  void onMatchFinished({
    required bool isDraw,
    required bool? winnerIsMe,
    bool isVoided = false,
  }) {
    _lastTickSecond = null;
    if (isVoided || _matchEndPlayed) return;
    _matchEndPlayed = true;

    if (isDraw || winnerIsMe == null) {
      _play(GameSoundEvent.matchDraw);
    } else if (winnerIsMe) {
      _play(GameSoundEvent.matchWin);
    } else {
      _play(GameSoundEvent.matchLose);
    }
  }

  void _play(GameSoundEvent event) {
    try {
      unawaited(_readFeedback().play(event));
    } catch (_) {
      // Ses/titreşim hatası maç akışını kesmemeli.
    }
  }
}
