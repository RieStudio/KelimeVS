import 'package:flutter/material.dart';

import '../../../core/rewards/reward_flight_overlay.dart';
import '../../../core/rewards/reward_target_registry.dart';
import '../application/profile_notifier.dart';

/// Günlük ödül uçuş animasyonu için [RewardFlightOverlay] sarmalayıcısı.
class DailyRewardFlightOverlay {
  static void launch({
    required BuildContext context,
    required PendingVisualRewardNotifier pendingNotifier,
    required RewardTargetRegistry targetRegistry,
    required int coins,
    required int energy,
    required Offset? startOffset,
    GlobalKey? coinTargetKey,
    GlobalKey? energyTargetKey,
    bool isHomeVisible = true,
  }) {
    RewardFlightOverlay.launch(
      context: context,
      pendingNotifier: pendingNotifier,
      targetRegistry: targetRegistry,
      coins: coins,
      energy: energy,
      fallbackSourceOffset: startOffset,
      fallbackCoinTargetKey: coinTargetKey,
      fallbackEnergyTargetKey: energyTargetKey,
      duration: const Duration(milliseconds: 720),
      isVisible: isHomeVisible,
    );
  }
}
