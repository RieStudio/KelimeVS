import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/config/server_config.dart';
import '../domain/models/online_match_state.dart';
import '../domain/models/online_messages.dart';
import 'auth_token_provider.dart';
import 'websocket_connector.dart';

/// Maç bağlantısının kopma nedenleri.
enum DisconnectReason {
  /// 25 saniyelik yeniden bağlanma penceresi doldu.
  permanent,

  /// Aynı hesap başka bir cihazdan/sekmeden bağlandı (kod 4000).
  replaced,

  /// İstemci tarafından kasıtlı olarak kapatıldı (close/leave).
  closed,

  /// Rövanş maçı başladı; sunucu eski soketi beklenen şekilde kapattı (kod 1000 / rematch_started).
  rematchStarted,

  /// Beklenmeyen bir ağ hatası.
  error,
}

/// Canlı maç odası olaylarının temel sınıfı.
sealed class OnlineMatchEvent {
  const OnlineMatchEvent();
}

/// Maç odasına başarıyla bağlanıldı.
class OnlineMatchConnected extends OnlineMatchEvent {
  const OnlineMatchConnected();

  @override
  String toString() => 'OnlineMatchConnected()';
}

/// Bağlantı koptu ve yeniden bağlanmaya çalışılıyor.
class OnlineMatchReconnecting extends OnlineMatchEvent {
  const OnlineMatchReconnecting();

  @override
  String toString() => 'OnlineMatchReconnecting()';
}

/// Canlı maç durumu güncellendi (`state`).
class OnlineMatchStateUpdate extends OnlineMatchEvent {
  final OnlineMatchState state;

  const OnlineMatchStateUpdate(this.state);

  @override
  String toString() =>
      'OnlineMatchStateUpdate(phase: ${state.phase}, round: ${state.roundNumber})';
}

/// Hamle geribildirimi alındı (`feedback`).
class OnlineMatchFeedback extends OnlineMatchEvent {
  final String kind;
  final String? reason;
  final String? answerDisplay;

  const OnlineMatchFeedback({
    required this.kind,
    this.reason,
    this.answerDisplay,
  });

  @override
  String toString() =>
      'OnlineMatchFeedback(kind: $kind, reason: $reason, answerDisplay: $answerDisplay)';
}

/// Maç bitti ve özet raporu geldi (`final`).
class OnlineMatchFinal extends OnlineMatchEvent {
  final FinalServerMessage result;

  const OnlineMatchFinal(this.result);

  @override
  String toString() =>
      'OnlineMatchFinal(winnerIsMe: ${result.winnerIsMe}, endedBy: ${result.endedBy})';
}

/// Maç iptal edildi (`voided`).
class OnlineMatchVoided extends OnlineMatchEvent {
  final String reason;

  const OnlineMatchVoided({required this.reason});

  @override
  String toString() => 'OnlineMatchVoided(reason: $reason)';
}

/// Bağlantı koptu.
class OnlineMatchDisconnected extends OnlineMatchEvent {
  final DisconnectReason reason;
  final int? closeCode;
  final String? closeReason;

  const OnlineMatchDisconnected(
    this.reason, {
    this.closeCode,
    this.closeReason,
  });

  @override
  String toString() =>
      'OnlineMatchDisconnected(reason: $reason, closeCode: $closeCode, closeReason: $closeReason)';
}

/// Rövanş kabulü sonrası yeni maç oluşturuldu bildirimi (`matched`).
class OnlineMatchMatched extends OnlineMatchEvent {
  final MatchedServerMessage message;

  const OnlineMatchMatched(this.message);

  @override
  String toString() =>
      'OnlineMatchMatched(matchId: ${message.matchId}, opponentName: ${message.opponentName})';
}

/// Sunucudan hata mesajı geldi.
class OnlineMatchError extends OnlineMatchEvent {
  final String message;

  const OnlineMatchError(this.message);

  @override
  String toString() => 'OnlineMatchError(message: $message)';
}

/// Güçlendirici yanıtı geldi (`powerup_ack`).
class OnlineMatchPowerupAck extends OnlineMatchEvent {
  final PowerupAckServerMessage message;

  const OnlineMatchPowerupAck(this.message);

  @override
  String toString() => 'OnlineMatchPowerupAck(success: ${message.success})';
}

/// Rakip oyuncunun güçlendirici kullandığı bildirimi (`opponent_powerup`).
class OnlineMatchOpponentPowerup extends OnlineMatchEvent {
  final OpponentPowerupServerMessage message;

  const OnlineMatchOpponentPowerup(this.message);

  @override
  String toString() => 'OnlineMatchOpponentPowerup(seconds: ${message.seconds})';
}

/// Canlı maç odası (`/ws/match/:matchId`) protokolünü yürüten istemci.
class OnlineMatchClient {
  final WebSocketConnector _connector;
  final AuthTokenProvider _tokenProvider;
  final String? _customServerWsUrl;
  final Duration _connectTimeout;
  final Duration _cooldownDuration;
  final Duration _maxReconnectDuration;
  final List<Duration>? _reconnectDelays;
  final int Function() _clock;
  final Future<void> Function(Duration)? _customDelayFunction;

  final StreamController<OnlineMatchEvent> _controller =
      StreamController<OnlineMatchEvent>.broadcast(sync: true);

  String? _currentMatchId;
  WebSocketConnection? _connection;
  StreamSubscription<dynamic>? _subscription;

  bool _isClosed = false;
  bool _isReconnecting = false;
  bool _isPaused = false;
  Timer? _reconnectDelayTimer;
  Completer<void>? _delayCompleter;
  Completer<void>? _resumeCompleter;
  int _lastSubmitTimeMs = 0;
  int? _reconnectStartTimeMs;
  int _reconnectAttempt = 0;

  /// İstemcinin şu anda yeniden bağlanma sürecinde olup olmadığı.
  bool get isReconnecting => _isReconnecting;

  /// WebSocket bağlantısının aktif olup olmadığı.
  bool get isConnected => _connection != null;

  /// Sunucu tarafı bağlantı kopması zaman aşımı 30 saniyedir (GDD 3.2, disconnectTimeoutMs).
  /// İstemci tarafında 35 saniye beklenmesinin nedeni:
  /// Sunucunun 30 sn'lik Durable Object alarmının tetiklenip maçı hükmen sonlandırmasına
  /// ve istemcinin bu kararı (final mesajını) alabilmesine fırsat tanımaktır.
  /// Böylece sunucu kararı kesinleşmeden istemci erken kopma üretmez.
  static const Duration defaultMaxReconnectDuration = Duration(seconds: 35);

  OnlineMatchClient({
    WebSocketConnector? connector,
    AuthTokenProvider? tokenProvider,
    String? serverWsUrl,
    this._connectTimeout = const Duration(seconds: 8),
    this._cooldownDuration = const Duration(milliseconds: 600),
    this._maxReconnectDuration = defaultMaxReconnectDuration,
    this._reconnectDelays,
    int Function()? clock,
    Future<void> Function(Duration)? delayFunction,
  })  : _connector = connector ?? const IoWebSocketConnector(),
        _tokenProvider = tokenProvider ?? FirebaseAuthTokenProvider(),
        _customServerWsUrl = serverWsUrl,
        _clock = clock ?? (() => DateTime.now().millisecondsSinceEpoch),
        _customDelayFunction = delayFunction;

  /// Maç olay akışı.
  Stream<OnlineMatchEvent> get events => _controller.stream;

  static String _shortMid(String? id) {
    if (id == null || id.isEmpty) return 'none';
    return id.length <= 8 ? id : id.substring(0, 8);
  }

  /// Belirtilen maça bağlanır.
  Future<void> connect(String matchId) async {
    _currentMatchId = matchId;
    _isClosed = false;
    _reconnectStartTimeMs = null;
    _reconnectAttempt = 0;

    final ok = await _performConnect();
    if (ok && !_isClosed) {
      await sync();
    } else if (!ok && !_isClosed && !_isReconnecting) {
      unawaited(_scheduleReconnection());
    }
  }

  Future<bool> _performConnect() async {
    if (_isClosed || _currentMatchId == null) return false;

    final connectStartMs = _clock();

    // 1. Token al
    final String? token;
    try {
      token = await _tokenProvider.getIdToken().timeout(_connectTimeout);
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[MatchDiag] connect_fail mid=${_shortMid(_currentMatchId)} stage=token errType=${e.runtimeType} elapsedMs=${_clock() - connectStartMs}',
        );
      }
      if (!_isClosed && !_isReconnecting) {
        _emit(OnlineMatchError('Token alınamadı: $e'));
      }
      return false;
    }

    if (_isClosed) return false;

    if (token == null || token.isEmpty) {
      if (kDebugMode) {
        debugPrint(
          '[MatchDiag] connect_fail mid=${_shortMid(_currentMatchId)} stage=token errType=EmptyToken elapsedMs=${_clock() - connectStartMs}',
        );
      }
      if (!_isClosed && !_isReconnecting) {
        _emit(const OnlineMatchError('Kimlik jetonu bulunamadı.'));
      }
      return false;
    }

    // 2. WebSocket URL ve başlıklar
    final url = _customServerWsUrl != null
        ? ServerConfig.joinUrl(
            ServerConfig.toWebSocketUrl(_customServerWsUrl),
            ServerConfig.matchWsPath(_currentMatchId!),
          )
        : ServerConfig.matchWsUrl(_currentMatchId!);

    final headers = {'Authorization': 'Bearer $token'};

    try {
      final conn = await _connector.connect(
        url,
        headers: headers,
        timeout: _connectTimeout,
      );

      if (_isClosed) {
        await conn.close();
        return false;
      }

      _connection = conn;
      _subscription = conn.stream.listen(
        _handleIncomingMessage,
        onError: _handleStreamError,
        onDone: _handleStreamDone,
      );

      if (kDebugMode) {
        debugPrint(
          '[MatchDiag] connect_ok mid=${_shortMid(_currentMatchId)} elapsedMs=${_clock() - connectStartMs}',
        );
      }
      _emit(const OnlineMatchConnected());
      _reconnectStartTimeMs = null;
      _reconnectAttempt = 0;
      return true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[MatchDiag] connect_fail mid=${_shortMid(_currentMatchId)} stage=ws errType=${e.runtimeType} elapsedMs=${_clock() - connectStartMs}',
        );
      }
      if (!_isClosed && !_isReconnecting) {
        _emit(OnlineMatchError('Bağlantı kurulamadı: $e'));
      }
      return false;
    }
  }

  void _handleIncomingMessage(dynamic raw) {
    if (_isClosed) return;

    final msg = parseServerMessage(raw, receivedLocalMs: _clock());
    if (msg is StateServerMessage) {
      _emit(OnlineMatchStateUpdate(msg.state));
    } else if (msg is FeedbackServerMessage) {
      _emit(OnlineMatchFeedback(
        kind: msg.kind,
        reason: msg.reason,
        answerDisplay: msg.answerDisplay,
      ));
    } else if (msg is FinalServerMessage) {
      _emit(OnlineMatchFinal(msg));
    } else if (msg is VoidedServerMessage) {
      _emit(OnlineMatchVoided(reason: msg.reason));
    } else if (msg is PowerupAckServerMessage) {
      _emit(OnlineMatchPowerupAck(msg));
    } else if (msg is OpponentPowerupServerMessage) {
      _emit(OnlineMatchOpponentPowerup(msg));
    } else if (msg is ErrorServerMessage) {
      _emit(OnlineMatchError(msg.code));
    } else if (msg is MatchedServerMessage) {
      _emit(OnlineMatchMatched(msg));
    }
  }

  void _handleStreamError(Object error) {
    if (_isClosed) return;
    _onConnectionLost();
  }

  void _handleStreamDone() {
    if (_isClosed) return;

    final code = _connection?.closeCode;
    final reason = _connection?.closeReason;

    // Kod 4000: Aynı hesap başka bir yerden bağlandı, kesinlikle tekrar bağlanma
    if (code == 4000) {
      _emit(OnlineMatchDisconnected(
        DisconnectReason.replaced,
        closeCode: code,
        closeReason: reason,
      ));
      unawaited(_cleanupConnection());
      return;
    }

    // Kod 1000 + "rematch_started": Rövanş başladı, eski oda soketi beklenen şekilde kapandı
    if (code == 1000 &&
        (reason == 'rematch_started' || reason?.contains('rematch') == true)) {
      _emit(OnlineMatchDisconnected(
        DisconnectReason.rematchStarted,
        closeCode: code,
        closeReason: reason,
      ));
      unawaited(_cleanupConnection());
      return;
    }

    _onConnectionLost();
  }

  void _onConnectionLost() {
    if (_isClosed || _isReconnecting) return;
    _scheduleReconnection();
  }

  Future<void> _scheduleReconnection() async {
    if (_isClosed) return;
    _isReconnecting = true;
    _emit(const OnlineMatchReconnecting());
    await _cleanupConnection();

    final now = _clock();
    _reconnectStartTimeMs ??= now;

    while (!_isClosed) {
      if (_isPaused) {
        final resumeCompleter = Completer<void>();
        _resumeCompleter = resumeCompleter;
        await resumeCompleter.future;
        _resumeCompleter = null;
        if (_isClosed) {
          _isReconnecting = false;
          return;
        }
      }

      final currentNow = _clock();
      final elapsed = currentNow - _reconnectStartTimeMs!;

      if (elapsed >= _maxReconnectDuration.inMilliseconds) {
        // 25 sn doldu, kalıcı kopma bildir
        _isReconnecting = false;
        _emit(const OnlineMatchDisconnected(DisconnectReason.permanent));
        return;
      }

      // Üstel gecikme hesapla: 500ms, 1s, 2s, 4s ...
      final Duration delay;
      if (_reconnectDelays != null && _reconnectDelays.isNotEmpty) {
        final idx = min(_reconnectAttempt, _reconnectDelays.length - 1);
        delay = _reconnectDelays[idx];
      } else {
        final delayMs = 500 * (1 << min(_reconnectAttempt, 5));
        delay = Duration(milliseconds: delayMs);
      }

      // 25 saniyeyi aşmayacak şekilde gecikmeyi sınırla
      final remainingWindow = _maxReconnectDuration.inMilliseconds - elapsed;
      final actualDelay = delay.inMilliseconds > remainingWindow
          ? Duration(milliseconds: remainingWindow)
          : delay;

      if (actualDelay.inMilliseconds > 0) {
        final delayCompleter = Completer<void>();
        _delayCompleter = delayCompleter;
        if (_customDelayFunction != null) {
          await Future.any([
            _customDelayFunction(actualDelay),
            delayCompleter.future,
          ]);
        } else {
          _reconnectDelayTimer?.cancel();
          _reconnectDelayTimer = Timer(actualDelay, () {
            if (!delayCompleter.isCompleted) {
              delayCompleter.complete();
            }
          });
          await delayCompleter.future;
          _reconnectDelayTimer?.cancel();
          _reconnectDelayTimer = null;
        }
        _delayCompleter = null;
      }

      if (_isClosed) {
        _isReconnecting = false;
        return;
      }

      if (_isPaused) {
        continue;
      }

      final success = await _performConnect();
      if (success) {
        _isReconnecting = false;
        // Yeniden bağlanınca güncel durumu almak için "sync" gönder
        await sync();
        return;
      }

      _reconnectAttempt++;
    }

    _isReconnecting = false;
  }

  /// Uygulama arka plana geçtiğinde (paused/inactive) çağrılır.
  ///
  /// Maç terk edilmez (leave gönderilmez), sunucu maçı odada yürütmeye devam eder.
  /// Arka planda geçen süre 25 saniyelik yerel yeniden bağlanma penceresini tüketmez.
  void handleAppPaused() {
    if (_isClosed) return;
    _isPaused = true;
  }

  /// Uygulama öne geldiğinde (resumed) çağrılır.
  ///
  /// - Bağlantı hâlâ açıksa: hemen bir `sync` isteği gönderilir.
  /// - Bağlantı kopmuşsa: backoff beklemesini beklemeden DERHAL yeniden bağlanma tetiklenir
  ///   (backoff sayacı sıfırlanır, 25 sn pencere resumed anından itibaren sıfırdan başlar).
  Future<void> handleAppResumed() async {
    if (_isClosed) return;
    _isPaused = false;
    _resumeCompleter?.complete();
    _resumeCompleter = null;

    if (_connection != null && !_isReconnecting) {
      await sync();
    } else {
      _reconnectAttempt = 0;
      _reconnectStartTimeMs = _clock();
      _delayCompleter?.complete();
      _delayCompleter = null;

      if (!_isReconnecting) {
        unawaited(_scheduleReconnection());
      }
    }
  }

  /// Cevap gönderir.
  ///
  /// Cooldown (en az 600 ms) aşılmamışsa veya bağlantı yoksa false döner.
  bool submit(String text) {
    if (_isClosed || _connection == null) return false;

    final now = _clock();
    if (now - _lastSubmitTimeMs < _cooldownDuration.inMilliseconds) {
      // Hız sınırı (cooldown): erken çağrı sessizce yok sayılır
      return false;
    }

    final sanitized = sanitizeSubmitText(text);
    if (sanitized.isEmpty) return false;

    _lastSubmitTimeMs = now;
    try {
      _connection!.send(createSubmitMessage(sanitized));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Maçtan çıkma isteği gönderir (forfeit).
  Future<void> leave() async {
    if (_isClosed || _connection == null) return;
    try {
      _connection!.send(createLeaveMessage());
    } catch (_) {}
  }

  /// Durum senkronizasyonu talebi (`sync`) gönderir.
  Future<void> sync() async {
    if (_isClosed || _connection == null) return;
    try {
      _connection!.send(createSyncMessage());
    } catch (_) {}
  }

  /// Güçlendirici kullanma isteği (`use_powerup`) gönderir.
  bool usePowerup(String type) {
    if (_isClosed || _connection == null) return false;
    try {
      _connection!.send(createUsePowerupMessage(type));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Bağlantıyı istemci tarafından kasıtlı olarak kapatır; otomatik yeniden bağlanma YAPILMAZ.
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    _isReconnecting = false;
    _isPaused = false;
    _reconnectDelayTimer?.cancel();
    _reconnectDelayTimer = null;
    if (_delayCompleter != null && !_delayCompleter!.isCompleted) {
      _delayCompleter!.complete();
    }
    _delayCompleter = null;
    if (_resumeCompleter != null && !_resumeCompleter!.isCompleted) {
      _resumeCompleter!.complete();
    }
    _resumeCompleter = null;

    await _cleanupConnection();
    _emit(const OnlineMatchDisconnected(DisconnectReason.closed));
  }

  void _emit(OnlineMatchEvent event) {
    if (!_controller.isClosed) {
      _controller.add(event);
    }
  }

  Future<void> _cleanupConnection() async {
    try {
      await _subscription?.cancel();
    } catch (_) {}
    _subscription = null;

    try {
      await _connection?.close();
    } catch (_) {}
    _connection = null;
  }

  /// Tüm kaynakları temizler ve akışı kapatır.
  Future<void> dispose() async {
    await close();
    await _controller.close();
  }
}
