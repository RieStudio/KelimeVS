import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/update/app_update_notifier.dart';
import '../../../core/widgets/kelime_vs_logo.dart';
import '../../../core/widgets/primary_button.dart';

/// Google Play'de zorunlu (immediate) güncelleme mevcutken gösterilen,
/// geri tuşuyla kapatılamayan tam ekran güncelleme kilidi.
class ForceUpdateScreen extends ConsumerWidget {
  const ForceUpdateScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final updateState = ref.watch(appUpdateProvider);
    final isBusy = updateState.isChecking || updateState.isImmediateFlowActive;

    return PopScope(
      canPop: false,
      child: ColoredBox(
        key: const Key('force_update_screen'),
        color: AppColors.surface,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.screenPaddingHorizontal,
                        vertical: AppDimens.space24,
                      ),
                      child: Column(
                        children: [
                          const SizedBox(height: AppDimens.space16),
                          const KelimeVSLogo(fontSize: 32),
                          const Spacer(flex: 2),
                          const _UpdateBadgeIcon(),
                          const SizedBox(height: AppDimens.space24),
                          Text(
                            AppStrings.forceUpdateTitle,
                            key: const Key('force_update_title'),
                            style: AppTextStyles.screenTitle.copyWith(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: AppDimens.space12),
                          Text(
                            AppStrings.forceUpdateMessage,
                            key: const Key('force_update_message'),
                            style: AppTextStyles.bodyText.copyWith(
                              color: AppColors.muted,
                              fontSize: 15,
                              height: 1.45,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          if (updateState.storeOpenFailed) ...[
                            const SizedBox(height: AppDimens.space16),
                            Container(
                              key: const Key('force_update_store_error'),
                              padding: const EdgeInsets.all(AppDimens.space12),
                              decoration: BoxDecoration(
                                color: AppColors.dangerSurface,
                                borderRadius: AppDimens.borderRadiusButton,
                                border: Border.all(
                                  color: AppColors.dangerSoft,
                                  width: AppDimens.borderThin,
                                ),
                              ),
                              child: Text(
                                AppStrings.forceUpdateStoreError,
                                style: AppTextStyles.bodyText.copyWith(
                                  color: AppColors.danger,
                                  fontSize: 13,
                                  height: 1.35,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                          const Spacer(flex: 3),
                          PrimaryButton(
                            key: const Key('force_update_button'),
                            text: isBusy
                                ? AppStrings.forceUpdateChecking
                                : AppStrings.forceUpdateButton,
                            onPressed: isBusy
                                ? null
                                : () => ref
                                    .read(appUpdateProvider.notifier)
                                    .onUpdatePressed(),
                          ),
                          const SizedBox(height: AppDimens.space12),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _UpdateBadgeIcon extends StatelessWidget {
  const _UpdateBadgeIcon();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 96,
        height: 96,
        decoration: BoxDecoration(
          color: AppColors.mint,
          shape: BoxShape.circle,
          border: Border.all(
            color: AppColors.ink,
            width: AppDimens.borderThick,
          ),
        ),
        child: const Center(
          child: SizedBox(
            width: 44,
            height: 44,
            child: CustomPaint(
              painter: _UpArrowPainter(),
            ),
          ),
        ),
      ),
    );
  }
}

class _UpArrowPainter extends CustomPainter {
  const _UpArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 44.0;
    final sy = size.height / 44.0;
    final paint = Paint()
      ..color = AppColors.ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0 * sx
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final arrow = Path()
      ..moveTo(22.0 * sx, 30.0 * sy)
      ..lineTo(22.0 * sx, 9.0 * sy)
      ..moveTo(12.0 * sx, 19.0 * sy)
      ..lineTo(22.0 * sx, 9.0 * sy)
      ..lineTo(32.0 * sx, 19.0 * sy);
    canvas.drawPath(arrow, paint);

    final base = Path()
      ..moveTo(11.0 * sx, 36.0 * sy)
      ..lineTo(33.0 * sx, 36.0 * sy);
    canvas.drawPath(base, paint);
  }

  @override
  bool shouldRepaint(covariant _UpArrowPainter oldDelegate) => false;
}
