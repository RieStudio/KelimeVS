import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../network/network_status_provider.dart';
import '../strings/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import 'primary_button.dart';

/// Açılışta aktif internet bağlantısı bulunmadığında gösterilen tam ekran çevrimdışı sayfası.
class OfflineSplashScreen extends ConsumerStatefulWidget {
  static const String noInternetAsset = 'assets/icons/no_internet.svg';
  static const double maxIconSize = 180.0;

  final VoidCallback onRetry;
  final bool isChecking;

  const OfflineSplashScreen({
    super.key,
    required this.onRetry,
    this.isChecking = false,
  });

  @override
  ConsumerState<OfflineSplashScreen> createState() =>
      _OfflineSplashScreenState();
}

class _OfflineSplashScreenState extends ConsumerState<OfflineSplashScreen> {
  late final BannerSuppressionNotifier _suppressionNotifier;

  @override
  void initState() {
    super.initState();
    _suppressionNotifier = ref.read(bannerSuppressionProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _suppressionNotifier.suppress();
      }
    });
  }

  @override
  void dispose() {
    _suppressionNotifier.unsuppress();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('offline_splash_screen'),
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final iconSize = math.min(
              OfflineSplashScreen.maxIconSize,
              constraints.maxHeight * 0.25,
            );

            return CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimens.screenPaddingHorizontal,
                    ),
                    child: Column(
                      children: [
                        const Spacer(flex: 2),

                        // 1. Çevrimdışı SVG İllüstrasyonu (dekoratif, ekran okuyucu çift okuma yapmaz)
                        ExcludeSemantics(
                          child: SvgPicture.asset(
                            OfflineSplashScreen.noInternetAsset,
                            width: iconSize,
                            height: iconSize,
                            fit: BoxFit.contain,
                            excludeFromSemantics: true,
                          ),
                        ),

                        const SizedBox(height: AppDimens.space20),

                        // 2. Başlık
                        Text(
                          AppStrings.noInternetTitle,
                          style: AppTextStyles.screenTitle.copyWith(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppColors.ink,
                          ),
                          textAlign: TextAlign.center,
                        ),

                        const SizedBox(height: AppDimens.space12),

                        // 3. Açıklama
                        Text(
                          AppStrings.noInternetMessage,
                          style: AppTextStyles.bodyText.copyWith(
                            color: AppColors.muted,
                            fontSize: 15,
                            height: 1.4,
                          ),
                          textAlign: TextAlign.center,
                        ),

                        const Spacer(flex: 3),

                        // 4. Tekrar Dene Butonu
                        PrimaryButton(
                          key: const Key('offline_splash_retry_button'),
                          text: AppStrings.retryConnection,
                          onPressed: widget.isChecking ? null : widget.onRetry,
                        ),

                        const SizedBox(height: AppDimens.space24),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
