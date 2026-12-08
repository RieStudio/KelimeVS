import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class _RegisteredRewardTarget {
  final Object token;
  final GlobalKey coinKey;
  final GlobalKey? energyKey;
  final bool Function()? isActive;

  const _RegisteredRewardTarget({
    required this.token,
    required this.coinKey,
    required this.energyKey,
    required this.isActive,
  });
}

/// Ekranda aktif olan jeton/enerji göstergelerinin (CoinPill) hedef
/// dikdörtgenlerini merkezi olarak yöneten kayıt defteri.
///
/// Birden fazla ekran aynı anda ağaçta bulunabilir (ör. HomeScreen altta,
/// MatchEndView üstte). En son kaydedilen ve o an görünür/aktif olan hedef
/// öncelikli olarak çözümlenir.
class RewardTargetRegistry {
  final List<_RegisteredRewardTarget> _entries = [];
  Offset? _lastKnownCoinTarget;
  Offset? _lastKnownEnergyTarget;

  int get registeredCount => _entries.length;
  Offset? get lastKnownCoinTarget => _lastKnownCoinTarget;
  Offset? get lastKnownEnergyTarget => _lastKnownEnergyTarget;

  void register({
    required Object token,
    required GlobalKey coinKey,
    GlobalKey? energyKey,
    bool Function()? isActive,
  }) {
    _entries.removeWhere((e) => identical(e.token, token));
    _entries.add(
      _RegisteredRewardTarget(
        token: token,
        coinKey: coinKey,
        energyKey: energyKey,
        isActive: isActive,
      ),
    );
  }

  void unregister(Object token) {
    _entries.removeWhere((e) => identical(e.token, token));
  }

  Rect? _rectOfKey(GlobalKey? key, {bool Function()? isActive}) {
    if (key == null) return null;
    if (isActive != null && !isActive()) return null;
    final ctx = key.currentContext;
    if (ctx == null || !ctx.mounted) return null;
    final route = ModalRoute.of(ctx);
    if (route != null && !route.isCurrent) return null;
    final ro = ctx.findRenderObject();
    if (ro is! RenderBox || !ro.attached || !ro.hasSize || ro.size.isEmpty) {
      return null;
    }
    final topLeft = ro.localToGlobal(Offset.zero);
    if (!topLeft.dx.isFinite || !topLeft.dy.isFinite) return null;
    return topLeft & ro.size;
  }

  Rect? resolveCoinTargetRect({GlobalKey? fallbackKey}) {
    for (var i = _entries.length - 1; i >= 0; i--) {
      final entry = _entries[i];
      final rect = _rectOfKey(entry.coinKey, isActive: entry.isActive);
      if (rect != null) {
        _lastKnownCoinTarget = rect.center;
        return rect;
      }
    }
    if (fallbackKey != null) {
      final rect = _rectOfKey(fallbackKey);
      if (rect != null) {
        _lastKnownCoinTarget = rect.center;
        return rect;
      }
    }
    return null;
  }

  Rect? resolveEnergyTargetRect({GlobalKey? fallbackKey}) {
    for (var i = _entries.length - 1; i >= 0; i--) {
      final entry = _entries[i];
      final rect = _rectOfKey(entry.energyKey, isActive: entry.isActive);
      if (rect != null) {
        _lastKnownEnergyTarget = rect.center;
        return rect;
      }
    }
    if (fallbackKey != null) {
      final rect = _rectOfKey(fallbackKey);
      if (rect != null) {
        _lastKnownEnergyTarget = rect.center;
        return rect;
      }
    }
    return null;
  }

  bool get hasActiveCoinTarget => resolveCoinTargetRect() != null;
  bool get hasActiveEnergyTarget => resolveEnergyTargetRect() != null;
}

final rewardTargetRegistryProvider = Provider<RewardTargetRegistry>((ref) {
  return RewardTargetRegistry();
});
