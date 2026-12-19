import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/network_guard.dart';
import '../../../../core/strings/app_strings.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_dimens.dart';
import '../../../../core/theme/app_text_styles.dart';
import '../../../../core/widgets/primary_button.dart';
import '../../../../core/widgets/secondary_button.dart';
import '../../../auth/application/auth_notifier.dart';

/// Hesap silme onay diyaloğunu açar ve onaylanırsa [AuthNotifier.deleteAccount]
/// akışını çalıştırır. Hem Profil hem Ayarlar ekranı tarafından paylaşılır.
void showDeleteAccountDialog(BuildContext context, WidgetRef ref) {
  final authState = ref.read(authNotifierProvider);
  final dialogMessage = authState.isGoogleLinked
      ? '${AppStrings.deleteAccountDialogMessage}\n\n${AppStrings.deleteAccountGoogleReauthNote}'
      : AppStrings.deleteAccountDialogMessage;

  showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) {
      return AlertDialog(
        backgroundColor: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: AppDimens.borderRadiusDialog,
          side: const BorderSide(
            color: AppColors.ink,
            width: AppDimens.borderThick,
          ),
        ),
        title: const Text(
          AppStrings.deleteAccountDialogTitle,
          style: AppTextStyles.cardTitle,
        ),
        content: Text(dialogMessage, style: AppTextStyles.bodyText),
        actions: [
          PrimaryButton(
            text: AppStrings.deleteAccountConfirm,
            backgroundColor: AppColors.danger,
            shadowColor: AppColors.dangerDark,
            onPressed: () async {
              if (!ensureNetworkConnected(context, ref)) return;
              Navigator.of(dialogContext).pop();
              await _handleDeleteAccount(context, ref);
            },
          ),
          const SizedBox(height: AppDimens.space8),
          SecondaryButton(
            text: AppStrings.cancel,
            onPressed: () => Navigator.of(dialogContext).pop(),
          ),
        ],
      );
    },
  );
}

Future<void> _handleDeleteAccount(BuildContext context, WidgetRef ref) async {
  final success =
      await ref.read(authNotifierProvider.notifier).deleteAccount();

  if (!context.mounted) return;

  if (success) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          AppStrings.deleteAccountSuccess,
          style: TextStyle(
            fontFamily: AppTextStyles.fontNunito,
            fontWeight: FontWeight.w700,
          ),
        ),
        backgroundColor: AppColors.ink,
      ),
    );
    Navigator.of(context).popUntil((route) => route.isFirst);
  } else {
    final error = ref.read(authNotifierProvider).errorMessage;
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error,
            style: const TextStyle(
              fontFamily: AppTextStyles.fontNunito,
              fontWeight: FontWeight.w700,
            ),
          ),
          backgroundColor: AppColors.ink,
        ),
      );
    }
  }
}
