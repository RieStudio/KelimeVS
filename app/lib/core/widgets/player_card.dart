import 'package:flutter/material.dart';

import '../strings/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import 'smooth_progress_bar.dart';

/// DESIGN.md Bölüm 6: Oyuncu Kartı (Maç Ekranı)
///
/// Zemin card, 3 px ink kenarlık, köşe 20. Avatar 36, ad, skor (Fredoka 34).
/// Sırası olan oyuncunun kartı süre göstergesidir:
/// Kartın içinde bright bir dolgu soldan sağa kalan süre oranında uzanır ve sağdan sola azalır;
/// ad altında "N sn" yazar. Sırası olmayan kartta dolgu ve süre yazısı yoktur.
/// Kalan süre 5 saniyeye inince dolgu dangerSoft (açık kırmızı) tonuna 200 ms'de geçer.
/// Dolgu semantik olarak "Kalan süre" progressbar olarak etiketlenir.
class PlayerCard extends StatelessWidget {
  final String name;
  final int score;
  final Widget avatar;
  final bool isActive;
  final int? remainingSeconds;
  final double? timeProgress;
  final int maxSeconds;
  final bool isPaused;

  const PlayerCard({
    super.key,
    required this.name,
    required this.score,
    required this.avatar,
    this.isActive = false,
    this.remainingSeconds,
    this.timeProgress,
    this.maxSeconds = 20,
    this.isPaused = false,
  });

  @override
  Widget build(BuildContext context) {
    final clampedSec = remainingSeconds?.clamp(0, maxSeconds);
    final isDanger = clampedSec != null && clampedSec <= 5;
    final fillColor = isDanger ? AppColors.dangerSoft : AppColors.bright;
    final totalDurationMs = maxSeconds * 1000;
    final remainingMs = timeProgress != null
        ? (timeProgress! * totalDurationMs).round()
        : (clampedSec != null ? clampedSec * 1000 : 0);

    return Container(
      constraints: const BoxConstraints(minHeight: 64),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: AppDimens.borderRadiusListCard,
        border: Border.all(
          color: AppColors.ink,
          width: AppDimens.borderThick,
        ),
        boxShadow: const [
          BoxShadow(
            color: AppColors.ink,
            offset: Offset(0, 3),
            blurRadius: 0,
            spreadRadius: 0,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppDimens.radiusListCard - AppDimens.borderThick),
        child: Stack(
          children: [
            // Kalan süre ilerleme dolgusu (sadece aktif oyuncuda, pürüzsüz akış)
            if (isActive)
              Positioned.fill(
                child: Semantics(
                  label: AppStrings.timeLeftLabel,
                  value: clampedSec != null
                      ? '$clampedSec${AppStrings.secondsSuffix}'
                      : null,
                  container: true,
                  child: SmoothProgressBar(
                    totalDurationMs: totalDurationMs,
                    remainingMs: remainingMs,
                    isActive: isActive,
                    isPaused: isPaused,
                    fillColor: fillColor,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      color: fillColor,
                    ),
                  ),
                ),
              ),

            // İçerik: Avatar, Ad (+ opsiyonel Durum Notu / Kalan Süre) ve Skor
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.space6,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 58),
                child: Row(
                  children: [
                    avatar,
                    const SizedBox(width: AppDimens.space6),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LayoutBuilder(
                          builder: (context, constraints) {
                            // M-#### ve kısa adlar her zaman küçülerek TAM görünsün;
                            // Uzun özel takma adlar için aşırı küçülmeyi önleyen kısaltma (…) korunsun.
                            final bool isLongName = name.length > 8;
                            return FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: isLongName
                                  ? ConstrainedBox(
                                      constraints: BoxConstraints(
                                        maxWidth: constraints.maxWidth.isFinite
                                            ? (constraints.maxWidth > 0
                                                ? constraints.maxWidth * 1.5
                                                : 0.0)
                                            : double.infinity,
                                      ),
                                      child: Text(
                                        name,
                                        style: AppTextStyles.playerName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    )
                                  : Text(
                                      name,
                                      style: AppTextStyles.playerName,
                                      maxLines: 1,
                                      softWrap: false,
                                    ),
                            );
                          },
                        ),
                        if (isActive && clampedSec != null)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '$clampedSec${AppStrings.secondsSuffix}',
                              style: AppTextStyles.secondaryText,
                              maxLines: 1,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: AppDimens.space4),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 34),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '$score',
                        style: AppTextStyles.scoreSmall,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          ],
        ),
      ),
    );
  }
}

