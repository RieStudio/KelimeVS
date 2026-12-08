import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../strings/app_strings.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_dimens.dart';
import '../../theme/app_text_styles.dart';
import '../../widgets/app_pressable.dart';
import '../ad_service.dart';

/// Ödüllü reklam butonunun tüm durumlarını (hazır, yükleniyor, hak bitti,
/// bekleme geri sayımı, çevrimdışı, hazır değil) tek bileşende yönetir.
class RewardedAdActionButton extends StatefulWidget {
  final String label;
  final int remaining;
  final int cap;
  final int? cooldownEndLocalMs;
  final int? placementCooldownEndLocalMs;
  final int? nextClaimAtMs;
  final int Function()? nowMs;
  final bool isOnline;
  final AdRewardedLoadStatus loadStatus;
  final bool isClaiming;
  final String? limitReachedLabel;
  final bool disableTapWhenLimitReached;
  final Widget? trailingIcon;
  final VoidCallback? onPressed;
  final VoidCallback? onNotReadyTap;
  final VoidCallback? onLimitReachedTap;
  final VoidCallback? onOfflineTap;
  final Key? buttonKey;
  final bool enableCooldownTicker;

  const RewardedAdActionButton({
    super.key,
    required this.label,
    required this.remaining,
    required this.cap,
    this.cooldownEndLocalMs,
    this.placementCooldownEndLocalMs,
    this.nextClaimAtMs,
    this.nowMs,
    required this.isOnline,
    required this.loadStatus,
    this.isClaiming = false,
    this.limitReachedLabel,
    this.disableTapWhenLimitReached = false,
    this.trailingIcon,
    this.onPressed,
    this.onNotReadyTap,
    this.onLimitReachedTap,
    this.onOfflineTap,
    this.buttonKey,
    this.enableCooldownTicker = true,
  });

  @override
  State<RewardedAdActionButton> createState() => _RewardedAdActionButtonState();
}

class _RewardedAdActionButtonState extends State<RewardedAdActionButton> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(covariant RewardedAdActionButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.cooldownEndLocalMs != oldWidget.cooldownEndLocalMs ||
        widget.placementCooldownEndLocalMs !=
            oldWidget.placementCooldownEndLocalMs ||
        widget.nextClaimAtMs != oldWidget.nextClaimAtMs) {
      _syncTicker();
    }
  }

  int _currentNowMs() =>
      widget.nowMs != null ? widget.nowMs!() : DateTime.now().millisecondsSinceEpoch;

  int _secondsUntil(int? targetMs) {
    if (targetMs == null) return 0;
    final diffMs = math.max(0, targetMs - _currentNowMs());
    return (diffMs / 1000).ceil();
  }

  int _globalCooldownSeconds() =>
      _secondsUntil(widget.cooldownEndLocalMs ?? widget.nextClaimAtMs);

  int _placementCooldownSeconds() =>
      _secondsUntil(widget.placementCooldownEndLocalMs);

  int _cooldownSeconds() =>
      math.max(_globalCooldownSeconds(), _placementCooldownSeconds());

  String _formatMinutesSeconds(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  void _syncTicker() {
    _ticker?.cancel();
    _ticker = null;
    if (widget.enableCooldownTicker && _cooldownSeconds() > 0) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        if (_cooldownSeconds() <= 0) {
          _ticker?.cancel();
          _ticker = null;
        }
        setState(() {});
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  static const String _adWatchAssetPath = 'assets/icons/ad_watch.svg';
  static const double _buttonHeight = 42.0;
  static const double _iconSize = 26.0;
  static final BorderRadius _buttonRadius =
      BorderRadius.circular(AppDimens.radiusButton + 4);

  @override
  Widget build(BuildContext context) {
    final limitReached = widget.remaining <= 0;
    final globalCooldownSec = _globalCooldownSeconds();
    final placementCooldownSec = _placementCooldownSeconds();
    final cooldownSec = math.max(globalCooldownSec, placementCooldownSec);
    final inCooldown = cooldownSec > 0;
    final showPlacementRedTimer =
        placementCooldownSec > 0 && placementCooldownSec >= globalCooldownSec;
    final isLoading =
        widget.isClaiming || widget.loadStatus == AdRewardedLoadStatus.loading;
    final isReady = widget.loadStatus == AdRewardedLoadStatus.ready;
    final isInteractive =
        widget.isOnline && !limitReached && !inCooldown && !isLoading;
    final canTap = isInteractive ||
        (widget.isOnline && limitReached && !widget.disableTapWhenLimitReached);

    String displayText;
    if (limitReached) {
      displayText = widget.limitReachedLabel ?? widget.label;
    } else if (inCooldown) {
      displayText = showPlacementRedTimer
          ? _formatMinutesSeconds(placementCooldownSec)
          : AppStrings.adRewardCooldown(cooldownSec);
    } else if (widget.isClaiming) {
      displayText = AppStrings.adRewardVerifying;
    } else if (isLoading) {
      displayText = AppStrings.adRewardLoading;
    } else {
      displayText = widget.label;
    }

    final useYellowFill =
        (isInteractive && isReady) ||
        (limitReached && !widget.disableTapWhenLimitReached);
    final bgColor = useYellowFill ? AppColors.coin : AppColors.card;
    final fgColor = showPlacementRedTimer && !limitReached
        ? AppColors.danger
        : ((isInteractive ||
                (limitReached && !widget.disableTapWhenLimitReached))
            ? AppColors.ink
            : AppColors.muted);
    final borderColor = showPlacementRedTimer && !limitReached
        ? AppColors.danger
        : ((isInteractive ||
                (limitReached && !widget.disableTapWhenLimitReached))
            ? AppColors.ink
            : AppColors.muted);

    VoidCallback? handleTap;
    if (!widget.isOnline) {
      handleTap = widget.onOfflineTap;
    } else if (limitReached && widget.isOnline) {
      handleTap =
          widget.disableTapWhenLimitReached ? null : widget.onLimitReachedTap;
    } else if (isInteractive) {
      handleTap = isReady ? widget.onPressed : widget.onNotReadyTap;
    }

    final showTrailingIcon =
        widget.trailingIcon != null && !limitReached && !inCooldown && !isLoading;

    final buttonWidget = Center(
      child: AppPressable(
        key: widget.buttonKey,
        onTap: handleTap,
        builder: (context, isPressed) => Container(
          height: _buttonHeight,
          padding: const EdgeInsets.symmetric(horizontal: AppDimens.space12),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: _buttonRadius,
            border: Border.all(
              color: borderColor,
              width: AppDimens.borderThin,
            ),
            boxShadow: canTap && (isReady || limitReached) && !isPressed
                ? AppDimens.shadowSecondaryButton
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isLoading && widget.enableCooldownTicker)
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.2,
                    valueColor: AlwaysStoppedAnimation<Color>(fgColor),
                  ),
                )
              else if (isLoading)
                Icon(
                  Icons.hourglass_top_rounded,
                  size: 18,
                  color: fgColor,
                )
              else
                SvgPicture.asset(
                  _adWatchAssetPath,
                  width: _iconSize,
                  height: _iconSize,
                  fit: BoxFit.contain,
                  clipBehavior: Clip.none,
                ),
              const SizedBox(width: AppDimens.space6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        displayText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: AppTextStyles.fontNunito,
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          color: fgColor,
                        ),
                      ),
                      if (showTrailingIcon) ...[
                        const SizedBox(width: AppDimens.space4),
                        widget.trailingIcon!,
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (limitReached) {
      return Opacity(
        opacity: 0.58,
        child: buttonWidget,
      );
    }

    return buttonWidget;
  }
}
