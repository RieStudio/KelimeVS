import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/ads/ad_providers.dart';
import '../../../core/ads/ad_service.dart';
import '../../../core/audio/audio_settings_provider.dart';
import '../../../core/audio/feedback_provider.dart';
import '../../../core/audio/feedback_service.dart';
import '../../../core/config/ad_config.dart';
import '../../../core/config/app_config.dart';
import '../../../core/icons/app_icons.dart';
import '../../../core/legal/legal_consent_provider.dart';
import '../../../core/legal/legal_consent_state.dart';
import '../../../core/network/network_guard.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_icon_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../../gallery/component_gallery.dart';
import '../../auth/application/auth_notifier.dart';
import '../../profile/application/profile_notifier.dart';
import '../../profile/presentation/widgets/delete_account_dialog.dart';
import 'licenses_screen.dart';

/// Provider for retrieving application package information asynchronously.
final packageInfoProvider = FutureProvider<PackageInfo>((ref) async {
  return await PackageInfo.fromPlatform();
});

class SettingsScreen extends ConsumerWidget {
  /// Whether developer options (e.g. ComponentGallery) should be displayed.
  /// Defaults to [kDebugMode], but can be explicitly controlled in widget tests.
  final bool isDebug;

  /// Optional custom URL launcher for dependency injection in tests.
  final Future<bool> Function(Uri url)? urlLauncher;

  const SettingsScreen({
    super.key,
    this.isDebug = kDebugMode,
    this.urlLauncher,
  });

  Future<bool> _launchUrl(Uri url) async {
    if (urlLauncher != null) {
      return await urlLauncher!(url);
    }
    return await launchUrl(url, mode: LaunchMode.externalApplication);
  }

  void _showLinkError(BuildContext context) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(AppStrings.linkOpenError),
        backgroundColor: AppColors.danger,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _adPreferenceLabel(AdPersonalizationPreference preference) =>
      switch (preference) {
        AdPersonalizationPreference.personalized =>
          AppStrings.adPreferencePersonalized,
        AdPersonalizationPreference.nonPersonalized =>
          AppStrings.adPreferenceNonPersonalized,
        AdPersonalizationPreference.unset => AppStrings.adPreferenceUnset,
      };

  Future<void> _openExternalLink(
    BuildContext context,
    WidgetRef ref,
    String rawUrl,
  ) async {
    if (!ensureNetworkConnected(context, ref)) return;
    final uri = Uri.parse(rawUrl);
    try {
      final ok = await _launchUrl(uri);
      if (!ok && context.mounted) {
        _showLinkError(context);
      }
    } catch (_) {
      if (context.mounted) {
        _showLinkError(context);
      }
    }
  }

  void _showAdPreferenceDialog(BuildContext context, WidgetRef ref) {
    showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        Future<void> select(AdPersonalizationPreference choice) async {
          Navigator.of(dialogContext).pop();
          await ref.read(legalConsentProvider.notifier).setAdPreference(choice);
          unawaited(
            ref.read(adConsentProvider.notifier).onAdPreferenceChanged(choice),
          );
          if (context.mounted) {
            ScaffoldMessenger.of(context)
              ..hideCurrentSnackBar()
              ..showSnackBar(
                const SnackBar(
                  content: Text(AppStrings.adPreferenceUpdated),
                  backgroundColor: AppColors.ink,
                  behavior: SnackBarBehavior.floating,
                ),
              );
          }
        }

        return AlertDialog(
          key: const Key('settings_ad_preference_dialog'),
          backgroundColor: AppColors.card,
          shape: RoundedRectangleBorder(
            borderRadius: AppDimens.borderRadiusDialog,
            side: const BorderSide(
              color: AppColors.ink,
              width: AppDimens.borderThick,
            ),
          ),
          title: const Text(
            AppStrings.adPreferenceDialogTitle,
            style: AppTextStyles.cardTitle,
          ),
          content: const Text(
            AppStrings.adPreferenceDialogDescription,
            style: AppTextStyles.bodyText,
          ),
          actions: [
            SecondaryButton(
              key: const Key('settings_ad_pref_personalized_button'),
              text: AppStrings.adConsentAllowPersonalized,
              onPressed: () => select(AdPersonalizationPreference.personalized),
            ),
            const SizedBox(height: AppDimens.space8),
            SecondaryButton(
              key: const Key('settings_ad_pref_non_personalized_button'),
              text: AppStrings.adConsentContinueNonPersonalized,
              onPressed: () =>
                  select(AdPersonalizationPreference.nonPersonalized),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final versionAsync = ref.watch(packageInfoProvider);
    final allowMatchRequests =
        ref.watch(profileProvider.select((p) => p.allowMatchRequests));
    final audioSettings = ref.watch(audioSettingsProvider);
    final adConsent = ref.watch(adConsentProvider);
    final legalConsent = ref.watch(legalConsentProvider);
    final isAuthenticated =
        ref.watch(authNotifierProvider.select((a) => a.isAuthenticated));
    final showAdPrivacyOptions = AdConfig.isAdsEnabled &&
        adConsent.privacyOptionsStatus == AdConsentPrivacyStatus.required;

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            // Üst Başlık Çubuğu
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.screenPaddingHorizontal,
                vertical: AppDimens.space8,
              ),
              child: Row(
                children: [
                  AppIconButton(
                    key: const Key('settings_back_button'),
                    icon: AppIcons.back,
                    semanticLabel: AppStrings.back,
                    onTap: () => Navigator.of(context).pop(),
                  ),
                  const SizedBox(width: AppDimens.space12),
                  const Expanded(
                    child: FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        AppStrings.settingsTitle,
                        style: AppTextStyles.screenTitle,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Ayarlar Listesi
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final minContentHeight =
                      (constraints.maxHeight - AppDimens.space4 * 2)
                          .clamp(0.0, double.infinity);

                  return SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppDimens.screenPaddingHorizontal,
                      vertical: AppDimens.space4,
                    ),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: minContentHeight),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                    // 0. Oyun / Maç İstekleri Grubu
                    const Text(
                      AppStrings.settingsSectionMatchRequests,
                      style: AppTextStyles.sectionLabel,
                    ),
                    const SizedBox(height: AppDimens.space4),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: AppDimens.borderRadiusListCard,
                        border: Border.all(
                          color: AppColors.mint,
                          width: AppDimens.borderThin,
                        ),
                      ),
                      child: _SettingsSwitchTile(
                        key: const Key('settings_match_requests_tile'),
                        switchKey:
                            const Key('settings_allow_match_requests_switch'),
                        icon: Icons.sports_esports_outlined,
                        title: AppStrings.settingsAllowMatchRequestsTitle,
                        subtitle: AppStrings.settingsAllowMatchRequestsSubtitle,
                        value: allowMatchRequests,
                        onChanged: (newValue) async {
                          unawaited(
                            ref
                                .read(feedbackServiceProvider)
                                .play(GameSoundEvent.toggle),
                          );
                          final ok = await ref
                              .read(profileProvider.notifier)
                              .updateAllowMatchRequests(newValue);
                          if (!ok && context.mounted) {
                            ScaffoldMessenger.of(context).hideCurrentSnackBar();
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(AppStrings.settingsUpdateError),
                                backgroundColor: AppColors.danger,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                      ),
                    ),
                    const SizedBox(height: AppDimens.space8),

                    // 0.5. Ses ve Titreşim Grubu
                    const Text(
                      AppStrings.settingsSectionAudioHaptics,
                      style: AppTextStyles.sectionLabel,
                    ),
                    const SizedBox(height: AppDimens.space4),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: AppDimens.borderRadiusListCard,
                        border: Border.all(
                          color: AppColors.mint,
                          width: AppDimens.borderThin,
                        ),
                      ),
                      child: Column(
                        children: [
                          _SettingsSwitchTile(
                            key: const Key('settings_sound_effects_tile'),
                            switchKey: const Key('settings_sound_effects_switch'),
                            icon: Icons.volume_up_outlined,
                            title: AppStrings.settingsSoundEffectsTitle,
                            subtitle: AppStrings.settingsSoundEffectsSubtitle,
                            value: audioSettings.soundEnabled,
                            onChanged: (newValue) async {
                              final saveFuture = ref
                                  .read(audioSettingsProvider.notifier)
                                  .setSoundEnabled(newValue);
                              if (newValue) {
                                unawaited(
                                  ref
                                      .read(feedbackServiceProvider)
                                      .play(GameSoundEvent.toggle),
                                );
                              }
                              await saveFuture;
                            },
                          ),
                          const Divider(
                            height: 1,
                            thickness: 1,
                            color: AppColors.surface,
                          ),
                          _SettingsSwitchTile(
                            key: const Key('settings_haptics_tile'),
                            switchKey: const Key('settings_haptics_switch'),
                            icon: Icons.vibration_outlined,
                            title: AppStrings.settingsHapticsTitle,
                            subtitle: AppStrings.settingsHapticsSubtitle,
                            value: audioSettings.hapticsEnabled,
                            onChanged: (newValue) async {
                              final saveFuture = ref
                                  .read(audioSettingsProvider.notifier)
                                  .setHapticsEnabled(newValue);
                              unawaited(
                                ref.read(feedbackServiceProvider).play(
                                      GameSoundEvent.toggle,
                                      hapticOverride: newValue
                                          ? HapticPattern.mediumImpact
                                          : null,
                                    ),
                              );
                              await saveFuture;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimens.space8),

                    // 1. Yasal Grubu
                    const Text(
                      AppStrings.settingsSectionLegal,
                      style: AppTextStyles.sectionLabel,
                    ),
                    const SizedBox(height: AppDimens.space4),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: AppDimens.borderRadiusListCard,
                        border: Border.all(
                          color: AppColors.mint,
                          width: AppDimens.borderThin,
                        ),
                      ),
                      child: Column(
                        children: [
                          _SettingsTile(
                            key: const Key('settings_privacy_policy'),
                            icon: Icons.shield_outlined,
                            title: AppStrings.privacyPolicy,
                            trailing: const Icon(
                              Icons.open_in_new,
                              size: 18,
                              color: AppColors.muted,
                            ),
                            onTap: () => _openExternalLink(
                              context,
                              ref,
                              AppConfig.privacyPolicyUrl,
                            ),
                          ),
                          const Divider(
                            height: 1,
                            thickness: 1,
                            color: AppColors.surface,
                          ),
                          _SettingsTile(
                            key: const Key('settings_terms_of_use'),
                            icon: Icons.gavel_outlined,
                            title: AppStrings.termsOfUse,
                            trailing: const Icon(
                              Icons.open_in_new,
                              size: 18,
                              color: AppColors.muted,
                            ),
                            onTap: () => _openExternalLink(
                              context,
                              ref,
                              AppConfig.termsOfUseUrl,
                            ),
                          ),
                          const Divider(
                            height: 1,
                            thickness: 1,
                            color: AppColors.surface,
                          ),
                          _SettingsTile(
                            key: const Key('settings_ad_preference'),
                            icon: Icons.tune_outlined,
                            title: AppStrings.adPreferenceTitle,
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _adPreferenceLabel(legalConsent.adPreference),
                                  style: AppTextStyles.secondaryText,
                                ),
                                const SizedBox(width: AppDimens.space4),
                                const Icon(
                                  Icons.chevron_right,
                                  size: 20,
                                  color: AppColors.muted,
                                ),
                              ],
                            ),
                            onTap: () => _showAdPreferenceDialog(context, ref),
                          ),
                          const Divider(
                            height: 1,
                            thickness: 1,
                            color: AppColors.surface,
                          ),
                          _SettingsTile(
                            key: const Key('settings_licenses'),
                            icon: Icons.description_outlined,
                            title: AppStrings.thirdPartyLicenses,
                            trailing: const Icon(
                              Icons.chevron_right,
                              size: 20,
                              color: AppColors.muted,
                            ),
                            onTap: () {
                              final info = versionAsync.asData?.value;
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => LicensesScreen(
                                    applicationName: 'KelimeVS',
                                    applicationVersion: info != null
                                        ? 'v${info.version} (${info.buildNumber})'
                                        : null,
                                    applicationLegalese: AppStrings.copyright,
                                  ),
                                ),
                              );
                            },
                          ),
                          if (showAdPrivacyOptions) ...[
                            const Divider(
                              height: 1,
                              thickness: 1,
                              color: AppColors.surface,
                            ),
                            _SettingsTile(
                              key: const Key('settings_ad_privacy_options'),
                              icon: Icons.privacy_tip_outlined,
                              title: AppStrings.adPrivacyOptions,
                              trailing: const Icon(
                                Icons.chevron_right,
                                size: 20,
                                color: AppColors.muted,
                              ),
                              onTap: () async {
                                if (!ensureNetworkConnected(context, ref)) return;
                                await ref
                                    .read(adConsentProvider.notifier)
                                    .showPrivacyOptionsForm();
                              },
                            ),
                          ],
                          if (isAuthenticated) ...[
                            const Divider(
                              height: 1,
                              thickness: 1,
                              color: AppColors.surface,
                            ),
                            _SettingsTile(
                              key: const Key('settings_delete_account'),
                              icon: Icons.delete_outline_rounded,
                              title: AppStrings.deleteAccount,
                              iconColor: AppColors.dangerText,
                              titleColor: AppColors.dangerText,
                              trailing: const Icon(
                                Icons.chevron_right,
                                size: 20,
                                color: AppColors.dangerText,
                              ),
                              onTap: () =>
                                  showDeleteAccountDialog(context, ref),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: AppDimens.space8),

                    // 2. Destek Grubu
                    const Text(
                      AppStrings.settingsSectionSupport,
                      style: AppTextStyles.sectionLabel,
                    ),
                    const SizedBox(height: AppDimens.space4),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: AppDimens.borderRadiusListCard,
                        border: Border.all(
                          color: AppColors.mint,
                          width: AppDimens.borderThin,
                        ),
                      ),
                      child: _SettingsTile(
                        key: const Key('settings_contact_support'),
                        icon: Icons.mail_outline_rounded,
                        title: AppStrings.contactSupport,
                        subtitle: AppConfig.supportEmail,
                        trailing: const Icon(
                          Icons.chevron_right,
                          size: 20,
                          color: AppColors.muted,
                        ),
                        onTap: () async {
                          if (!ensureNetworkConnected(context, ref)) return;
                          final uri = Uri(
                            scheme: 'mailto',
                            path: AppConfig.supportEmail,
                            queryParameters: {
                              'subject': AppConfig.supportSubject,
                            },
                          );
                          try {
                            final ok = await _launchUrl(uri);
                            if (!ok && context.mounted) {
                              _showLinkError(context);
                            }
                          } catch (_) {
                            if (context.mounted) {
                              _showLinkError(context);
                            }
                          }
                        },
                      ),
                    ),

                    // 3. Geliştirici Grubu (Yalnızca isDebug == true)
                    if (isDebug) ...[
                      const SizedBox(height: AppDimens.space24),
                      const Text(
                        AppStrings.settingsSectionDeveloper,
                        style: AppTextStyles.sectionLabel,
                      ),
                      const SizedBox(height: AppDimens.space8),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: AppDimens.borderRadiusListCard,
                          border: Border.all(
                            color: AppColors.mint,
                            width: AppDimens.borderThin,
                          ),
                        ),
                        child: _SettingsTile(
                          key: const Key('settings_dev_gallery'),
                          icon: Icons.palette_outlined,
                          title: AppStrings.devComponentGallery,
                          trailing: const Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: AppColors.muted,
                          ),
                          onTap: () {
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const ComponentGallery(),
                              ),
                            );
                          },
                        ),
                      ),
                    ],

                    const SizedBox(height: AppDimens.space10),

                    // 4. Alt Bilgi / Sürüm Gösterimi
                    versionAsync.when(
                      data: (info) => Center(
                        child: Text(
                          AppStrings.appVersionFooter(
                            info.version,
                            info.buildNumber,
                          ),
                          style: AppTextStyles.secondaryText,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      loading: () => const Center(
                        child: SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      ),
                      error: (_, _) => Center(
                        child: Text(
                          AppStrings.appVersionFooter('1.0.0', '8'),
                          style: AppTextStyles.secondaryText,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppDimens.space4),
                    const Center(
                      child: _RieStudioFooterLogo(),
                    ),
                    const SizedBox(height: AppDimens.space6),
                  ],
                ),
                      ),
                    );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget trailing;
  final VoidCallback onTap;
  final Color? iconColor;
  final Color? titleColor;

  const _SettingsTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.trailing,
    required this.onTap,
    this.iconColor,
    this.titleColor,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppDimens.borderRadiusListCard,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppDimens.space16,
              vertical: AppDimens.space6,
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: iconColor ?? AppColors.ink,
                      width: AppDimens.borderThin,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    icon,
                    size: 17,
                    color: iconColor ?? AppColors.ink,
                  ),
                ),
              const SizedBox(width: AppDimens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTextStyles.playerName.copyWith(
                        fontSize: 15,
                        color: titleColor ?? AppColors.ink,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: AppTextStyles.secondaryText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppDimens.space8),
                trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  final Key? switchKey;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _SettingsSwitchTile({
    super.key,
    this.switchKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimens.space16,
        vertical: AppDimens.space6,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.surface,
              shape: BoxShape.circle,
              border: Border.all(
                color: AppColors.ink,
                width: AppDimens.borderThin,
              ),
            ),
            alignment: Alignment.center,
            child: Icon(
              icon,
              size: 20,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(width: AppDimens.space12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTextStyles.playerName.copyWith(
                    fontSize: 15,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: AppDimens.space4),
                Text(
                  subtitle,
                  style: AppTextStyles.secondaryText.copyWith(
                    fontSize: 13,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppDimens.space8),
          Switch(
            key: switchKey,
            value: value,
            activeThumbColor: AppColors.primary,
            activeTrackColor: AppColors.mint,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _RieStudioFooterLogo extends StatelessWidget {
  /// RieStudio alt bilgi (footer) logosunun ekrandaki dikey yüksekliği (dp).
  static const double footerLogoHeight = AppDimens.footerLogoHeight;

  const _RieStudioFooterLogo();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AppStrings.copyright,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Text(
              AppStrings.copyrightPrefix,
              style: AppTextStyles.secondaryText,
            ),
            const SizedBox(width: AppDimens.space6),
            Image.asset(
              'assets/images/riestudio_logo_black_trimmed.png',
              height: footerLogoHeight,
              fit: BoxFit.contain,
              semanticLabel: AppStrings.companyName,
              cacheHeight: 160,
              errorBuilder: (context, error, stackTrace) => Text(
                AppStrings.companyName,
                style: AppTextStyles.secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
