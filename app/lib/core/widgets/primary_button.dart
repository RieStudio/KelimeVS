import 'package:flutter/material.dart';
import '../audio/feedback_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import 'app_pressable.dart';

/// DESIGN.md Bölüm 6: PrimaryButton
/// Zemin: primary, Yazı: beyaz, Fredoka 22 (Büyük varyantta 28 ve alt yazı 13).
/// Köşe: 20-22, Gölge: 0 5px 0 ink.
/// Basılınca gölge kaybolup buton 4-5 px aşağı iner (80-100 ms).
class PrimaryButton extends StatelessWidget {
  final String text;
  final String? subtitle;
  final VoidCallback? onPressed;
  final bool isLarge;
  final double? width;
  final double? height;
  final double? fontSize;
  final double? horizontalPadding;
  final Color? backgroundColor;
  final Color? shadowColor;
  final Widget? leadingIcon;
  final Widget? trailingIcon;
  final GameSoundEvent? feedbackEvent;

  const PrimaryButton({
    super.key,
    required this.text,
    this.subtitle,
    this.onPressed,
    this.isLarge = false,
    this.width,
    this.height,
    this.fontSize,
    this.horizontalPadding,
    this.backgroundColor,
    this.shadowColor,
    this.leadingIcon,
    this.trailingIcon,
    this.feedbackEvent = GameSoundEvent.tap,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveHeight = height ??
        (isLarge
            ? AppDimens.primaryButtonLargeHeight
            : AppDimens.primaryButtonHeight);
    final bool isDisabled = onPressed == null;
    final double pressOffset = effectiveHeight <= 44
        ? AppDimens.secondaryButtonPressOffset
        : AppDimens.primaryButtonPressOffset;

    return Semantics(
      button: true,
      enabled: !isDisabled,
      label: subtitle != null
          ? '$text, $subtitle'
          : text,
      child: AppPressable(
        onTap: onPressed,
        actionDelay: Duration.zero,
        pressOffset: 0,
        ensureMinTouchTarget: false,
        feedbackEvent: feedbackEvent,
        builder: (context, isPressed) {
          final effectivePressed = isPressed && !isDisabled;
          return ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: AppDimens.minTouchTarget,
              minHeight: AppDimens.minTouchTarget,
            ),
            child: SizedBox(
              width: width ?? double.infinity,
              height: effectiveHeight + pressOffset,
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 90),
                    curve: Curves.easeOut,
                    top: effectivePressed ? pressOffset : 0,
                    left: 0,
                    right: 0,
                    child: Opacity(
                      opacity: isDisabled ? 0.55 : 1.0,
                      child: Container(
                        height: effectiveHeight,
                        decoration: BoxDecoration(
                          color: backgroundColor ?? AppColors.primary,
                          borderRadius: isLarge
                              ? AppDimens.borderRadiusButtonLarge
                              : AppDimens.borderRadiusButton,
                          boxShadow: effectivePressed
                              ? const []
                              : (shadowColor != null
                                  ? [
                                      BoxShadow(
                                        color: shadowColor!,
                                        offset: Offset(0, pressOffset),
                                        blurRadius: 0,
                                      ),
                                    ]
                                  : AppDimens.shadowPrimaryButton),
                        ),
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: horizontalPadding ??
                                  (width != null && width! <= 100
                                      ? AppDimens.space8
                                      : AppDimens.space16),
                            ),
                            child: subtitle != null
                                ? FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          text,
                                          style: (isLarge
                                                  ? AppTextStyles.primaryButtonLarge
                                                  : AppTextStyles.primaryButton)
                                              .copyWith(fontSize: fontSize),
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: AppDimens.space4),
                                        Text(
                                          subtitle!,
                                          style:
                                              AppTextStyles.primaryButtonSubtitle,
                                          textAlign: TextAlign.center,
                                        ),
                                      ],
                                    ),
                                  )
                                : FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (leadingIcon != null) ...[
                                          leadingIcon!,
                                          const SizedBox(width: AppDimens.space8),
                                        ],
                                        Text(
                                          text,
                                          style: (isLarge
                                                  ? AppTextStyles
                                                      .primaryButtonLarge
                                                  : AppTextStyles.primaryButton)
                                              .copyWith(fontSize: fontSize),
                                          textAlign: TextAlign.center,
                                          maxLines: 1,
                                        ),
                                        if (trailingIcon != null) ...[
                                          const SizedBox(width: AppDimens.space6),
                                          trailingIcon!,
                                        ],
                                      ],
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

