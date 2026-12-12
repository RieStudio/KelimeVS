import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';

/// "Arkadaşınla Oyna" ve "Arkadaş Ekle" ekranlarındaki satır içi kod giriş
/// alanları için ortak widget ve tutarlı stil.
class FriendCodeTextField extends StatelessWidget {
  final Key? fieldKey;
  final TextEditingController controller;
  final int maxLength;
  final List<TextInputFormatter> inputFormatters;
  final ValueChanged<String>? onSubmitted;
  final double textFontSize;
  final double textLetterSpacing;

  const FriendCodeTextField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.maxLength,
    required this.inputFormatters,
    this.onSubmitted,
    this.textFontSize = 20.0,
    this.textLetterSpacing = 1.8,
  });

  static TextStyle get sharedHintStyle => AppTextStyles.bodyText.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.0,
        color: AppColors.friendInputHint,
      );

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AppDimens.friendsInlineCodeHeight,
      child: TextField(
        key: fieldKey,
        controller: controller,
        textCapitalization: TextCapitalization.characters,
        autocorrect: false,
        enableSuggestions: false,
        maxLength: maxLength,
        maxLines: 1,
        textAlign: TextAlign.start,
        textAlignVertical: TextAlignVertical.center,
        inputFormatters: inputFormatters,
        style: TextStyle(
          fontFamily: AppTextStyles.fontFredoka,
          fontSize: textFontSize,
          fontWeight: FontWeight.w700,
          letterSpacing: textLetterSpacing,
          color: AppColors.friendInk,
        ),
        decoration: InputDecoration(
          counterText: '',
          isDense: true,
          hintText: AppStrings.friendsAddByCodePlaceholder,
          hintStyle: sharedHintStyle,
          filled: true,
          fillColor: AppColors.surface,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: AppDimens.space12,
            vertical: AppDimens.space12,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: AppDimens.borderRadiusInput,
            borderSide: const BorderSide(
              color: AppColors.friendInk,
              width: AppDimens.borderThin,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: AppDimens.borderRadiusInput,
            borderSide: const BorderSide(
              color: AppColors.friendPrimary,
              width: AppDimens.borderThick,
            ),
          ),
        ),
        onSubmitted: onSubmitted,
      ),
    );
  }
}
