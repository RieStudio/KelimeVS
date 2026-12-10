import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/icons/app_icons.dart';
import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/utils/avatar_ids.dart';
import '../../../../core/widgets/app_icon_button.dart';

/// Profil ekranından açılan 4x2 gömülü avatar seçici alt paneli.
class AvatarPickerBottomSheet extends StatefulWidget {
  final String selectedAvatarId;
  final bool isPhotoActive;
  final ValueChanged<String> onSelect;

  const AvatarPickerBottomSheet({
    super.key,
    required this.selectedAvatarId,
    this.isPhotoActive = false,
    required this.onSelect,
  });

  @override
  State<AvatarPickerBottomSheet> createState() =>
      _AvatarPickerBottomSheetState();
}

class _AvatarPickerBottomSheetState extends State<AvatarPickerBottomSheet> {
  String? _activeSelection;
  bool _isClosing = false;
  Timer? _closeTimer;

  @override
  void initState() {
    super.initState();
    _activeSelection = widget.isPhotoActive
        ? null
        : AvatarIds.normalize(widget.selectedAvatarId);
  }

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  void _handleTap(String avatarId) {
    if (_isClosing) return;

    if (!widget.isPhotoActive && avatarId == _activeSelection) {
      _isClosing = true;
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _activeSelection = avatarId;
      _isClosing = true;
    });

    widget.onSelect(avatarId);

    final disableAnimations =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnimations) {
      Navigator.of(context).pop();
    } else {
      _closeTimer = Timer(const Duration(milliseconds: 150), () {
        if (mounted) {
          Navigator.of(context).pop();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final topRowIds = AvatarIds.all.sublist(0, 4); // m1..m4
    final bottomRowIds = AvatarIds.all.sublist(4, 8); // f1..f4

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(24),
        ),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.screenPaddingHorizontal,
        vertical: AppDimens.space16,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Üst Çubuk: Başlık ve Kapat Butonu
            Row(
              children: [
                Expanded(
                  child: Text(
                    AppStrings.avatarPickerTitle,
                    style: AppTextStyles.cardTitle.copyWith(fontSize: 20),
                  ),
                ),
                AppIconButton(
                  icon: AppIcons.close,
                  semanticLabel: AppStrings.close,
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppDimens.space16),
            _buildRow(topRowIds),
            const SizedBox(height: AppDimens.space12),
            _buildRow(bottomRowIds),
            const SizedBox(height: AppDimens.space12),
          ],
        ),
      ),
    );
  }

  Widget _buildRow(List<String> ids) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < ids.length; i++) ...[
          if (i > 0) const SizedBox(width: AppDimens.space8),
          Expanded(
            child: Center(
              child: _AvatarGridOption(
                avatarId: ids[i],
                isSelected: ids[i] == _activeSelection,
                onTap: () => _handleTap(ids[i]),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _AvatarGridOption extends StatelessWidget {
  final String avatarId;
  final bool isSelected;
  final VoidCallback onTap;

  const _AvatarGridOption({
    required this.avatarId,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 2.0;
    final cacheW = (72 * dpr).round().clamp(1, 512);

    return Semantics(
      button: true,
      selected: isSelected,
      label: AppStrings.avatarOptionSemantics(avatarId),
      child: GestureDetector(
        key: Key('avatar_option_$avatarId'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: 44,
            minHeight: 44,
            maxWidth: 72,
            maxHeight: 72,
          ),
          child: AspectRatio(
            aspectRatio: 1,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.bright,
                    border: Border.all(
                      color: isSelected
                          ? AppColors.ink
                          : AppColors.ink.withValues(alpha: 0.22),
                      width: isSelected ? 3.0 : 1.5,
                    ),
                  ),
                  padding: EdgeInsets.all(isSelected ? 2.0 : 0.0),
                  child: ClipOval(
                    child: Image.asset(
                      AvatarIds.assetPath(avatarId),
                      fit: BoxFit.cover,
                      filterQuality: FilterQuality.medium,
                      cacheWidth: cacheW,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
                if (isSelected)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      key: Key('avatar_selected_badge_$avatarId'),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.ink,
                        border: Border.all(
                          color: AppColors.card,
                          width: 2.0,
                        ),
                      ),
                      child: const Center(
                        child: AppIcon(
                          AppIcons.check,
                          size: 12,
                          color: AppColors.card,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
