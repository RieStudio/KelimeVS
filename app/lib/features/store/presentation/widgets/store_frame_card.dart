import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/app_pressable.dart';
import '../../../../core/utils/avatar_ids.dart';
import '../../../../core/widgets/avatar_frame_registry.dart';
import '../../../../core/widgets/coin_icon.dart';
import '../../../../core/widgets/player_avatar.dart';
import '../../domain/models/store_item.dart';

/// Mağaza ekranında bir avatar çerçevesini gösteren kalın çizgili, düz renkli ve sert gölgeli kart.
class StoreFrameCard extends StatelessWidget {
  static const double _stageDefaultHeight = 104.0;
  static const double _stageRadius = 13.0;
  static const double _buttonHeight = 44.0;
  static const double _buttonThickness = 4.0;
  static const double _buttonRadius = 12.0;
  static const double _equippedBadgeSize = 26.0;
  static const double _equippedBadgeOutset = 9.0;
  static const Duration _pressDuration = Duration(milliseconds: 90);

  final StoreItem item;
  final int userCoins;
  final String playerName;
  final String playerAvatarId;
  final String? playerPhotoUrl;
  final bool isLoading;
  final VoidCallback? onEquip;
  final VoidCallback? onBuy;
  final VoidCallback? onPreview;

  const StoreFrameCard({
    super.key,
    required this.item,
    required this.userCoins,
    required this.playerName,
    this.playerAvatarId = AvatarIds.defaultId,
    this.playerPhotoUrl,
    this.isLoading = false,
    this.onEquip,
    this.onBuy,
    this.onPreview,
  });

  @override
  Widget build(BuildContext context) {
    final canAfford = userCoins >= item.price;
    final displayName = item.name.trim().isNotEmpty
        ? item.name.trim()
        : AppStrings.frameDisplayName(item.id);

    final borderColor = item.isEquipped ? AppColors.primary : AppColors.ink;
    final boxShadows = item.isEquipped
        ? [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.22),
              offset: Offset.zero,
              blurRadius: 0,
              spreadRadius: 3.0,
            ),
            const BoxShadow(
              color: AppColors.primary,
              offset: Offset(0, 4),
              blurRadius: 0,
            ),
          ]
        : const [
            BoxShadow(
              color: AppColors.ink,
              offset: Offset(0, 4),
              blurRadius: 0,
            ),
          ];

    final stageRadius = BorderRadius.circular(_stageRadius);

    return Semantics(
      container: true,
      button: true,
      label:
          '$displayName çerçevesi, ${item.owned ? (item.isEquipped ? AppStrings.equippedStatus : AppStrings.equipAction) : '${item.price} jeton'}',
      child: Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          Container(
            key: ValueKey('card_body_${item.id}'),
            decoration: BoxDecoration(
              color: AppColors.card,
              borderRadius: AppDimens.borderRadiusListCard,
              border: Border.all(
                color: borderColor,
                width: AppDimens.borderThick,
              ),
              boxShadow: boxShadows,
            ),
            padding: const EdgeInsets.all(AppDimens.space8),
            child: LayoutBuilder(
              builder: (context, cardConstraints) {
                final stage = ClipRRect(
                  borderRadius: stageRadius,
                  child: AppPressable(
                    onTap: onPreview,
                    pressOffset: 0,
                    ensureMinTouchTarget: false,
                    feedbackEvent: null,
                    builder: (context, isPressed) {
                      return AnimatedScale(
                        scale: isPressed ? 0.98 : 1.0,
                        duration: _pressDuration,
                        curve: Curves.easeOut,
                        child: Container(
                          key: ValueKey('stage_${item.id}'),
                          height: cardConstraints.hasTightHeight
                              ? null
                              : _stageDefaultHeight,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            borderRadius: stageRadius,
                            gradient: RadialGradient(
                              center: Alignment.center,
                              radius: 0.90,
                              colors: [
                                isPressed
                                    ? AppColors.stageEdge
                                    : AppColors.stageCenter,
                                AppColors.stageEdge,
                              ],
                            ),
                          ),
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Zemin gölgesi elipsi (yalnızca dekoratif)
                              Positioned(
                                bottom: 9.0,
                                child: IgnorePointer(
                                  child: ExcludeSemantics(
                                    child: Container(
                                      key: ValueKey('stage_shadow_${item.id}'),
                                      width: 62.0,
                                      height: 9.0,
                                      decoration: BoxDecoration(
                                        color: AppColors.ink.withValues(
                                          alpha: 0.16,
                                        ),
                                        borderRadius: const BorderRadius.all(
                                          Radius.elliptical(31.0, 4.5),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),

                              // Avatar + Çerçeve önizlemesi (sahnede biraz yukarıda ortalı)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 10.0),
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    const baseSize = 72.0;
                                    final visualDef =
                                        VisualFrameRegistry.getDefinition(
                                      item.id,
                                    );
                                    if (visualDef == null) {
                                      return PlayerAvatar.selfMatch(
                                        name: playerName,
                                        frame: item.id,
                                        avatarId: playerAvatarId,
                                        photoUrl: playerPhotoUrl,
                                        size: baseSize,
                                      );
                                    }

                                    // Büyük görsel çerçevelerin sahne sınırına taşmaması için önizleme boyutunu sınırla
                                    final maxAllowedByWidth =
                                        constraints.maxWidth * 0.90;
                                    final maxAllowedFrame =
                                        constraints.hasBoundedHeight
                                            ? math.min(
                                                maxAllowedByWidth,
                                                constraints.maxHeight,
                                              )
                                            : maxAllowedByWidth;
                                    final idealFrameSize =
                                        baseSize / visualDef.innerRatio;
                                    final effectiveAvatarSize =
                                        idealFrameSize > maxAllowedFrame
                                            ? maxAllowedFrame *
                                                visualDef.innerRatio
                                            : baseSize;

                                    return PlayerAvatar.selfMatch(
                                      name: playerName,
                                      frame: item.id,
                                      avatarId: playerAvatarId,
                                      photoUrl: playerPhotoUrl,
                                      size: effectiveAvatarSize,
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                );

                return Column(
                  mainAxisSize: cardConstraints.hasTightHeight
                      ? MainAxisSize.max
                      : MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. Sahne (Önizleme Alanı)
                    if (cardConstraints.hasTightHeight)
                      Expanded(child: stage)
                    else
                      stage,

                    const SizedBox(height: AppDimens.space8),

                    // 2. Kalınlık Gölge Efektli Buton
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: _buildActionButton(context, canAfford),
                    ),
                  ],
                );
              },
            ),
          ),

          // Kuşanılan kartın sağ üst köşesinden taşan onay rozeti
          if (item.isEquipped)
            Positioned(
              top: -_equippedBadgeOutset,
              right: -_equippedBadgeOutset,
              child: _EquippedCheckBadge(
                key: ValueKey('equipped_badge_${item.id}'),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSlabButton({
    required Key key,
    required Color fillColor,
    required Color thicknessColor,
    required VoidCallback? onTap,
    required bool enablePress,
    required Widget child,
  }) {
    final borderRadius = BorderRadius.circular(_buttonRadius);
    final pressedFillColor = Color.lerp(fillColor, Colors.black, 0.14)!;
    final highlightColor = Colors.white.withValues(alpha: 0.28);
    const faceHeight = _buttonHeight - _buttonThickness;

    Widget buildBody(BuildContext context, bool isPressed) {
      final disableAnimations =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      final effectiveDuration =
          disableAnimations ? Duration.zero : _pressDuration;
      final activeFill = isPressed ? pressedFillColor : fillColor;

      return SizedBox(
        height: _buttonHeight,
        width: double.infinity,
        child: Stack(
          children: [
            // Basılınca gölge kaybolur, yüzey ve üstündeki 2 dp parlama şeridi birlikte 4 dp aşağı iner.
            AnimatedPositioned(
              duration: effectiveDuration,
              curve: Curves.easeOut,
              left: 0,
              right: 0,
              top: isPressed ? _buttonThickness : 0,
              height: faceHeight,
              child: Container(
                decoration: BoxDecoration(
                  color: activeFill,
                  borderRadius: borderRadius,
                  boxShadow: isPressed
                      ? const []
                      : [
                          BoxShadow(
                            color: thicknessColor,
                            offset: const Offset(0, _buttonThickness),
                            blurRadius: 0,
                          ),
                        ],
                ),
                child: ClipRRect(
                  borderRadius: borderRadius,
                  child: Stack(
                    children: [
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: 2.0,
                        child: ColoredBox(color: highlightColor),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimens.space8,
                        ),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: child,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!enablePress || onTap == null) {
      return SizedBox(
        key: key,
        height: _buttonHeight,
        width: double.infinity,
        child: Builder(
          builder: (context) => buildBody(context, false),
        ),
      );
    }

    return SizedBox(
      key: key,
      height: _buttonHeight,
      width: double.infinity,
      child: AppPressable(
        onTap: onTap,
        pressOffset: 0,
        ensureMinTouchTarget: false,
        feedbackEvent: null,
        builder: (context, isPressed) => buildBody(context, isPressed),
      ),
    );
  }

  Widget _buildActionButton(BuildContext context, bool canAfford) {
    if (isLoading) {
      return Container(
        key: const ValueKey('loading'),
        height: _buttonHeight,
        width: double.infinity,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(_buttonRadius),
        ),
        alignment: Alignment.center,
        child: const SizedBox(
          width: 20,
          height: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.ink),
          ),
        ),
      );
    }

    if (item.isEquipped) {
      // 1. Kuşanıldı (AppColors.primary zemin, koyu yeşil kalınlık, beyaz tik ve yazı — basma/onTap yok)
      return _buildSlabButton(
        key: const ValueKey('equipped'),
        fillColor: AppColors.primary,
        thicknessColor: AppColors.ink,
        onTap: null,
        enablePress: false,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(
              Icons.check_rounded,
              size: 16,
              color: AppColors.card,
            ),
            SizedBox(width: 4),
            Text(
              AppStrings.equippedStatus,
              maxLines: 1,
              style: TextStyle(
                fontFamily: AppTextStyles.fontFredoka,
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: AppColors.card,
              ),
            ),
          ],
        ),
      );
    }

    if (item.owned) {
      // 2. Sahipsin -> Kuşan (AppColors.actionBlue zemin, #1D5BA8 kalınlık, beyaz yazı)
      return _buildSlabButton(
        key: const ValueKey('equip'),
        fillColor: AppColors.actionBlue,
        thicknessColor: AppColors.actionBlueShadow,
        onTap: onEquip,
        enablePress: true,
        child: const Text(
          AppStrings.equipAction,
          maxLines: 1,
          style: TextStyle(
            fontFamily: AppTextStyles.fontFredoka,
            fontWeight: FontWeight.w700,
            fontSize: 14,
            color: AppColors.card,
          ),
        ),
      );
    }

    // 3 & 4. Satın Al (AppColors.coin / AppColors.surface zemin, koyu amber kalınlık)
    final buttonColor = canAfford ? AppColors.coin : AppColors.surface;
    final thicknessColor = canAfford
        ? AppColors.coinShadow
        : Color.lerp(AppColors.surface, AppColors.ink, 0.25)!;
    final textColor = canAfford ? AppColors.ink : AppColors.muted;

    return _buildSlabButton(
      key: ValueKey('buy_${item.id}'),
      fillColor: buttonColor,
      thicknessColor: thicknessColor,
      onTap: onBuy,
      enablePress: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CoinIcon(
            size: 18,
            opacity: canAfford ? 1.0 : 0.5,
          ),
          const SizedBox(width: 6),
          Text(
            '${item.price}',
            maxLines: 1,
            style: TextStyle(
              fontFamily: AppTextStyles.fontFredoka,
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}

/// Kuşanılan kartın sağ üst köşesinde gösterilen 26 dp onay rozeti (dekoratif).
class _EquippedCheckBadge extends StatelessWidget {
  const _EquippedCheckBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ExcludeSemantics(
        child: Container(
          width: StoreFrameCard._equippedBadgeSize,
          height: StoreFrameCard._equippedBadgeSize,
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.ink,
          ),
          padding: const EdgeInsets.all(3.0),
          child: Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.card,
            ),
            padding: const EdgeInsets.all(3.0),
            child: const DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary,
              ),
              child: Center(
                child: Icon(
                  Icons.check_rounded,
                  size: 11.0,
                  color: AppColors.card,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
