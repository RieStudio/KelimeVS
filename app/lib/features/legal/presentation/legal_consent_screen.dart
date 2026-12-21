import 'dart:async';

import 'package:flutter/gestures.dart';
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
import '../../../core/widgets/game_checkbox.dart';
import '../../../core/widgets/kelime_vs_logo.dart';
import '../../../core/widgets/primary_button.dart';

/// Tek ekranlı ilk açılış yasal bilgilendirme ve reklam tercihi ekranı.
///
/// - Aydınlatma Metni ve Gizlilik Politikası yalnızca bilgilendirme bağlantısıdır
///   (onay kutusuna bağlı değildir).
/// - 1. Kutu (zorunlu): Kullanım Koşulları kabulü ve 13+ yaş beyanı.
/// - 2. Kutu (isteğe bağlı): Kişiselleştirilmiş reklam izni (işaretlenmezse
///   kişiselleştirilmemiş reklamlar `npa=1` ile devam eder).
/// - Sistem geri tuşuyla atlanamaz (`PopScope(canPop: false)`).
class LegalConsentScreen extends ConsumerStatefulWidget {
  final VoidCallback? onCompleted;
  final Future<bool> Function(Uri url)? urlLauncher;

  const LegalConsentScreen({
    super.key,
    this.onCompleted,
    this.urlLauncher,
  });

  @override
  ConsumerState<LegalConsentScreen> createState() => _LegalConsentScreenState();
}

class _LegalConsentScreenState extends ConsumerState<LegalConsentScreen> {
  bool _termsAndAgeAccepted = false;
  bool _personalizedAdsAllowed = false;
  bool _isSaving = false;
  late final TapGestureRecognizer _termsLinkRecognizer;

  @override
  void initState() {
    super.initState();
    final existingPref = ref.read(legalConsentProvider).adPreference;
    _personalizedAdsAllowed =
        existingPref == AdPersonalizationPreference.personalized;
    _termsLinkRecognizer = TapGestureRecognizer()
      ..onTap = () => _openExternalUrl(LegalDocuments.termsOfUseUrl);
  }

  @override
  void dispose() {
    _termsLinkRecognizer.dispose();
    super.dispose();
  }

  bool get _canContinue => _termsAndAgeAccepted && !_isSaving;

  Future<void> _openExternalUrl(String rawUrl) async {
    final uri = Uri.parse(rawUrl);
    try {
      final ok = widget.urlLauncher != null
          ? await widget.urlLauncher!(uri)
          : await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        _showLinkError();
      }
    } catch (_) {
      if (mounted) {
        _showLinkError();
      }
    }
  }

  void _showLinkError() {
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

  Future<void> _handleContinue() async {
    if (!_canContinue) return;
    setState(() => _isSaving = true);
    try {
      final adPreference = _personalizedAdsAllowed
          ? AdPersonalizationPreference.personalized
          : AdPersonalizationPreference.nonPersonalized;
      final notifier = ref.read(legalConsentProvider.notifier);
      await notifier.acceptLegalTerms();
      await notifier.setAdPreference(adPreference);
      if (!mounted) return;
      unawaited(
        ref
            .read(adConsentProvider.notifier)
            .onAdPreferenceChanged(adPreference),
      );
      widget.onCompleted?.call();
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        key: const Key('legal_consent_screen'),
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
                        AppStrings.legalConsentTitle,
                        style: AppTextStyles.screenTitle.copyWith(
                          color: AppColors.ink,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppDimens.space8),
                      Text(
                        AppStrings.legalConsentInfo,
                        style: AppTextStyles.bodyText.copyWith(
                          color: AppColors.muted,
                          height: 1.4,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppDimens.space12),

                      // Aydınlatma Metni ve Gizlilik Politikası (kutusuz bilgilendirme linki)
                      Center(
                        child: InkWell(
                          key: const Key('legal_consent_privacy_link'),
                          onTap: () => _openExternalUrl(
                            LegalDocuments.privacyPolicyUrl,
                          ),
                          borderRadius: AppDimens.borderRadiusFull,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDimens.space14,
                              vertical: AppDimens.space8,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.card,
                              borderRadius: AppDimens.borderRadiusFull,
                              border: Border.all(
                                color: AppColors.mint,
                                width: AppDimens.borderThin,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.shield_outlined,
                                  size: 16,
                                  color: AppColors.primary,
                                ),
                                const SizedBox(width: AppDimens.space6),
                                Flexible(
                                  child: Text(
                                    AppStrings.legalConsentPrivacyLink,
                                    style: AppTextStyles.secondaryText.copyWith(
                                      color: AppColors.primary,
                                      fontWeight: FontWeight.w800,
                                      decoration: TextDecoration.underline,
                                      decorationColor: AppColors.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AppDimens.space4),
                                const Icon(
                                  Icons.open_in_new,
                                  size: 14,
                                  color: AppColors.primary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppDimens.space20),

                      // Tek Kart: 1. Zorunlu (Kullanım Koşulları + 13+) & 2. İsteğe Bağlı (Reklam)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppDimens.space12,
                          vertical: AppDimens.space12,
                        ),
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
                            // 1. Zorunlu: Kullanım Koşulları + 13+
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                GameCheckbox(
                                  key: const Key('legal_consent_terms_checkbox'),
                                  value: _termsAndAgeAccepted,
                                  semanticLabel:
                                      '${AppStrings.legalConsentTermsLink}${AppStrings.legalConsentTermsAndAgeSuffix}',
                                  onChanged: _isSaving
                                      ? null
                                      : (val) => setState(
                                            () => _termsAndAgeAccepted = val,
                                          ),
                                ),
                                const SizedBox(width: AppDimens.space8),
                                Expanded(
                                  child: Text.rich(
                                    key: const Key(
                                      'legal_consent_terms_link_text',
                                    ),
                                    TextSpan(
                                      text: AppStrings.legalConsentTermsPrefix,
                                      style: AppTextStyles.bodyText.copyWith(
                                        color: AppColors.ink,
                                        fontWeight: FontWeight.w700,
                                        height: 1.35,
                                      ),
                                      children: [
                                        TextSpan(
                                          text:
                                              AppStrings.legalConsentTermsLink,
                                          style:
                                              AppTextStyles.bodyText.copyWith(
                                            color: AppColors.primary,
                                            fontWeight: FontWeight.w800,
                                            decoration:
                                                TextDecoration.underline,
                                            decorationColor: AppColors.primary,
                                          ),
                                          recognizer: _termsLinkRecognizer,
                                        ),
                                        TextSpan(
                                          text: AppStrings
                                              .legalConsentTermsAndAgeSuffix,
                                          style:
                                              AppTextStyles.bodyText.copyWith(
                                            color: AppColors.ink,
                                            fontWeight: FontWeight.w700,
                                            height: 1.35,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const Divider(
                              height: AppDimens.space16,
                              thickness: 1,
                              color: AppColors.surface,
                            ),
                            // 2. İsteğe bağlı: Kişiselleştirilmiş reklam tercihi
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _isSaving
                                  ? null
                                  : () => setState(
                                        () => _personalizedAdsAllowed =
                                            !_personalizedAdsAllowed,
                                      ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  GameCheckbox(
                                    key: const Key(
                                      'legal_consent_ads_checkbox',
                                    ),
                                    value: _personalizedAdsAllowed,
                                    semanticLabel: AppStrings
                                        .legalConsentPersonalizedAdsLabel,
                                    onChanged: _isSaving
                                        ? null
                                        : (val) => setState(
                                              () =>
                                                  _personalizedAdsAllowed = val,
                                            ),
                                  ),
                                  const SizedBox(width: AppDimens.space8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          AppStrings
                                              .legalConsentPersonalizedAdsLabel,
                                          style:
                                              AppTextStyles.bodyText.copyWith(
                                            color: AppColors.ink,
                                            fontWeight: FontWeight.w700,
                                            height: 1.35,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          AppStrings
                                              .legalConsentPersonalizedAdsHint,
                                          style: AppTextStyles.secondaryText
                                              .copyWith(
                                            fontSize: 12,
                                            color: AppColors.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppDimens.space24),

                      PrimaryButton(
                        key: const Key('legal_consent_continue_button'),
                        text: AppStrings.legalConsentContinue,
                        onPressed: _canContinue ? _handleContinue : null,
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
