import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/legal_documents.dart';
import '../../../core/legal/legal_consent_provider.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/game_checkbox.dart';
import '../../../core/widgets/kelime_vs_logo.dart';
import '../../../core/widgets/primary_button.dart';

/// İlk açılış yasal bilgilendirme, Kullanım Koşulları onayı ve 13+ yaş beyanı ekranı.
///
/// - Aydınlatma Metni ve Gizlilik Politikası yalnızca bilgilendirme bağlantısıdır
///   (onay kutusuna bağlı değildir).
/// - "Devam" butonu yalnızca Kullanım Koşulları kabul kutusu ve 13+ yaş beyanı
///   birlikte işaretlendiğinde aktif olur.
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
  bool _termsAccepted = false;
  bool _ageConfirmed = false;
  bool _isSaving = false;
  late final TapGestureRecognizer _termsLinkRecognizer;

  @override
  void initState() {
    super.initState();
    _termsLinkRecognizer = TapGestureRecognizer()
      ..onTap = () => _openExternalUrl(LegalDocuments.termsOfUseUrl);
  }

  @override
  void dispose() {
    _termsLinkRecognizer.dispose();
    super.dispose();
  }

  bool get _canContinue => _termsAccepted && _ageConfirmed && !_isSaving;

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
      await ref.read(legalConsentProvider.notifier).acceptLegalTerms();
      if (!mounted) return;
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
                      const SizedBox(height: AppDimens.space12),

                      // Bilgilendirme Kartı + Aydınlatma Metni Bağlantısı (kutusuz)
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
                              AppStrings.legalConsentInfo,
                              style: AppTextStyles.bodyText.copyWith(
                                color: AppColors.ink,
                                height: 1.45,
                              ),
                            ),
                            const SizedBox(height: AppDimens.space12),
                            InkWell(
                              key: const Key('legal_consent_privacy_link'),
                              onTap: () => _openExternalUrl(
                                LegalDocuments.privacyPolicyUrl,
                              ),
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
                      const SizedBox(height: AppDimens.space16),

                      // Onay Kutuları Kartı (Kullanım Koşulları + 13+ Yaş Beyanı)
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
                            // 1. Kullanım Koşulları kabul kutusu
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                GameCheckbox(
                                  key: const Key('legal_consent_terms_checkbox'),
                                  value: _termsAccepted,
                                  semanticLabel:
                                      '${AppStrings.legalConsentTermsLink}${AppStrings.legalConsentTermsSuffix}',
                                  onChanged: _isSaving
                                      ? null
                                      : (val) => setState(
                                            () => _termsAccepted = val,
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
                                            decorationColor:
                                                AppColors.primary,
                                          ),
                                          recognizer: _termsLinkRecognizer,
                                        ),
                                        TextSpan(
                                          text: AppStrings
                                              .legalConsentTermsSuffix,
                                          style:
                                              AppTextStyles.bodyText.copyWith(
                                            color: AppColors.ink,
                                            fontWeight: FontWeight.w700,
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
                            // 2. 13 yaşını doldurdum beyanı
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: _isSaving
                                  ? null
                                  : () => setState(
                                        () => _ageConfirmed = !_ageConfirmed,
                                      ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  GameCheckbox(
                                    key: const Key(
                                      'legal_consent_age_checkbox',
                                    ),
                                    value: _ageConfirmed,
                                    semanticLabel:
                                        AppStrings.legalConsentAgeLabel,
                                    onChanged: _isSaving
                                        ? null
                                        : (val) => setState(
                                              () => _ageConfirmed = val,
                                            ),
                                  ),
                                  const SizedBox(width: AppDimens.space8),
                                  Expanded(
                                    child: Text(
                                      AppStrings.legalConsentAgeLabel,
                                      style: AppTextStyles.bodyText.copyWith(
                                        color: AppColors.ink,
                                        fontWeight: FontWeight.w700,
                                      ),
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
