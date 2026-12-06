import 'package:flutter/material.dart';

import '../../features/profile/domain/energy_state.dart';
import '../strings/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import 'energy_icon.dart';

/// DESIGN.md Bölüm 7: 9b) Enerji Hapı (EnergyPill)
/// Beyaz hap (`card`), 2 px `ink` kenarlık, tam yuvarlak köşeler.
/// İçinde `coin` renkli yıldırım simgesi ve güncel enerji sayısı.
class EnergyPill extends StatelessWidget {
  final int current;
  final int max;
  final VoidCallback? onTap;

  const EnergyPill({
    super.key,
    required this.current,
    this.max = EnergyState.defaultMax,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasOverflow = current > max;
    final content = Semantics(
      label: AppStrings.energyPillSemantics(current, max),
      button: onTap != null,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDimens.space10,
          vertical: AppDimens.space6,
        ),
        decoration: BoxDecoration(
          color: hasOverflow
              ? AppColors.coin.withValues(alpha: 0.25)
              : AppColors.card,
          borderRadius: AppDimens.borderRadiusFull,
          border: Border.all(
            color: hasOverflow ? AppColors.primary : AppColors.ink,
            width: AppDimens.borderThin,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Enerji Rozeti
            const EnergyIcon(size: 24),
            const SizedBox(width: AppDimens.space6),
            // Sayı
            Text(
              hasOverflow ? '$current/$max' : '$current',
              style: TextStyle(
                fontFamily: AppTextStyles.fontFredoka,
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: hasOverflow ? AppColors.primary : AppColors.ink,
                height: 1.0,
              ),
            ),
          ],
        ),
      ),
    );

    if (onTap != null) {
      return GestureDetector(
        key: const Key('energy_pill_button'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: content,
      );
    }

    return content;
  }
}
