import 'package:flutter/material.dart';

import '../icons/app_icons.dart';
import '../strings/app_strings.dart';
import '../theme/app_colors.dart';
import '../theme/app_dimens.dart';
import '../theme/app_text_styles.dart';
import '../utils/bot_avatar_resolver.dart';
import '../utils/bot_frame_resolver.dart';
import '../utils/display_name_resolver.dart';
import '../../features/game/domain/history/match_history_entry.dart';
import 'player_avatar.dart';
import 'result_badge.dart';

/// DESIGN.md Bölüm 6: Maç Kartı (Ana ekran listesi)
/// Tüm kart tek dokunma alanı. Soldan sağa:
/// avatar 40 · ad (Nunito 16/800, tek satır, dikey ortalı, FittedBox) ·
/// skor (Fredoka 22, içeriği kadar, ortalı) · sonuç etiketi (içeriği kadar) · sağ ok 16.
/// Kenarlık: kazanılan maç mint, kaybedilen maç dangerSoft.
class MatchCard extends StatelessWidget {
  final MatchHistoryEntry entry;
  final VoidCallback? onTap;

  const MatchCard({
    super.key,
    required this.entry,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isWon = entry.result == MatchResult.win;
    final borderColor = isWon ? AppColors.mint : AppColors.dangerSoft;

    final resolved = DisplayNameResolver.resolve(
      nickname: entry.opponentName,
      uid: entry.opponentUid,
    );
    final displayName = resolved == AppStrings.defaultPlayerName &&
            entry.opponentName.trim().isEmpty &&
            (entry.opponentUid == null || entry.opponentUid!.trim().isEmpty)
        ? AppStrings.opponent
        : resolved;

    return Semantics(
      button: true,
      label: '$displayName, ${entry.myScore} – ${entry.opponentScore}, '
          '${isWon ? AppStrings.won : AppStrings.lost}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimens.space16,
            vertical: AppDimens.space12,
          ),
          decoration: BoxDecoration(
            color: AppColors.card,
            borderRadius: AppDimens.borderRadiusListCard,
            border: Border.all(
              color: borderColor,
              width: AppDimens.borderThin,
            ),
          ),
          child: Row(
            children: [
              // 1. Rakip Avatarı (40 px)
              PlayerAvatar.opponent(
                name: displayName,
                frame: entry.botlaOynandi
                    ? BotFrameResolver.resolve(entry.opponentName)
                    : entry.opponentFrame,
                avatarId: entry.botlaOynandi
                    ? BotAvatarResolver.resolve(entry.opponentName)
                    : entry.opponentAvatarId,
                photoUrl: entry.botlaOynandi ? null : entry.opponentPhotoUrl,
                size: AppDimens.avatarList,
                borderWidth: AppDimens.borderThin,
              ),

              const SizedBox(width: AppDimens.space10),

              // 2. Rakip Adı (Expanded, FittedBox ile küçülür, gerekirse ellipsis)
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    displayName,
                    style: AppTextStyles.playerName.copyWith(
                      color: AppColors.ink,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),

              const SizedBox(width: AppDimens.space8),

              // 3. Skor (Fredoka 22, içeriği kadar, ortalı)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 54),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    '${entry.myScore}${AppStrings.scoreDash}${entry.opponentScore}',
                    style: const TextStyle(
                      fontFamily: AppTextStyles.fontFredoka,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: AppColors.ink,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),

              const SizedBox(width: AppDimens.space8),

              // 4. Sonuç Etiketi (ResultBadge, içeriği kadar)
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 78),
                child: isWon
                    ? const ResultBadge.won(
                        width: null,
                        padding: EdgeInsets.symmetric(
                          horizontal: AppDimens.space8,
                        ),
                      )
                    : const ResultBadge.lost(
                        width: null,
                        padding: EdgeInsets.symmetric(
                          horizontal: AppDimens.space8,
                        ),
                      ),
              ),

              const SizedBox(width: AppDimens.space8),

              // 5. Sağ Ok (16 px)
              const AppIcon(
                AppIcons.arrowList,
                size: 16,
                color: AppColors.ink,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
