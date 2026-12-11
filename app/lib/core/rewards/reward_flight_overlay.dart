import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/profile/application/profile_notifier.dart';
import '../audio/feedback_provider.dart';
import '../audio/feedback_service.dart';
import '../widgets/coin_icon.dart';
import '../widgets/energy_icon.dart';
import 'reward_target_registry.dart';

/// Kök Overlay üzerinde ekrandan bağımsız çalışan jeton/enerji uçuş animasyonu.
///
/// - Kaynak ekran (ör. MatchEndView veya DailyCalendarDialog) kapansa bile uçuş
///   yarıda kesilmez.
/// - Her karede [RewardTargetRegistry] üzerinden aktif hedef dikdörtgenini okur;
///   hedef geçici olarak yoksa son bilinen konuma doğru uçar.
/// - Hedef [targetMissingTimeout] (varsayılan 2 sn) boyunca hiç bulunamazsa
///   uçuş sonlandırılır ve bu uçuşa ait bekleyen fark temizlenir.
/// - Birden fazla eşzamanlı uçuş desteklenir: her uçuş yalnızca kendi payını
///   düşer/serbest bırakır.
/// - Uygulama arka plana giderse bekleyen fark anında temizlenir ve uçuş biter.
class RewardFlightOverlay {
  static const Duration defaultDuration = Duration(milliseconds: 760);
  static const Duration defaultTargetMissingTimeout = Duration(seconds: 2);
  static const int maxCoinSoundsPerFlight = 6;
  static const int maxEnergySoundsPerFlight = 4;

  static FeedbackService? _resolveFeedbackService({
    FeedbackService? explicit,
    BuildContext? context,
    OverlayState? overlay,
  }) {
    if (explicit != null) return explicit;
    final ctx = (context != null && context.mounted)
        ? context
        : (overlay != null && overlay.mounted ? overlay.context : null);
    if (ctx == null) return null;
    try {
      return ProviderScope.containerOf(ctx, listen: false)
          .read(feedbackServiceProvider);
    } catch (_) {
      return null;
    }
  }

  static Offset? centerOfKey(GlobalKey? key) {
    final ctx = key?.currentContext;
    if (ctx == null || !ctx.mounted) return null;
    final ro = ctx.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize || ro.size.isEmpty) {
      return null;
    }
    final center = ro.localToGlobal(ro.size.center(Offset.zero));
    if (!center.dx.isFinite || !center.dy.isFinite) return null;
    return center;
  }

  /// Uçuşu kök Overlay'de başlatır.
  ///
  /// Başlatılamazsa (animasyonlar kapalı, overlay yok, kaynak yok veya hedef
  /// hiç yoksa) bu uçuşa ait bekleyen farkı anında serbest bırakır.
  static bool launch({
    BuildContext? context,
    OverlayState? overlay,
    required PendingVisualRewardNotifier pendingNotifier,
    required RewardTargetRegistry targetRegistry,
    required int coins,
    required int energy,
    Offset? Function()? coinSourceResolver,
    Offset? Function()? energySourceResolver,
    Offset? fallbackSourceOffset,
    Offset? fallbackEnergySourceOffset,
    GlobalKey? fallbackCoinTargetKey,
    GlobalKey? fallbackEnergyTargetKey,
    Duration initialDelay = Duration.zero,
    Duration duration = defaultDuration,
    Duration targetMissingTimeout = defaultTargetMissingTimeout,
    bool? disableAnimations,
    bool isVisible = true,
    FeedbackService? feedbackService,
  }) {
    final safeCoins = coins > 0 ? coins : 0;
    final safeEnergy = energy > 0 ? energy : 0;
    if (safeCoins == 0 && safeEnergy == 0) return false;

    final animationsDisabled = disableAnimations ??
        (context != null && context.mounted
            ? MediaQuery.disableAnimationsOf(context)
            : false);

    final resolvedFeedback = _resolveFeedbackService(
      explicit: feedbackService,
      context: context,
      overlay: overlay,
    );

    final initialCoinSource = coinSourceResolver?.call() ?? fallbackSourceOffset;
    final initialEnergySource = energySourceResolver?.call() ??
        fallbackEnergySourceOffset ??
        initialCoinSource;

    if (!isVisible ||
        animationsDisabled ||
        (safeCoins > 0 && initialCoinSource == null) ||
        (safeCoins == 0 && safeEnergy > 0 && initialEnergySource == null)) {
      pendingNotifier.release(coins: safeCoins, energy: safeEnergy);
      if (isVisible && animationsDisabled && resolvedFeedback != null) {
        if (safeCoins > 0) {
          unawaited(resolvedFeedback.play(GameSoundEvent.coin));
        }
        if (safeEnergy > 0) {
          unawaited(resolvedFeedback.play(GameSoundEvent.energy));
        }
      }
      return false;
    }

    final resolvedOverlay = overlay ??
        (context != null && context.mounted
            ? Overlay.maybeOf(context, rootOverlay: true)
            : null);
    if (resolvedOverlay == null || !resolvedOverlay.mounted) {
      pendingNotifier.release(coins: safeCoins, energy: safeEnergy);
      return false;
    }

    final activeCoinRect = safeCoins > 0
        ? targetRegistry.resolveCoinTargetRect(fallbackKey: fallbackCoinTargetKey)
        : null;
    final activeEnergyRect = safeEnergy > 0
        ? targetRegistry.resolveEnergyTargetRect(
            fallbackKey: fallbackEnergyTargetKey,
          )
        : null;

    final initialCoinTarget = activeCoinRect?.center ??
        (safeCoins > 0 ? targetRegistry.lastKnownCoinTarget : null);
    final initialEnergyTarget = activeEnergyRect?.center ??
        (safeEnergy > 0 ? targetRegistry.lastKnownEnergyTarget : null);

    // Eğer hiç hedef bilinmiyorsa (ör. bağımsız dialog testi, hiç CoinPill yok)
    // bekleyen farkı anında temizle.
    final canFlyCoins = safeCoins > 0 && initialCoinTarget != null;
    final canFlyEnergy = safeEnergy > 0 && initialEnergyTarget != null;

    if (!canFlyCoins && !canFlyEnergy) {
      pendingNotifier.release(coins: safeCoins, energy: safeEnergy);
      return false;
    }

    // Uçulamayacak kısmı (ör. enerji hedefi yokken enerjiyi) hemen serbest bırak.
    final releaseCoinsNow = canFlyCoins ? 0 : safeCoins;
    final releaseEnergyNow = canFlyEnergy ? 0 : safeEnergy;
    if (releaseCoinsNow > 0 || releaseEnergyNow > 0) {
      pendingNotifier.release(coins: releaseCoinsNow, energy: releaseEnergyNow);
    }

    final flightCoins = canFlyCoins ? safeCoins : 0;
    final flightEnergy = canFlyEnergy ? safeEnergy : 0;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _RewardFlightOverlayWidget(
        targetRegistry: targetRegistry,
        pendingNotifier: pendingNotifier,
        totalCoins: flightCoins,
        totalEnergy: flightEnergy,
        coinSourceResolver: coinSourceResolver,
        energySourceResolver: energySourceResolver,
        initialCoinSource: initialCoinSource ?? initialEnergySource!,
        initialEnergySource: initialEnergySource ?? initialCoinSource!,
        initialCoinTarget: initialCoinTarget,
        initialEnergyTarget: initialEnergyTarget,
        fallbackCoinTargetKey: fallbackCoinTargetKey,
        fallbackEnergyTargetKey: fallbackEnergyTargetKey,
        initialDelay: initialDelay,
        duration: duration,
        targetMissingTimeout: targetMissingTimeout,
        feedbackService: resolvedFeedback,
        onComplete: () {
          targetRegistry.unregisterFlightEntry(entry);
          if (entry.mounted) {
            entry.remove();
          }
        },
      ),
    );

    try {
      resolvedOverlay.insert(entry);
      targetRegistry.registerFlightEntry(entry);
      return true;
    } catch (_) {
      targetRegistry.unregisterFlightEntry(entry);
      pendingNotifier.release(coins: flightCoins, energy: flightEnergy);
      return false;
    }
  }
}

class _FlightParticle {
  final int index;
  final bool isEnergy;
  final int amount;
  final double startFraction;
  final double endFraction;
  final Offset start;
  final double spreadX;
  final double arcLift;
  bool delivered = false;

  _FlightParticle({
    required this.index,
    required this.isEnergy,
    required this.amount,
    required this.startFraction,
    required this.endFraction,
    required this.start,
    required this.spreadX,
    required this.arcLift,
  });
}

class _RewardFlightOverlayWidget extends StatefulWidget {
  final RewardTargetRegistry targetRegistry;
  final PendingVisualRewardNotifier pendingNotifier;
  final int totalCoins;
  final int totalEnergy;
  final Offset? Function()? coinSourceResolver;
  final Offset? Function()? energySourceResolver;
  final Offset initialCoinSource;
  final Offset initialEnergySource;
  final Offset? initialCoinTarget;
  final Offset? initialEnergyTarget;
  final GlobalKey? fallbackCoinTargetKey;
  final GlobalKey? fallbackEnergyTargetKey;
  final Duration initialDelay;
  final Duration duration;
  final Duration targetMissingTimeout;
  final FeedbackService? feedbackService;
  final VoidCallback onComplete;

  const _RewardFlightOverlayWidget({
    required this.targetRegistry,
    required this.pendingNotifier,
    required this.totalCoins,
    required this.totalEnergy,
    required this.coinSourceResolver,
    required this.energySourceResolver,
    required this.initialCoinSource,
    required this.initialEnergySource,
    required this.initialCoinTarget,
    required this.initialEnergyTarget,
    required this.fallbackCoinTargetKey,
    required this.fallbackEnergyTargetKey,
    required this.initialDelay,
    required this.duration,
    required this.targetMissingTimeout,
    this.feedbackService,
    required this.onComplete,
  });

  @override
  State<_RewardFlightOverlayWidget> createState() =>
      _RewardFlightOverlayWidgetState();
}

class _RewardFlightOverlayWidgetState extends State<_RewardFlightOverlayWidget>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  late final double _delayFraction;
  List<_FlightParticle> _particles = const [];
  Timer? _targetMissingTimer;
  bool _flightStarted = false;
  bool _finished = false;

  late int _remainingCoins;
  late int _remainingEnergy;
  int _coinSoundCount = 0;
  int _energySoundCount = 0;
  late Offset _lastKnownCoinSource;
  late Offset _lastKnownEnergySource;
  Offset? _lastKnownCoinTarget;
  Offset? _lastKnownEnergyTarget;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _remainingCoins = widget.totalCoins;
    _remainingEnergy = widget.totalEnergy;
    _lastKnownCoinSource = widget.initialCoinSource;
    _lastKnownEnergySource = widget.initialEnergySource;
    _lastKnownCoinTarget = widget.initialCoinTarget;
    _lastKnownEnergyTarget = widget.initialEnergyTarget;

    final totalDuration = widget.initialDelay + widget.duration;
    _delayFraction = totalDuration.inMicroseconds > 0
        ? (widget.initialDelay.inMicroseconds / totalDuration.inMicroseconds)
            .clamp(0.0, 0.95)
        : 0.0;

    _controller = AnimationController(
      vsync: this,
      duration: totalDuration > Duration.zero ? totalDuration : widget.duration,
    )
      ..addListener(_onTick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed ||
            status == AnimationStatus.dismissed) {
          _finish();
        }
      });

    _refreshTargetsAndWatchdog();
    if (_delayFraction <= 0.0) {
      _startFlight();
    }
    _controller.forward();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _abortOnBackground();
    }
  }

  void _abortOnBackground() {
    if (_finished) return;
    _finished = true;
    _targetMissingTimer?.cancel();
    _remainingCoins = 0;
    _remainingEnergy = 0;
    widget.pendingNotifier.clearAll();
    widget.onComplete();
  }

  void _captureLiveSources() {
    final liveCoinSource = widget.coinSourceResolver?.call();
    if (liveCoinSource != null) {
      _lastKnownCoinSource = liveCoinSource;
    }
    final liveEnergySource = widget.energySourceResolver?.call();
    if (liveEnergySource != null) {
      _lastKnownEnergySource = liveEnergySource;
    }
  }

  void _startFlight() {
    if (_flightStarted || _finished) return;
    _flightStarted = true;
    _captureLiveSources();
    _refreshTargetsAndWatchdog();
    if (_finished) return;
    _particles = _buildParticles();
  }

  List<_FlightParticle> _buildParticles() {
    final list = <_FlightParticle>[];

    if (widget.totalCoins > 0 && _lastKnownCoinTarget != null) {
      final desiredCount = widget.totalCoins <= 20
          ? 3
          : (widget.totalCoins <= 40 ? 4 : 5);
      final count = math.min(desiredCount, widget.totalCoins);
      final base = widget.totalCoins ~/ count;
      var remainder = widget.totalCoins % count;

      for (var i = 0; i < count; i++) {
        final chunk = base + (remainder > 0 ? 1 : 0);
        if (remainder > 0) remainder--;
        final startFrac = i * 0.08;
        final endFrac = math.min(1.0, startFrac + 0.68);
        final spreadX = (i - (count - 1) / 2) * 26.0;
        list.add(
          _FlightParticle(
            index: i,
            isEnergy: false,
            amount: chunk,
            startFraction: startFrac,
            endFraction: endFrac,
            start: _lastKnownCoinSource + Offset(spreadX * 0.25, 0),
            spreadX: spreadX,
            arcLift: 48.0,
          ),
        );
      }
    }

    if (widget.totalEnergy > 0 && _lastKnownEnergyTarget != null) {
      list.add(
        _FlightParticle(
          index: 0,
          isEnergy: true,
          amount: widget.totalEnergy,
          startFraction: 0.14,
          endFraction: 0.92,
          start: _lastKnownEnergySource == _lastKnownCoinSource
              ? _lastKnownEnergySource + const Offset(18, 0)
              : _lastKnownEnergySource,
          spreadX: 32.0,
          arcLift: 36.0,
        ),
      );
    }

    return list;
  }

  void _refreshTargetsAndWatchdog() {
    if (_finished) return;

    bool anyLiveTarget = false;
    if (_remainingCoins > 0) {
      final rect = widget.targetRegistry.resolveCoinTargetRect(
        fallbackKey: widget.fallbackCoinTargetKey,
      );
      if (rect != null) {
        _lastKnownCoinTarget = rect.center;
        anyLiveTarget = true;
      }
    }
    if (_remainingEnergy > 0) {
      final rect = widget.targetRegistry.resolveEnergyTargetRect(
        fallbackKey: widget.fallbackEnergyTargetKey,
      );
      if (rect != null) {
        _lastKnownEnergyTarget = rect.center;
        anyLiveTarget = true;
      }
    }

    if (anyLiveTarget) {
      _targetMissingTimer?.cancel();
      _targetMissingTimer = null;
    } else if (_targetMissingTimer == null &&
        (_remainingCoins > 0 || _remainingEnergy > 0)) {
      _targetMissingTimer = Timer(widget.targetMissingTimeout, () {
        if (!mounted || _finished) return;
        _finish();
      });
    }
  }

  double _normalizedFlightProgress(double rawV) {
    if (_delayFraction <= 0.0) return rawV.clamp(0.0, 1.0);
    if (rawV < _delayFraction) return 0.0;
    return ((rawV - _delayFraction) / (1.0 - _delayFraction)).clamp(0.0, 1.0);
  }

  void _onTick() {
    if (_finished) return;
    _refreshTargetsAndWatchdog();
    if (_finished) return;

    final rawV = _controller.value;
    if (!_flightStarted) {
      _captureLiveSources();
      if (rawV < _delayFraction) return;
      _startFlight();
      if (_finished) return;
    }

    final v = _normalizedFlightProgress(rawV);
    for (final p in _particles) {
      if (!p.delivered && v >= p.endFraction) {
        p.delivered = true;
        if (p.isEnergy) {
          final step = math.min(p.amount, _remainingEnergy);
          _remainingEnergy -= step;
          if (step > 0) {
            widget.pendingNotifier.stepEnergy(step);
            if (_energySoundCount <
                RewardFlightOverlay.maxEnergySoundsPerFlight) {
              _energySoundCount++;
              _playFlightSound(GameSoundEvent.energy);
            }
          }
        } else {
          final step = math.min(p.amount, _remainingCoins);
          _remainingCoins -= step;
          if (step > 0) {
            widget.pendingNotifier.stepCoins(step);
            if (_coinSoundCount <
                RewardFlightOverlay.maxCoinSoundsPerFlight) {
              _coinSoundCount++;
              _playFlightSound(GameSoundEvent.coin);
            }
          }
        }
      }
    }
  }

  void _playFlightSound(GameSoundEvent event) {
    if (_finished) return;
    final feedback = widget.feedbackService;
    if (feedback == null) return;
    unawaited(feedback.play(event));
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    _targetMissingTimer?.cancel();
    final leftoverCoins = _remainingCoins;
    final leftoverEnergy = _remainingEnergy;
    _remainingCoins = 0;
    _remainingEnergy = 0;
    if (leftoverCoins > 0 || leftoverEnergy > 0) {
      widget.pendingNotifier.release(
        coins: leftoverCoins,
        energy: leftoverEnergy,
      );
    }
    widget.onComplete();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _targetMissingTimer?.cancel();
    _controller.removeListener(_onTick);
    _controller.dispose();
    if (!_finished) {
      _finished = true;
      final leftoverCoins = _remainingCoins;
      final leftoverEnergy = _remainingEnergy;
      _remainingCoins = 0;
      _remainingEnergy = 0;
      if (leftoverCoins > 0 || leftoverEnergy > 0) {
        Future.microtask(
          () => widget.pendingNotifier.release(
            coins: leftoverCoins,
            energy: leftoverEnergy,
          ),
        );
      }
    }
    super.dispose();
  }

  Offset _quadraticBezier(Offset p0, Offset p1, Offset p2, double t) {
    final u = 1.0 - t;
    return Offset(
      u * u * p0.dx + 2 * u * t * p1.dx + t * t * p2.dx,
      u * u * p0.dy + 2 * u * t * p1.dy + t * t * p2.dy,
    );
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          if (!_flightStarted) {
            return const SizedBox.shrink();
          }
          final v = _normalizedFlightProgress(_controller.value);
          return Stack(
            children: [
              for (final p in _particles)
                if (v >= p.startFraction && v <= p.endFraction)
                  _buildParticleWidget(p, v),
            ],
          );
        },
      ),
    );
  }

  Widget _buildParticleWidget(_FlightParticle p, double v) {
    final target = p.isEnergy ? _lastKnownEnergyTarget : _lastKnownCoinTarget;
    if (target == null) return const SizedBox.shrink();

    final localT =
        ((v - p.startFraction) / (p.endFraction - p.startFraction)).clamp(
      0.0,
      1.0,
    );
    final eased = Curves.easeInOutCubic.transform(localT);
    final mid = Offset.lerp(p.start, target, p.isEnergy ? 0.5 : 0.45)!;
    final control = Offset(
      mid.dx + p.spreadX,
      math.min(p.start.dy, target.dy) - p.arcLift,
    );
    final pos = _quadraticBezier(p.start, control, target, eased);
    final scale = 1.0 - 0.18 * eased;
    return Positioned(
      left: pos.dx - 12,
      top: pos.dy - 12,
      child: Transform.scale(
        scale: scale,
        child: p.isEnergy
            ? const EnergyIcon(
                key: Key('reward_flight_energy_particle'),
                size: 24,
              )
            : CoinIcon(
                key: Key('reward_flight_coin_particle_${p.index}'),
                size: 24,
              ),
      ),
    );
  }
}
