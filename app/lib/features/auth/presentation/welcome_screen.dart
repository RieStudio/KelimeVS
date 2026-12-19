import 'dart:async';
import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/network_guard.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_dimens.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/kelime_vs_logo.dart';
import '../../../core/widgets/primary_button.dart';
import '../../../core/widgets/secondary_button.dart';
import '../../profile/application/profile_notifier.dart';
import '../../profile/data/profile_api_client.dart';
import '../application/auth_notifier.dart';
import '../domain/auth_link_result.dart';

/// Giriş (Karşılama) Ekranı.
///
/// Kullanıcıya iki net seçenek sunar:
/// 1. "Google ile Giriş Yap" (PrimaryButton)
/// 2. "Misafir Olarak Devam Et" (SecondaryButton - anonim giriş başlatır, ad sormaz)
///
/// Misafir kullanıcıların adı sunucu tarafından otomatik M-#### olarak atanır.
class WelcomeScreen extends ConsumerStatefulWidget {
  final VoidCallback? onComplete;
  final Future<bool> Function(Uri)? urlLauncher;

  const WelcomeScreen({super.key, this.onComplete, this.urlLauncher});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  bool _isBusy = false;

  String _mapErrorToMessage(Object error) {
    if (error is ProfileSyncException) {
      return AppStrings.serverProfileLoadError;
    }
    if (error is SocketException ||
        error is HttpException ||
        error is TimeoutException) {
      return AppStrings.networkError;
    }
    if (error is FirebaseAuthException) {
      if (error.code == 'network-request-failed') {
        return AppStrings.networkError;
      }
      return AppStrings.authServiceError;
    }
    final errStr = error.toString().toLowerCase();
    if (errStr.contains('socket') ||
        errStr.contains('network') ||
        errStr.contains('connection') ||
        errStr.contains('timed out')) {
      return AppStrings.networkError;
    }
    return AppStrings.authGenericError;
  }

  Future<void> _handleGuestSignIn() async {
    if (_isBusy) return;
    if (!ensureNetworkConnected(context, ref)) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(authNotifierProvider.notifier).signInAsGuest();
      if (!mounted) return;

      final profile = ref.read(profileProvider);
      if (profile.hasNickname) {
        widget.onComplete?.call();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(AppStrings.serverProfileLoadError)),
        );
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[WelcomeScreen] _handleGuestSignIn error: $e\n$st');
      }
      if (mounted) {
        final message = _mapErrorToMessage(e);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleGoogleSignIn() async {
    if (_isBusy) return;
    if (!ensureNetworkConnected(context, ref)) return;

    setState(() => _isBusy = true);
    try {
      final result =
          await ref.read(authNotifierProvider.notifier).signInWithGoogle();

      if (!mounted) return;

      if (result is AuthLinkError) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(result.message)),
        );
      } else if (result is AuthLinkSuccess) {
        final profile = ref.read(profileProvider);
        if (profile.hasNickname) {
          widget.onComplete?.call();
        }
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[WelcomeScreen] _handleGoogleSignIn error: $e\n$st');
      }
      if (mounted) {
        final message = _mapErrorToMessage(e);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isBusy = false);
      }
    }
  }

  Future<void> _handleOpenLegalUrl(String rawUrl) async {
    if (!ensureNetworkConnected(context, ref)) return;
    final uri = Uri.parse(rawUrl);
    try {
      final ok = widget.urlLauncher != null
          ? await widget.urlLauncher!(uri)
          : await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!ok && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(AppStrings.linkOpenError)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text(AppStrings.linkOpenError)),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authNotifierProvider);
    final profile = ref.watch(profileProvider);
    final isBusy = _isBusy || authState.isLoading || profile.isSyncing;

    return PopScope(
      canPop: !isBusy,
      child: Scaffold(
        key: const Key('welcome_screen'),
        backgroundColor: AppColors.surface,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: AppDimens.screenPaddingHorizontal,
                vertical: AppDimens.screenPaddingTop,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: KelimeVSLogo()),
                  const SizedBox(height: AppDimens.space24),

                  Text(
                    AppStrings.welcomeTitle,
                    style: AppTextStyles.screenTitle.copyWith(
                      color: AppColors.ink,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppDimens.space8),

                  Text(
                    AppStrings.slogan,
                    style: AppTextStyles.bodyText.copyWith(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppDimens.space32),

                  if (isBusy) ...[
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: AppDimens.space20),
                        child: SizedBox(
                          width: 28,
                          height: 28,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(AppColors.ink),
                          ),
                        ),
                      ),
                    ),
                  ],

                  // 1. Google ile Giriş Yap Butonu (PrimaryButton)
                  PrimaryButton(
                    key: const Key('welcome_google_sign_in_button'),
                    text: AppStrings.signInWithGoogle,
                    onPressed: isBusy ? null : _handleGoogleSignIn,
                  ),
                  const SizedBox(height: AppDimens.space12),

                  // 2. Misafir Olarak Devam Et Butonu (SecondaryButton)
                  SecondaryButton(
                    key: const Key('welcome_guest_sign_in_button'),
                    text: AppStrings.continueAsGuest,
                    onPressed: isBusy ? null : _handleGuestSignIn,
                  ),
                  const SizedBox(height: AppDimens.space24),

                  // Yasal Bilgilendirme Bağlantıları (örtük onay ifadesi olmadan)
                  Center(
                    child: Text.rich(
                      key: const Key('welcome_legal_links_text'),
                      TextSpan(
                        children: [
                          TextSpan(
                            text: AppStrings.privacyPolicy,
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 12,
                              color: AppColors.ink,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.ink,
                            ),
                            recognizer: TapGestureRecognizer()
                              ..onTap = isBusy
                                  ? null
                                  : () => _handleOpenLegalUrl(
                                        AppConfig.privacyPolicyUrl,
                                      ),
                          ),
                          TextSpan(
                            text: AppStrings.welcomeLegalLinksSeparator,
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                          TextSpan(
                            text: AppStrings.termsOfUse,
                            style: AppTextStyles.bodyText.copyWith(
                              fontSize: 12,
                              color: AppColors.ink,
                              fontWeight: FontWeight.w700,
                              decoration: TextDecoration.underline,
                              decorationColor: AppColors.ink,
                            ),
                            recognizer: TapGestureRecognizer()
                              ..onTap = isBusy
                                  ? null
                                  : () => _handleOpenLegalUrl(
                                        AppConfig.termsOfUseUrl,
                                      ),
                          ),
                        ],
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
