import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/widgets/coin_icon.dart';
import '../../../core/widgets/energy_icon.dart';
import '../application/profile_notifier.dart';

class DailyRewardFlightOverlay {
  static Offset? _centerOfKey(GlobalKey? key) {
    final ctx = key?.currentContext;
    if (ctx == null || !ctx.mounted) return null;
    final ro = ctx.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize) return null;
    return ro.localToGlobal(ro.size.center(Offset.zero));
  }

  static void launch({
    required BuildContext context,
    required PendingVisualRewardNotifier pendingNotifier,
    required PendingVisualRewardState pendingState,
    required Offset? startOffset,
    required GlobalKey? coinTargetKey,
    required GlobalKey? energyTargetKey,
    bool isHomeVisible = true,
  }) {
    if (!pendingState.hasPending) return;

    if (!isHomeVisible ||
        startOffset == null ||
        MediaQuery.disableAnimationsOf(context)) {
      pendingNotifier.clearAll();
      return;
    }

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null || !overlay.mounted) {
      pendingNotifier.clearAll();
      return;
    }

    final coinTarget =
        pendingState.coins > 0 ? _centerOfKey(coinTargetKey) : null;
    final energyTarget =
        pendingState.energy > 0 ? _centerOfKey(energyTargetKey) : null;

    if ((pendingState.coins > 0 && coinTarget == null) ||
        (coinTarget == null && energyTarget == null)) {
      pendingNotifier.clearAll();
      return;
    }

    if (pendingState.energy > 0 && energyTarget == null) {
      pendingNotifier.stepEnergy(pendingState.energy);
    }

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _FlightOverlayWidget(
        startOffset: startOffset,
        coinTarget: coinTarget,
        energyTarget: energyTarget,
        totalCoins: pendingState.coins,
        totalEnergy: energyTarget != null ? pendingState.energy : 0,
        pendingNotifier: pendingNotifier,
        onComplete: () {
          if (entry.mounted) {
            entry.remove();
          }
        },
      ),
    );

    try {
      overlay.insert(entry);
    } catch (_) {
      pendingNotifier.clearAll();
    }
  }
}

class _FlightParticle {
  final bool isEnergy;
  final int amount;
  final double startFraction;
  final double endFraction;
  final Offset start;
  final Offset end;
  final Offset control;
  bool delivered = false;

  _FlightParticle({
    required this.isEnergy,
    required this.amount,
    required this.startFraction,
    required this.endFraction,
    required this.start,
    required this.end,
    required this.control,
  });
}

class _FlightOverlayWidget extends StatefulWidget {
  final Offset startOffset;
  final Offset? coinTarget;
  final Offset? energyTarget;
  final int totalCoins;
  final int totalEnergy;
  final PendingVisualRewardNotifier pendingNotifier;
  final VoidCallback onComplete;

  const _FlightOverlayWidget({
    required this.startOffset,
    required this.coinTarget,
    required this.energyTarget,
    required this.totalCoins,
    required this.totalEnergy,
    required this.pendingNotifier,
    required this.onComplete,
  });

  @override
  State<_FlightOverlayWidget> createState() => _FlightOverlayWidgetState();
}

class _FlightOverlayWidgetState extends State<_FlightOverlayWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final List<_FlightParticle> _particles;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    _particles = _buildParticles();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    )
      ..addListener(_onTick)
      ..addStatusListener((status) {
        if (status == AnimationStatus.completed ||
            status == AnimationStatus.dismissed) {
          _finish();
        }
      });

    _controller.forward();
  }

  List<_FlightParticle> _buildParticles() {
    final list = <_FlightParticle>[];
    final start = widget.startOffset;

    if (widget.totalCoins > 0 && widget.coinTarget != null) {
      final target = widget.coinTarget!;
      final count = widget.totalCoins <= 20
          ? 3
          : (widget.totalCoins <= 40 ? 4 : 5);
      final base = widget.totalCoins ~/ count;
      var remainder = widget.totalCoins % count;

      for (var i = 0; i < count; i++) {
        final chunk = base + (remainder > 0 ? 1 : 0);
        if (remainder > 0) remainder--;
        final startFrac = i * 0.08;
        final endFrac = math.min(1.0, startFrac + 0.68);
        final spreadX = (i - (count - 1) / 2) * 26.0;
        final mid = Offset.lerp(start, target, 0.45)!;
        final control = Offset(mid.dx + spreadX, math.min(start.dy, target.dy) - 48);
        list.add(
          _FlightParticle(
            isEnergy: false,
            amount: chunk,
            startFraction: startFrac,
            endFraction: endFrac,
            start: start + Offset(spreadX * 0.25, 0),
            end: target,
            control: control,
          ),
        );
      }
    }

    if (widget.totalEnergy > 0 && widget.energyTarget != null) {
      final target = widget.energyTarget!;
      final mid = Offset.lerp(start, target, 0.5)!;
      list.add(
        _FlightParticle(
          isEnergy: true,
          amount: widget.totalEnergy,
          startFraction: 0.14,
          endFraction: 0.92,
          start: start + const Offset(18, 0),
          end: target,
          control: Offset(mid.dx + 32, math.min(start.dy, target.dy) - 36),
        ),
      );
    }

    return list;
  }

  void _onTick() {
    final v = _controller.value;
    for (final p in _particles) {
      if (!p.delivered && v >= p.endFraction) {
        p.delivered = true;
        if (p.isEnergy) {
          widget.pendingNotifier.stepEnergy(p.amount);
        } else {
          widget.pendingNotifier.stepCoins(p.amount);
        }
      }
    }
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.pendingNotifier.clearAll();
    widget.onComplete();
  }

  @override
  void dispose() {
    _controller.removeListener(_onTick);
    _controller.dispose();
    if (!_finished) {
      _finished = true;
      Future.microtask(widget.pendingNotifier.clearAll);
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
          final v = _controller.value;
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
    final localT =
        ((v - p.startFraction) / (p.endFraction - p.startFraction)).clamp(
      0.0,
      1.0,
    );
    final eased = Curves.easeInOutCubic.transform(localT);
    final pos = _quadraticBezier(p.start, p.control, p.end, eased);
    final scale = 1.0 - 0.18 * eased;
    return Positioned(
      left: pos.dx - 12,
      top: pos.dy - 12,
      child: Transform.scale(
        scale: scale,
        child: p.isEnergy
            ? const EnergyIcon(size: 24)
            : const CoinIcon(size: 24),
      ),
    );
  }
}
