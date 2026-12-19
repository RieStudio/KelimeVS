import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/ads/ad_providers.dart';
import '../../../core/config/legal_documents.dart';
import '../../../core/legal/legal_consent_provider.dart';
import '../../../core/legal/legal_consent_state.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/kelime_vs_logo.dart';
import '../../../core/widgets/secondary_button.dart';

/// Reklam kişiselleştirme tercih ekranı.
///
/// İki seçenek eşit boyut, renk ve görsel ağırlıkta sunulur (öne çıkarma yok,
/// önceden seçili yok). Her iki seçimde de oyun kısıtlanmaz; reddedildiğinde
/// reklamlar kişiselleştirilmemiş (`npa=1`) olarak sunulur.
class AdConsentScreen extends ConsumerStatefulWidget {
  final bool allowBack;
  final ValueChanged<AdPersonalizationPreference>? onSelected;
  final Future<bool> Function(Uri url)? urlLauncher;

  const AdConsentScreen({
    super.key,
    this.allowBack = false,
    this.onSelected,
    this.urlLauncher,
  });

  @override
  ConsumerState<AdConsentScreen> createState() => _AdConsentScreenState();
}

class _AdConsentScreenState extends ConsumerState<AdConsentScreen> {
  bool _isSaving = false;

  Future<void> _openPrivacyPolicy() async {
    final uri = Uri.parse(LegalDocuments.privacyPolicyUrl);
    try {
      final ok = widget.urlLauncher != null
          ? await widget.urlLauncher!(uri)
          : await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(AppStrings.linkOpenError),
              backgroundColor: AppColors.danger,
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(AppStrings.linkOpenError),
              backgroundColor: AppColors.danger,
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    }
  }

  Future<void> _handleChoice(AdPersonalizationPreference preference) async {
    if (_isSaving) return;
    setState(() => _isSaving = true);
    try {
      await ref.read(legalConsentProvider.notifier).setAdPreference(preference);
      if (!mounted) return;
      unawaited(
        ref.read(adConsentProvider.notifier).onAdPreferenceChanged(preference),
      );
      widget.onSelected?.call(preference);
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: widget.allowBack && !_isSaving,
      child: Scaffold(
        key: const Key('ad_consent_screen'),
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final minContentHeight =
                  (constraints.maxHeight - AppDimens.space24 * 2)
                      .clamp(0.0, double.infinity);

              return SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimens.screenPaddingHorizontal,
                  vertical: AppDimens.space24,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minContentHeight),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: KelimeVSLogo()),
                      const SizedBox(height: AppDimens.space20),
                      Text(
                        AppStrings.adConsentTitle,
                        style: AppTextStyles.screenTitle.copyWith(
                          color: AppColors.ink,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppDimens.space12),

                      // Bilgilendirme Kartı + Aydınlatma Metni Bağlantısı
                      Container(
                        padding: const EdgeInsets.all(AppDimens.space16),
                        decoration: BoxDecoration(
                          color: AppColors.card,
                          borderRadius: AppDimens.borderRadiusListCard,
                          border: Border.all(
                            color: AppColors.mint,
                            width: AppDimens.borderThin,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              AppStrings.adConsentInfo,
                              style: AppTextStyles.bodyText.copyWith(
                                color: AppColors.ink,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: AppDimens.space12),
                            InkWell(
                              key: const Key('ad_consent_privacy_link'),
                              onTap: _openPrivacyPolicy,
                              borderRadius: BorderRadius.circular(8),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: AppDimens.space6,
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.shield_outlined,
                                      size: 18,
                                      color: AppColors.primary,
                                    ),
                                    const SizedBox(width: AppDimens.space8),
                                    Expanded(
                                      child: Text(
                                        AppStrings.legalConsentPrivacyLink,
                                        style: AppTextStyles.bodyText.copyWith(
                                          color: AppColors.primary,
                                          fontWeight: FontWeight.w800,
                                          decoration: TextDecoration.underline,
                                          decorationColor:
                                              AppColors.primary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppDimens.space4),
                                    const Icon(
                                      Icons.open_in_new,
                                      size: 16,
                                      color: AppColors.primary,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppDimens.space24),

                      // İki eşit ağırlıkta seçenek (öne çıkarma yok, ön seçim yok)
                      SecondaryButton(
                        key: const Key('ad_consent_personalized_button'),
                        text: AppStrings.adConsentAllowPersonalized,
                        onPressed: _isSaving
                            ? null
                            : () => _handleChoice(
                                  AdPersonalizationPreference.personalized,
                                ),
                      ),
                      const SizedBox(height: AppDimens.space12),
                      SecondaryButton(
                        key: const Key('ad_consent_non_personalized_button'),
                        text: AppStrings.adConsentContinueNonPersonalized,
                        onPressed: _isSaving
                            ? null
                            : () => _handleChoice(
                                  AdPersonalizationPreference.nonPersonalized,
                                ),
                      ),
                    ],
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
