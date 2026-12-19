import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ads/ad_providers.dart';
import '../../../core/legal/legal_consent_provider.dart';
import '../../../core/strings/app_strings.dart';
import '../../friends/application/friends_notifier.dart';
import '../../friends/application/room_invites_notifier.dart';
import '../../game/application/match_history_provider.dart';
import '../../game/application/match_providers.dart';
import '../../game/application/objection_provider.dart';
import '../../leaderboard/application/leaderboard_providers.dart';
import '../../match_request/application/match_requests_notifier.dart';
import '../../match_request/application/match_requests_providers.dart';
import '../../match_request/application/presence_controller.dart';
import '../../profile/application/blocked_users_notifier.dart';
import '../../profile/application/profile_notifier.dart';
import '../../profile/data/profile_api_client.dart';
import '../../store/application/store_notifier.dart';
import '../data/auth_repository.dart';
import '../domain/auth_link_result.dart';

class AuthUiState {
  final bool isAuthenticated;
  final bool isGoogleLinked;
  final String? linkedEmail;
  final bool isLoading;
  final String? errorMessage;

  const AuthUiState({
    this.isAuthenticated = false,
    required this.isGoogleLinked,
    this.linkedEmail,
    this.isLoading = false,
    this.errorMessage,
  });

  AuthUiState copyWith({
    bool? isAuthenticated,
    bool? isGoogleLinked,
    String? linkedEmail,
    bool? isLoading,
    String? errorMessage,
  }) {
    return AuthUiState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isGoogleLinked: isGoogleLinked ?? this.isGoogleLinked,
      linkedEmail: linkedEmail ?? this.linkedEmail,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

class AuthNotifier extends Notifier<AuthUiState> {
  StreamSubscription<User?>? _sub;
  bool _isHandlingDeletedElsewhere = false;

  @override
  AuthUiState build() {
    final repo = ref.watch(authRepositoryProvider);
    _sub?.cancel();
    _sub = repo.authStateChanges().listen((_) {
      _refresh();
    });

    ref.onDispose(() {
      _sub?.cancel();
    });

    return AuthUiState(
      isAuthenticated: repo.isAuthenticated,
      isGoogleLinked: repo.isGoogleLinked,
      linkedEmail: repo.linkedEmail,
    );
  }

  void _refresh() {
    final repo = ref.read(authRepositoryProvider);
    state = state.copyWith(
      isAuthenticated: repo.isAuthenticated,
      isGoogleLinked: repo.isGoogleLinked,
      linkedEmail: repo.linkedEmail,
    );
  }

  Future<AuthLinkResult> linkGoogle() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final repo = ref.read(authRepositoryProvider);
    final result = await repo.linkWithGoogle();

    if (result is AuthLinkSuccess) {
      await repo.getIdToken(forceRefresh: true);
      final synced = await ref
          .read(profileProvider.notifier)
          .syncWithServer(force: true);
      if (!synced && kDebugMode) {
        debugPrint('[AuthNotifier] linkGoogle: post-link sync failed');
      }
      _refresh();
      state = state.copyWith(
        isLoading: false,
        isGoogleLinked: true,
        linkedEmail: result.email ?? repo.linkedEmail,
      );
    } else if (result is AuthLinkError) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: result.message,
      );
    } else {
      state = state.copyWith(isLoading: false);
    }

    return result;
  }

  Future<AuthLinkResult> signInWithGoogle() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final repo = ref.read(authRepositoryProvider);
      final result = await repo.signInWithGoogle();

      if (result is AuthLinkSuccess) {
        await repo.getIdToken(forceRefresh: true);
        // Yerel depoları ve önbellekleri sıfırla
        await ref.read(matchHistoryRepositoryProvider).clear();
        ref.invalidate(matchHistoryProvider);
        ref.invalidate(blockedUsersProvider);
        ref.invalidate(leaderboardNotifierProvider);
        ref.invalidate(storeNotifierProvider);
        ref.invalidate(onlineMatchSessionProvider);
        await ref.read(objectionRepositoryProvider).clear();

        // Yeni hesabın profilini sunucudan yükle
        await ref.read(profileProvider.notifier).loadProfileForSwitchedAccount();
        final synced = await ref
            .read(profileProvider.notifier)
            .syncWithServer(force: true);
        if (!synced && kDebugMode) {
          debugPrint('[AuthNotifier] signInWithGoogle: post-sign-in sync failed');
        }

        _refresh();
        state = state.copyWith(
          isLoading: false,
          isGoogleLinked: true,
          linkedEmail: result.email ?? repo.linkedEmail,
        );
      } else if (result is AuthLinkError) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: result.message,
        );
      } else {
        state = state.copyWith(isLoading: false);
      }

      return result;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[AuthNotifier] signInWithGoogle failed: $e\n$st');
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      rethrow;
    }
  }

  Future<void> signInAsGuest() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final repo = ref.read(authRepositoryProvider);
    try {
      await repo.signInAnonymously();
      await repo.getIdToken(forceRefresh: true);
      final synced = await ref
          .read(profileProvider.notifier)
          .syncWithServer(force: true);
      if (!synced || !ref.read(profileProvider).hasNickname) {
        throw const ProfileSyncException();
      }
      _refresh();
      state = state.copyWith(
        isAuthenticated: true,
        isLoading: false,
        isGoogleLinked: false,
        linkedEmail: null,
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[AuthNotifier] signInAsGuest failed: $e\n$st');
      }
      try {
        await repo.signOutAndResetToAnonymous();
      } catch (_) {}
      _refresh();
      state = state.copyWith(
        isAuthenticated: false,
        isLoading: false,
        errorMessage: e.toString(),
      );
      rethrow;
    }
  }

  Future<void> resolveConflict(AuthCredential credential) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final repo = ref.read(authRepositoryProvider);
      await repo.signInWithConflictCredential(credential);
      await repo.getIdToken(forceRefresh: true);

      // Yerel depoları ve önbellekleri sıfırla
      await ref.read(matchHistoryRepositoryProvider).clear();
      ref.invalidate(matchHistoryProvider);
      ref.invalidate(blockedUsersProvider);
      ref.invalidate(leaderboardNotifierProvider);
      ref.invalidate(storeNotifierProvider);
      ref.invalidate(onlineMatchSessionProvider);
      ref.invalidate(presenceControllerProvider);
      ref.invalidate(matchRequestsProvider);
      ref.invalidate(friendsProvider);
      ref.invalidate(roomInvitesProvider);
      ref.invalidate(userInboxClientProvider);
      await ref.read(objectionRepositoryProvider).clear();
      await ref.read(profileProvider.notifier).loadProfileForSwitchedAccount();
      final synced = await ref
          .read(profileProvider.notifier)
          .syncWithServer(force: true);
      if (!synced && kDebugMode) {
        debugPrint('[AuthNotifier] resolveConflict: post-resolve sync failed');
      }

      _refresh();
      state = state.copyWith(isLoading: false);
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[AuthNotifier] resolveConflict failed: $e\n$st');
      }
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      rethrow;
    }
  }

  Future<void> signOut() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final repo = ref.read(authRepositoryProvider);
      await repo.signOutAndResetToAnonymous();

      // Yerel depoları ve önbellekleri sıfırla
      await ref.read(matchHistoryRepositoryProvider).clear();
      ref.invalidate(matchHistoryProvider);
      ref.invalidate(blockedUsersProvider);
      ref.invalidate(leaderboardNotifierProvider);
      ref.invalidate(storeNotifierProvider);
      ref.invalidate(onlineMatchSessionProvider);
      ref.invalidate(presenceControllerProvider);
      ref.invalidate(matchRequestsProvider);
      ref.invalidate(friendsProvider);
      ref.invalidate(roomInvitesProvider);
      ref.invalidate(userInboxClientProvider);
      await ref.read(objectionRepositoryProvider).clear();
      await ref.read(profileProvider.notifier).clearNickname();

      _refresh();
      state = state.copyWith(
        isAuthenticated: false,
        isLoading: false,
        isGoogleLinked: false,
        linkedEmail: null,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
      rethrow;
    }
  }

  /// Kullanıcının hesabını ve tüm verilerini siler.
  /// 1. Google bağlıysa önce Google ile yeniden doğrular (re-auth).
  ///    Kullanıcı re-auth promptunu iptal ederse hiçbir veri silinmeden işlem durdurulur.
  /// 2. Sunucuya DELETE /me isteği atılır. Ağ hatası alınırsa işlem durdurulur.
  /// 3. Firebase kullanıcısı silinir (anonim hesapta requires-recent-login hatası yoksayılır).
  /// 4. Yerel depolar (maç geçmişi, itirazlar, profil) temizlenir.
  /// 5. Google ve Firebase oturumu kapatılır, yeni anonim hesaba geçilir.
  Future<bool> deleteAccount() async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final repo = ref.read(authRepositoryProvider);

    // 1. Google bağlıysa Re-auth yap
    if (repo.isGoogleLinked) {
      final reauthResult = await repo.reauthenticateGoogle();
      if (reauthResult is AuthLinkCanceled) {
        state = state.copyWith(isLoading: false);
        return false;
      }
      if (reauthResult is AuthLinkError) {
        state = state.copyWith(
          isLoading: false,
          errorMessage: reauthResult.message,
        );
        return false;
      }
    }

    // 2. Sunucudaki profil ve liderlik verilerini sil (DELETE /me)
    final apiClient = ref.read(profileApiClientProvider);
    try {
      await apiClient.deleteProfile();
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: AppStrings.deleteAccountNetworkError,
      );
      return false;
    }

    // 3. Firebase kullanıcısını silmeyi dene
    try {
      await repo.deleteFirebaseUser();
    } catch (_) {
      // Hata olsa bile sunucu verisi silindiği için temizlik adımlarına devam et
    }

    // 4. Yerel depoları tamamen temizle
    await ref.read(matchHistoryRepositoryProvider).clear();
    ref.invalidate(matchHistoryProvider);
    ref.invalidate(blockedUsersProvider);
    ref.invalidate(leaderboardNotifierProvider);
    ref.invalidate(storeNotifierProvider);
    ref.invalidate(onlineMatchSessionProvider);
    ref.invalidate(friendsProvider);
    ref.invalidate(roomInvitesProvider);
    await ref.read(objectionRepositoryProvider).clear();
    await ref.read(profileProvider.notifier).clearNickname();
    await ref.read(pendingAdClaimStoreProvider).clear();
    await ref.read(legalConsentProvider.notifier).clear();

    // 5. Oturumları sıfırla
    await repo.completeAccountDeletionAndReset();

    _refresh();
    state = state.copyWith(
      isAuthenticated: false,
      isLoading: false,
      isGoogleLinked: false,
      linkedEmail: null,
    );
    return true;
  }

  /// Sunucudan 410 (account_deleted) veya WebSocket 4001 geldiğinde sessizce çağrılır.
  Future<void> handleAccountDeletedElsewhere() async {
    if (_isHandlingDeletedElsewhere) return;
    _isHandlingDeletedElsewhere = true;

    try {
      final repo = ref.read(authRepositoryProvider);

      // Yerel depoları temizle
      await ref.read(matchHistoryRepositoryProvider).clear();
      ref.invalidate(matchHistoryProvider);
      ref.invalidate(blockedUsersProvider);
      ref.invalidate(leaderboardNotifierProvider);
      ref.invalidate(storeNotifierProvider);
      ref.invalidate(onlineMatchSessionProvider);
      ref.invalidate(presenceControllerProvider);
      ref.invalidate(matchRequestsProvider);
      ref.invalidate(friendsProvider);
      ref.invalidate(roomInvitesProvider);
      ref.invalidate(userInboxClientProvider);
      await ref.read(objectionRepositoryProvider).clear();
      await ref.read(profileProvider.notifier).clearNickname();
      await ref.read(pendingAdClaimStoreProvider).clear();
      await ref.read(legalConsentProvider.notifier).clear();

      // Firebase kullanıcısını silmeyi dene, oturumu kapat, yeni anonim hesap aç
      await repo.completeAccountDeletionAndReset();

      _refresh();
    } finally {
      _isHandlingDeletedElsewhere = false;
    }
  }
}

final authNotifierProvider =
    NotifierProvider<AuthNotifier, AuthUiState>(() {
  return AuthNotifier();
});

final accountDeletedHandlerProvider = Provider<void Function()>((ref) {
  return () {
    ref.read(authNotifierProvider.notifier).handleAccountDeletedElsewhere();
  };
});
