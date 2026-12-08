import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/profile/application/profile_notifier.dart';
import '../widgets/coin_pill.dart';
import 'reward_target_registry.dart';

/// Maç bitiş ekranından anasayfaya dönerken [CoinPill]'in sağ üst köşeden
/// anasayfadaki yerine (ayarlar butonunun solu) pürüzsüzce kaymasını yöneten
/// kök Overlay geçiş bileşeni.
///
/// - Geçiş boyunca iki ekrandaki statik CoinPill gizlenir; yalnızca bu tek
///   canlı CoinPill görünür (çift kart, zıplama veya değer tutarsızlığı olmaz).
/// - Kendi `coinKey` ve `energyKey` hedeflerini [RewardTargetRegistry]'ye en
///   yüksek öncelikle kaydeder; böylece devam eden jeton/enerji uçuşları
///   kayma sırasında da kartın güncel koordinatına iner.
/// - `targetRegistry.pillSlideProgress` değerini `0.0 -> 1.0` günceller;
///   anasayfadaki ayarlar butonu bu ilerlemeye göre ikinci yarıda yumuşakça
///   görünür olur.
class CoinPillSlideOverlay {
  static const Duration defaultDuration = Duration(milliseconds: 400);
  static const Curve defaultCurve = Curves.easeInOutCubic;

  static bool launch({
    required BuildContext context,
    required RewardTargetRegistry targetRegistry,
    required Rect startRect,
    required Object sourceToken,
    Duration duration = defaultDuration,
    Curve curve = defaultCurve,
  }) {
    if (MediaQuery.disableAnimationsOf(context)) return false;
    if (targetRegistry.isPillSliding) return false;

    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null || !overlay.mounted) return false;

    final initialEndRect =
        targetRegistry.resolveRestingPillRect(excludeToken: sourceToken) ??
            targetRegistry.resolvePillRect(excludeToken: sourceToken);
    if (initialEndRect == null) return false;

    // Zaten aynı konumdaysa kaydırmaya gerek yok.
    if ((startRect.center - initialEndRect.center).distance < 2.0) {
      return false;
    }

    targetRegistry.pillSlideProgress.value = 0.0;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _CoinPillSlideOverlayWidget(
        targetRegistry: targetRegistry,
        startRect: startRect,
        initialEndRect: initialEndRect,
        sourceToken: sourceToken,
        duration: duration,
        curve: curve,
        onComplete: () {
          if (targetRegistry.pillSlideProgress.value != null) {
            targetRegistry.pillSlideProgress.value = null;
          }
          if (entry.mounted) {
            entry.remove();
          }
        },
      ),
    );

    try {
      final belowFlight = targetRegistry.firstActiveFlightEntry;
      overlay.insert(entry, below: belowFlight);
      return true;
    } catch (_) {
      targetRegistry.pillSlideProgress.value = null;
      return false;
    }
  }
}

class _CoinPillSlideOverlayWidget extends ConsumerStatefulWidget {
  final RewardTargetRegistry targetRegistry;
  final Rect startRect;
  final Rect initialEndRect;
  final Object sourceToken;
  final Duration duration;
  final Curve curve;
  final VoidCallback onComplete;

  const _CoinPillSlideOverlayWidget({
    required this.targetRegistry,
    required this.startRect,
    required this.initialEndRect,
    required this.sourceToken,
    required this.duration,
    required this.curve,
    required this.onComplete,
  });

  @override
  ConsumerState<_CoinPillSlideOverlayWidget> createState() =>
      _CoinPillSlideOverlayWidgetState();
}

class _CoinPillSlideOverlayWidgetState
    extends ConsumerState<_CoinPillSlideOverlayWidget>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final AnimationController _controller;
  final GlobalKey _pillKey = GlobalKey();
  final GlobalKey _coinTargetKey = GlobalKey();
  final GlobalKey _energyTargetKey = GlobalKey();
  final Object _overlayToken = Object();
  late Rect _endRect;
  bool _finished = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _endRect = widget.initialEndRect;

    // En son kaydedilen aktif hedef olarak uçuşların canlı konumumuzu takip
    // etmesini sağla.
    widget.targetRegistry.register(
      token: _overlayToken,
      pillKey: _pillKey,
      coinKey: _coinTargetKey,
      energyKey: _energyTargetKey,
      isActive: () => mounted && !_finished,
    );

    _controller = AnimationController(
      vsync: this,
      duration: widget.duration,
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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _finish();
    }
  }

  void _onTick() {
    if (_finished) return;
    final eased = widget.curve.transform(_controller.value);
    widget.targetRegistry.pillSlideProgress.value = eased;

    // Hedef ekranın güncel konumunu (kendi overlay kaydımızı ve kapanan ekranı
    // hariç tutarak) okuyarak bitişte piksel hassasiyetinde hizalan.
    final liveEnd = _resolveDestinationRect();
    if (liveEnd != null) {
      _endRect = liveEnd;
    }
  }

  Rect? _resolveDestinationRect() {
    return widget.targetRegistry
        .resolveRestingPillRect(excludeToken: _overlayToken);
  }

  void _finish() {
    if (_finished) return;
    _finished = true;
    widget.targetRegistry.unregister(_overlayToken);
    widget.onComplete();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.targetRegistry.unregister(_overlayToken);
    _controller.removeListener(_onTick);
    _controller.dispose();
    if (!_finished) {
      _finished = true;
      final progress = widget.targetRegistry.pillSlideProgress;
      Future.microtask(() {
        if (progress.value != null) {
          progress.value = null;
        }
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final pendingReward = ref.watch(pendingVisualRewardProvider);
    final displayedCoins = pendingReward.displayedCoins(profile.coins);
    final displayedEnergyCurrent =
        (profile.energy != null && profile.energy!.enabled)
            ? pendingReward.displayedEnergy(profile.energy!.current)
            : null;
    final energyMax =
        profile.energy?.max ?? ref.watch(economyConfigProvider).energy.max;

    final pill = KeyedSubtree(
      key: _pillKey,
      child: CoinPill(
        key: const Key('sliding_coin_pill'),
        amount: displayedCoins,
        energyCurrent: displayedEnergyCurrent,
        energyMax: energyMax,
        coinTargetKey: _coinTargetKey,
        energyTargetKey: _energyTargetKey,
        coinPulseSeq: pendingReward.coinPulseSeq,
        energyPulseSeq: pendingReward.energyPulseSeq,
      ),
    );

    return IgnorePointer(
      child: Material(
        type: MaterialType.transparency,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, child) {
            final t = widget.curve.transform(_controller.value);
            final rect = Rect.lerp(widget.startRect, _endRect, t)!;
            return Stack(
              children: [
                Positioned(
                  left: rect.left,
                  top: rect.top,
                  child: child!,
                ),
              ],
            );
          },
          child: pill,
        ),
      ),
    );
  }
}
