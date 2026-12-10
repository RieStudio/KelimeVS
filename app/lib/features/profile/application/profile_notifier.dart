import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ads/ad_rewards_state.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/utils/avatar_ids.dart';
import '../../auth/application/auth_notifier.dart';
import '../../auth/data/auth_repository.dart';
import '../../online/data/auth_token_provider.dart';
import '../data/profile_api_client.dart';
import '../data/profile_repository.dart';
import '../domain/economy_config.dart';
import '../domain/energy_state.dart';

class ProfileState {
  final String? nickname;
  final int coins;
  final bool isLoaded;
  final bool isSyncing;
  final String? syncError;
  final String equippedFrame;
  final String avatarId;
  final String? photoUrl;
  final bool useGooglePhoto;
  final bool photoBlocked;
  final bool photoNoticeSeen;
  final bool hasGooglePhoto;
  final EnergyState? energy;
  final int? serverNowMs;
  final UserStats stats;
  final FrameMigrationInfo? pendingMigrationNotice;
  final bool isGuest;
  final bool allowMatchRequests;
  final List<UserAchievement> achievements;
  final int currentStreak;
  final int maxStreak;
  final AdRewardsInfo adRewards;
  final EconomyConfig economyConfig;
  final DailyCalendarInfo? dailyCalendar;

  const ProfileState({
    this.nickname,
    this.coins = 100,
    this.isLoaded = false,
    this.isSyncing = false,
    this.syncError,
    this.equippedFrame = 'classic',
    this.avatarId = AvatarIds.defaultId,
    this.photoUrl,
    this.useGooglePhoto = true,
    this.photoBlocked = false,
    this.photoNoticeSeen = false,
    this.hasGooglePhoto = false,
    this.energy,
    this.serverNowMs,
    this.stats = const UserStats(),
    this.pendingMigrationNotice,
    this.isGuest = false,
    this.allowMatchRequests = true,
    this.achievements = const [],
    this.currentStreak = 0,
    this.maxStreak = 0,
    this.adRewards = const AdRewardsInfo.disabled(),
    this.economyConfig = const EconomyConfig.fallback(),
    this.dailyCalendar,
  });

  bool get hasNickname => nickname != null && nickname!.trim().isNotEmpty;
  bool get isGooglePhotoActive =>
      !isGuest &&
      hasGooglePhoto &&
      useGooglePhoto &&
      !photoBlocked &&
      photoUrl != null;

  ProfileState copyWith({
    String? nickname,
    bool clearNickname = false,
    int? coins,
    bool? isLoaded,
    bool? isSyncing,
    String? syncError,
    String? equippedFrame,
    String? avatarId,
    String? photoUrl,
    bool clearPhotoUrl = false,
    bool? useGooglePhoto,
    bool? photoBlocked,
    bool? photoNoticeSeen,
    bool? hasGooglePhoto,
    bool clearSyncError = false,
    EnergyState? energy,
    int? serverNowMs,
    UserStats? stats,
    FrameMigrationInfo? pendingMigrationNotice,
    bool clearMigrationNotice = false,
    bool? isGuest,
    bool? allowMatchRequests,
    List<UserAchievement>? achievements,
    int? currentStreak,
    int? maxStreak,
    AdRewardsInfo? adRewards,
    EconomyConfig? economyConfig,
    DailyCalendarInfo? dailyCalendar,
    bool clearDailyCalendar = false,
  }) {
    return ProfileState(
      nickname: clearNickname ? null : (nickname ?? this.nickname),
      coins: coins ?? this.coins,
      isLoaded: isLoaded ?? this.isLoaded,
      isSyncing: isSyncing ?? this.isSyncing,
      syncError: clearSyncError ? null : (syncError ?? this.syncError),
      equippedFrame: equippedFrame ?? this.equippedFrame,
      avatarId: avatarId ?? this.avatarId,
      photoUrl: clearPhotoUrl ? null : (photoUrl ?? this.photoUrl),
      useGooglePhoto: useGooglePhoto ?? this.useGooglePhoto,
      photoBlocked: photoBlocked ?? this.photoBlocked,
      photoNoticeSeen: photoNoticeSeen ?? this.photoNoticeSeen,
      hasGooglePhoto: hasGooglePhoto ?? this.hasGooglePhoto,
      energy: energy ?? this.energy,
      serverNowMs: serverNowMs ?? this.serverNowMs,
      stats: stats ?? this.stats,
      pendingMigrationNotice: clearMigrationNotice
          ? null
          : (pendingMigrationNotice ?? this.pendingMigrationNotice),
      isGuest: isGuest ?? this.isGuest,
      allowMatchRequests: allowMatchRequests ?? this.allowMatchRequests,
      achievements: achievements ?? this.achievements,
      currentStreak: currentStreak ?? this.currentStreak,
      maxStreak: maxStreak ?? this.maxStreak,
      adRewards: adRewards ?? this.adRewards,
      economyConfig: economyConfig ?? this.economyConfig,
      dailyCalendar: clearDailyCalendar
          ? null
          : (dailyCalendar ?? this.dailyCalendar),
    );
  }
}

final economyConfigProvider = Provider<EconomyConfig>((ref) {
  return ref.watch(profileProvider.select((s) => s.economyConfig));
});

@immutable
class PendingVisualRewardState {
  final int coins;
  final int energy;
  final int? coinBaseline;
  final int? energyBaseline;
  final int coinPulseSeq;
  final int energyPulseSeq;

  const PendingVisualRewardState({
    this.coins = 0,
    this.energy = 0,
    this.coinBaseline,
    this.energyBaseline,
    this.coinPulseSeq = 0,
    this.energyPulseSeq = 0,
  });

  bool get hasPending => coins > 0 || energy > 0;

  /// Göstergeye yazılacak jeton değeri:
  /// bekleyen fark yokken gerçek değer, varken `max(gerçek - bekleyen, taban)`.
  int displayedCoins(int actualCoins) {
    if (coins <= 0) return actualCoins;
    final subtracted = math.max(0, actualCoins - coins);
    if (coinBaseline == null) return subtracted;
    return math.max(subtracted, coinBaseline!);
  }

  /// Göstergeye yazılacak enerji değeri:
  /// bekleyen fark yokken gerçek değer, varken `max(gerçek - bekleyen, taban)`.
  int displayedEnergy(int actualEnergy) {
    if (energy <= 0) return actualEnergy;
    final subtracted = math.max(0, actualEnergy - energy);
    if (energyBaseline == null) return subtracted;
    return math.max(subtracted, energyBaseline!);
  }

  PendingVisualRewardState copyWith({
    int? coins,
    int? energy,
    int? coinBaseline,
    bool clearCoinBaseline = false,
    int? energyBaseline,
    bool clearEnergyBaseline = false,
    int? coinPulseSeq,
    int? energyPulseSeq,
  }) {
    return PendingVisualRewardState(
      coins: coins ?? this.coins,
      energy: energy ?? this.energy,
      coinBaseline:
          clearCoinBaseline ? null : (coinBaseline ?? this.coinBaseline),
      energyBaseline:
          clearEnergyBaseline ? null : (energyBaseline ?? this.energyBaseline),
      coinPulseSeq: coinPulseSeq ?? this.coinPulseSeq,
      energyPulseSeq: energyPulseSeq ?? this.energyPulseSeq,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PendingVisualRewardState &&
          runtimeType == other.runtimeType &&
          coins == other.coins &&
          energy == other.energy &&
          coinBaseline == other.coinBaseline &&
          energyBaseline == other.energyBaseline &&
          coinPulseSeq == other.coinPulseSeq &&
          energyPulseSeq == other.energyPulseSeq;

  @override
  int get hashCode => Object.hash(
        coins,
        energy,
        coinBaseline,
        energyBaseline,
        coinPulseSeq,
        energyPulseSeq,
      );
}

class PendingVisualRewardNotifier extends Notifier<PendingVisualRewardState> {
  @override
  PendingVisualRewardState build() => const PendingVisualRewardState();

  /// Ödül uçuş animasyonu bitene kadar üst bar göstergelerinden düşülecek
  /// görsel farkı tutar (gerçek bakiye/enerji state'i etkilenmez).
  ///
  /// [coinBaseline] / [energyBaseline], ilgili para birimi için bekleyen fark
  /// ilk kez eklendiğinde (`state.coins == 0` / `state.energy == 0`) ekranda
  /// görünen taban değer olarak saklanır; eşzamanlı sonraki `hold` çağrıları
  /// mevcut tabanı değiştirmez.
  void hold({
    required int coins,
    required int energy,
    int? coinBaseline,
    int? energyBaseline,
  }) {
    if (!ref.mounted) return;
    final safeCoins = coins > 0 ? coins : 0;
    final safeEnergy = energy > 0 ? energy : 0;
    if (safeCoins == 0 && safeEnergy == 0) return;

    final int? nextCoinBaseline = (safeCoins > 0 && state.coins == 0)
        ? (coinBaseline != null ? math.max(0, coinBaseline) : null)
        : state.coinBaseline;
    final int? nextEnergyBaseline = (safeEnergy > 0 && state.energy == 0)
        ? (energyBaseline != null ? math.max(0, energyBaseline) : null)
        : state.energyBaseline;

    state = state.copyWith(
      coins: state.coins + safeCoins,
      energy: state.energy + safeEnergy,
      coinBaseline: nextCoinBaseline,
      clearCoinBaseline: nextCoinBaseline == null,
      energyBaseline: nextEnergyBaseline,
      clearEnergyBaseline: nextEnergyBaseline == null,
    );
  }

  /// Hedefe ulaşan jeton parçası kadar bekleyen farkı düşer ve nabız tetikler.
  void stepCoins(int amount) {
    if (!ref.mounted) return;
    final nextCoins = (state.coins - amount).clamp(0, state.coins);
    state = state.copyWith(
      coins: nextCoins,
      clearCoinBaseline: nextCoins == 0,
      coinPulseSeq: state.coinPulseSeq + 1,
    );
  }

  /// Hedefe ulaşan enerji kadar bekleyen farkı düşer ve nabız tetikler.
  void stepEnergy(int amount) {
    if (!ref.mounted) return;
    final nextEnergy = (state.energy - amount).clamp(0, state.energy);
    state = state.copyWith(
      energy: nextEnergy,
      clearEnergyBaseline: nextEnergy == 0,
      energyPulseSeq: state.energyPulseSeq + 1,
    );
  }

  /// Tek bir uçuşun teslim edilmeyen kendi payını nabız tetiklemeden serbest
  /// bırakır (eşzamanlı diğer uçuşların bekleyen farkına dokunmaz).
  void release({int coins = 0, int energy = 0}) {
    if (!ref.mounted || !state.hasPending) return;
    final safeCoins = coins > 0 ? coins : 0;
    final safeEnergy = energy > 0 ? energy : 0;
    if (safeCoins == 0 && safeEnergy == 0) return;
    final nextCoins = (state.coins - safeCoins).clamp(0, state.coins);
    final nextEnergy = (state.energy - safeEnergy).clamp(0, state.energy);
    if (nextCoins == state.coins && nextEnergy == state.energy) return;
    state = state.copyWith(
      coins: nextCoins,
      energy: nextEnergy,
      clearCoinBaseline: nextCoins == 0,
      clearEnergyBaseline: nextEnergy == 0,
    );
  }

  /// Güvenlik temizliği: uygulama arka plana gittiğinde tüm bekleyen farkı sıfırlar.
  void clearAll() {
    if (!ref.mounted ||
        (!state.hasPending &&
            state.coinBaseline == null &&
            state.energyBaseline == null)) {
      return;
    }
    state = state.copyWith(
      coins: 0,
      energy: 0,
      clearCoinBaseline: true,
      clearEnergyBaseline: true,
    );
  }
}

final pendingVisualRewardProvider =
    NotifierProvider<PendingVisualRewardNotifier, PendingVisualRewardState>(
  PendingVisualRewardNotifier.new,
);

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return const LocalProfileRepository();
});

final authTokenProviderForProfile = Provider<AuthTokenProvider>((ref) {
  return const FirebaseAuthTokenProvider();
});

final profileApiClientProvider = Provider<ProfileApiClient>((ref) {
  final authProvider = ref.watch(authTokenProviderForProfile);
  final onDeleted = ref.watch(accountDeletedHandlerProvider);
  return HttpProfileApiClient(
    authTokenProvider: authProvider,
    onAccountDeleted: onDeleted,
  );
});

class ProfileNotifier extends Notifier<ProfileState> {
  bool _isSyncing = false;
  Completer<void>? _currentSyncCompleter;

  bool _lastConfirmedAllowMatchRequests = true;
  bool? _pendingAllowMatchRequests;
  bool _isUpdatingAllowMatchRequests = false;
  Completer<bool>? _settingsCompleter;
  int _avatarRequestSeq = 0;
  Future<void>? _avatarInFlight;
  String? _avatarRollbackId;
  bool? _avatarRollbackUseGooglePhoto;
  String? _avatarRollbackPhotoUrl;

  int _photoSettingRequestSeq = 0;
  Future<void>? _photoSettingInFlight;
  bool? _photoSettingRollbackUseGooglePhoto;
  String? _photoSettingRollbackPhotoUrl;

  @visibleForTesting
  void simulateSyncStateForTesting({
    required bool isSyncing,
    Completer<void>? completer,
  }) {
    _isSyncing = isSyncing;
    _currentSyncCompleter = completer;
  }

  /// Devam eden bir senkronizasyon varsa bitmesini bekler.
  /// Döngü KULLANMAZ; mevcut completer'ı yerel değişkene alıp tek sefer bekler.
  /// Completer null ise veya zaten tamamlanmışsa uygulamayı dondurmadan hemen devam eder.
  Future<void> _awaitCurrentSync() async {
    final completer = _currentSyncCompleter;
    if (completer != null && !completer.isCompleted) {
      try {
        await completer.future;
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[ProfileNotifier] _awaitCurrentSync error: $e');
        }
      }
    }
  }

  @override
  ProfileState build() {
    final authRepo = ref.watch(authRepositoryProvider);
    if (!authRepo.isAuthenticated) {
      return const ProfileState(isLoaded: false);
    }
    _loadProfile();
    return const ProfileState(isLoaded: false);
  }

  Future<void> _loadProfile() async {
    final repo = ref.read(profileRepositoryProvider);
    final nick = await repo.getNickname();
    final coins = await repo.getCoins(defaultCoins: 100);
    final frame = await repo.getEquippedFrame(defaultFrame: 'classic');
    final avatarId = await repo.getAvatarId(defaultAvatarId: AvatarIds.defaultId);
    final stats = await repo.getStats();
    final cachedEconomy = await repo.getEconomyConfig();

    if (!ref.mounted) return;
    state = state.copyWith(
      nickname: state.nickname ?? nick,
      coins: state.coins == 100 ? coins : state.coins,
      equippedFrame: frame,
      avatarId: avatarId,
      stats: stats,
      economyConfig: cachedEconomy ?? state.economyConfig,
      isLoaded: true,
    );

    // Arka planda sunucu senkronizasyonu başlat
    unawaited(syncWithServer());
  }

  /// Sunucuyla profili ve takma adı senkronlar.
  /// [force] true ise devam eden bir senkronizasyon varsa bitmesini bekler,
  /// ardından güncel oturum bilgileriyle yeni bir senkronizasyon çalıştırır.
  /// Başarıyla takma ad güncellenmiş/mevcutsa true, aksi halde false döner.
  Future<bool> syncWithServer({bool force = false}) async {
    final authRepo = ref.read(authRepositoryProvider);
    if (!authRepo.isAuthenticated) {
      return state.hasNickname;
    }

    if (_isSyncing) {
      await _awaitCurrentSync();
      if (!force) {
        return state.hasNickname;
      }
    }

    _isSyncing = true;
    final completer = Completer<void>();
    _currentSyncCompleter = completer;
    if (ref.mounted) {
      state = state.copyWith(isSyncing: true);
    }

    try {
      final repo = ref.read(profileRepositoryProvider);
      final apiClient = ref.read(profileApiClientProvider);

      final remote = await apiClient.getProfile().timeout(
            const Duration(seconds: 10),
            onTimeout: () => null,
          );
      if (!ref.mounted) return false;
      if (remote != null) {
        // 1. Jeton bakiyesini, enerjiyi ve istatistikleri senkronla
        await repo.setCoins(remote.coins);
        await repo.setEquippedFrame(remote.equippedFrame);
        await repo.setAvatarId(remote.avatarId);
        await repo.setStats(remote.uid, remote.stats);
        if (remote.economy != null) {
          await repo.setEconomyConfig(remote.economy!);
        }
        if (!ref.mounted) return false;
        final isTogglingSettings =
            _isUpdatingAllowMatchRequests || _pendingAllowMatchRequests != null;
        state = state.copyWith(
          coins: remote.coins,
          equippedFrame: remote.equippedFrame,
          avatarId: AvatarIds.normalize(remote.avatarId),
          photoUrl: remote.photoUrl,
          clearPhotoUrl: remote.photoUrl == null,
          useGooglePhoto: remote.useGooglePhoto,
          photoBlocked: remote.photoBlocked,
          photoNoticeSeen: remote.photoNoticeSeen,
          hasGooglePhoto: remote.hasGooglePhoto,
          energy: remote.energy,
          serverNowMs: remote.serverNowMs,
          stats: remote.stats,
          isGuest: remote.isGuest,
          allowMatchRequests: isTogglingSettings
              ? state.allowMatchRequests
              : remote.allowMatchRequests,
          achievements: remote.achievements,
          currentStreak: remote.currentStreak,
          maxStreak: remote.maxStreak,
          adRewards: remote.adRewards,
          economyConfig: remote.economy ?? state.economyConfig,
          dailyCalendar: remote.dailyCalendar,
          clearDailyCalendar: remote.dailyCalendar == null,
          clearSyncError: true,
          pendingMigrationNotice: remote.frameMigration,
          isLoaded: true,
        );
        if (!isTogglingSettings) {
          _lastConfirmedAllowMatchRequests = remote.allowMatchRequests;
        }

        // 2. Takma ad senkronizasyonu (Kural 2)
        final localNick = state.nickname ?? await repo.getNickname();
        if (!ref.mounted) return false;
        if (remote.nickname != null && remote.nickname!.trim().isNotEmpty) {
          // Bulutta ad varsa bulut esas alınır, yerel güncellenir
          final cloudNick = remote.nickname!.trim();
          await repo.setNickname(cloudNick);
          await repo.setNicknameSyncPending(false);
          if (ref.mounted) {
            state = state.copyWith(nickname: cloudNick, clearSyncError: true);
          }
        } else if (localNick != null && localNick.trim().isNotEmpty) {
          // Bulutta ad yok ama yerelde geçerli takma ad varsa (Mevcut yerel takma ad göçü)
          final uploadRes = await apiClient.updateNickname(localNick.trim());
          if (!ref.mounted) return false;
          if (uploadRes is ProfileUpdateSuccess) {
            await repo.setNickname(uploadRes.nickname);
            await repo.setNicknameSyncPending(false);
            if (ref.mounted) {
              state = state.copyWith(
                nickname: uploadRes.nickname,
                clearSyncError: true,
              );
            }
          } else if (uploadRes is ProfileUpdateNetworkError) {
            await repo.setNicknameSyncPending(true);
          } else if (uploadRes is ProfileUpdateInvalidNickname) {
            await repo.setNicknameSyncPending(false);
            if (ref.mounted) {
              state = state.copyWith(syncError: uploadRes.message);
            }
          } else if (uploadRes is ProfileUpdateBlockedNickname) {
            await repo.setNicknameSyncPending(false);
            if (ref.mounted) {
              state = state.copyWith(syncError: uploadRes.message);
            }
          } else if (uploadRes is ProfileUpdateCooldown) {
            await repo.setNicknameSyncPending(false);
            if (ref.mounted) {
              state = state.copyWith(syncError: uploadRes.message);
            }
          }
        } else {
          if (kDebugMode) {
            debugPrint(
              '[ProfileNotifier] syncWithServer: remote.nickname is null or empty, and local nickname is empty (uid: ${remote.uid}, isGuest: ${remote.isGuest})',
            );
          }
        }
      } else {
        if (kDebugMode) {
          debugPrint(
            '[ProfileNotifier] syncWithServer: remote profile is null (fetch/parse failed or timed out). hasNickname=${state.hasNickname}',
          );
        }
        // Çevrimdışı veya sunucuya ulaşılamadı; bekleyen ad varsa işaretli kalsın
        final pending = await repo.isNicknameSyncPending();
        if (!ref.mounted) return false;
        if (pending && state.hasNickname) {
          // Gelecek bağlantıda tekrar denenecek
        }
        if (!state.hasNickname) {
          state = state.copyWith(
            syncError: AppStrings.profileLoadErrorTitle,
            isLoaded: true,
          );
        }
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[ProfileNotifier] syncWithServer error: $e\n$st');
      }
      if (!ref.mounted) return false;
      if (!state.hasNickname) {
        state = state.copyWith(
          syncError: AppStrings.profileLoadErrorTitle,
          isLoaded: true,
        );
      }
    } finally {
      _isSyncing = false;
      if (!completer.isCompleted) {
        completer.complete();
      }
      if (_currentSyncCompleter == completer) {
        _currentSyncCompleter = null;
      }
      if (ref.mounted) {
        state = state.copyWith(isSyncing: false);
      }
    }
    if (!ref.mounted) return false;
    if (kDebugMode && !state.hasNickname) {
      debugPrint(
        '[ProfileNotifier] syncWithServer returning false because state.hasNickname is false',
      );
    }
    return state.hasNickname;
  }

  /// Bir Google hesabı çakışması çözüldüğünde (mevcut bir hesaba geçildiğinde) çağrılır.
  /// 1. Durumu geçici olarak isLoaded: false yapar (ara durumda onboarding ekranı çizilmesini engeller).
  /// 2. Eski anonim kullanıcının yerel profilini ve istatistiklerini SharedPreferences'tan temizler.
  /// 3. Sunucudan yeni kullanıcının profilini (zaman aşımlı) çeker:
  ///    - Profil ve takma ad varsa: takma adı, jetonu, çerçeveyi ve istatistikleri hem depoya hem state'e yazar, isLoaded: true yapar.
  ///    - Profil var ama takma adı gerçekten boşsa: isLoaded: true, nickname: null yapar (meşru onboarding).
  ///    - Sunucuya ulaşılamazsa (ağ hatası, zaman aşımı, 5xx): isLoaded: true, syncError ayarlar, nickname null kalır
  ///      (MainShell OnboardingNicknameScreen YERİNE "Profil yüklenemedi, Tekrar Dene" durumunu gösterir;
  ///       böylece mevcut hesabın takma adının üzerine yazılamaz).
  Future<void> loadProfileForSwitchedAccount() async {
    await _awaitCurrentSync();

    _lastConfirmedAllowMatchRequests = true;
    _pendingAllowMatchRequests = null;
    _isUpdatingAllowMatchRequests = false;

    state = state.copyWith(
      isLoaded: false,
      isSyncing: true,
      clearNickname: true,
      clearSyncError: true,
      achievements: const [],
      currentStreak: 0,
      maxStreak: 0,
    );

    final repo = ref.read(profileRepositoryProvider);
    // Eski anonim kullanıcının yerel verisini (takma ad, jeton, çerçeve, istatistikler) sil
    await repo.clear();

    try {
      final apiClient = ref.read(profileApiClientProvider);
      final remote = await apiClient.getProfile().timeout(
            const Duration(seconds: 10),
            onTimeout: () => null,
          );

      if (!ref.mounted) return;

      if (remote != null) {
        await repo.setCoins(remote.coins);
        await repo.setEquippedFrame(remote.equippedFrame);
        await repo.setStats(remote.uid, remote.stats);

        final cloudNick = remote.nickname?.trim();
        if (cloudNick != null && cloudNick.isNotEmpty) {
          await repo.setNickname(cloudNick);
          await repo.setNicknameSyncPending(false);
          state = ProfileState(
            nickname: cloudNick,
            coins: remote.coins,
            equippedFrame: remote.equippedFrame,
            energy: remote.energy,
            serverNowMs: remote.serverNowMs,
            stats: remote.stats,
            isLoaded: true,
            isSyncing: false,
            isGuest: remote.isGuest,
            achievements: remote.achievements,
            currentStreak: remote.currentStreak,
            maxStreak: remote.maxStreak,
          );
        } else {
          // Sunucuda profil var ama takma ad meşru olarak boş
          state = ProfileState(
            nickname: null,
            coins: remote.coins,
            equippedFrame: remote.equippedFrame,
            energy: remote.energy,
            serverNowMs: remote.serverNowMs,
            stats: remote.stats,
            isLoaded: true,
            isSyncing: false,
            isGuest: remote.isGuest,
            achievements: remote.achievements,
            currentStreak: remote.currentStreak,
            maxStreak: remote.maxStreak,
          );
        }
      } else {
        // Sunucudan profil alınamadı (ağ hatası, zaman aşımı veya 5xx)
        state = state.copyWith(
          isLoaded: true,
          isSyncing: false,
          syncError: AppStrings.profileLoadErrorTitle,
        );
      }
    } catch (_) {
      if (!ref.mounted) return;
      state = state.copyWith(
        isLoaded: true,
        isSyncing: false,
        syncError: AppStrings.profileLoadErrorTitle,
      );
    }
  }

  /// Kural 3: Çevrimdışı dayanıklılık.
  /// Ağ hatasında yerel adı kaydeder, 'buluta gönderilmedi' işareti tutar.
  /// 400 geçersiz ad dönerse hata fırlatır ve işareti temizler.
  Future<void> setNickname(String newNickname) async {
    final previousNickname = state.nickname;
    final trimmed = newNickname.trim();
    final repo = ref.read(profileRepositoryProvider);
    final apiClient = ref.read(profileApiClientProvider);

    // Yerelde hemen kaydet (oyun engellenmesin)
    await repo.setNickname(trimmed);
    state = state.copyWith(nickname: trimmed, clearSyncError: true);

    final res = await apiClient.updateNickname(trimmed);
    if (res is ProfileUpdateSuccess) {
      await repo.setNickname(res.nickname);
      await repo.setNicknameSyncPending(false);
      state = state.copyWith(nickname: res.nickname);
    } else if (res is ProfileUpdateNetworkError) {
      // Ağ hatası: yerelde geçerli kaldı, bekleyen işareti koy
      await repo.setNicknameSyncPending(true);
    } else if (res is ProfileUpdateCooldown) {
      // 24 saatlik bekleme süresi: yerel adı eski haline döndür
      if (previousNickname != null) {
        await repo.setNickname(previousNickname);
        state = state.copyWith(nickname: previousNickname, syncError: res.message);
      } else {
        state = state.copyWith(syncError: res.message);
      }
      await repo.setNicknameSyncPending(false);
      throw Exception(res.message);
    } else if (res is ProfileUpdateInvalidNickname) {
      // Sunucu "geçersiz ad" (400) derse işareti temizle ve kullanıcıya bildir
      if (previousNickname != null) {
        await repo.setNickname(previousNickname);
        state = state.copyWith(nickname: previousNickname, syncError: res.message);
      } else {
        state = state.copyWith(syncError: res.message);
      }
      await repo.setNicknameSyncPending(false);
      throw Exception(res.message);
    } else if (res is ProfileUpdateBlockedNickname) {
      // Sunucu "bu ad kullanılamaz" (422) derse işareti temizle ve kullanıcıya bildir
      if (previousNickname != null) {
        await repo.setNickname(previousNickname);
        state = state.copyWith(nickname: previousNickname, syncError: res.message);
      } else {
        state = state.copyWith(syncError: res.message);
      }
      await repo.setNicknameSyncPending(false);
      throw Exception(res.message);
    }
  }

  /// Uygulama açılışında veya resume durumunda bekleyen ad yüklemesini dener.
  Future<void> retryPendingNicknameSync() async {
    final repo = ref.read(profileRepositoryProvider);
    final isPending = await repo.isNicknameSyncPending();
    if (!isPending || !state.hasNickname) return;

    final apiClient = ref.read(profileApiClientProvider);
    final res = await apiClient.updateNickname(state.nickname!);

    if (res is ProfileUpdateSuccess) {
      await repo.setNickname(res.nickname);
      await repo.setNicknameSyncPending(false);
      state = state.copyWith(nickname: res.nickname);
    } else if (res is ProfileUpdateInvalidNickname) {
      await repo.setNicknameSyncPending(false);
      state = state.copyWith(syncError: res.message);
    } else if (res is ProfileUpdateBlockedNickname) {
      await repo.setNicknameSyncPending(false);
      state = state.copyWith(syncError: res.message);
    } else if (res is ProfileUpdateCooldown) {
      await repo.setNicknameSyncPending(false);
      state = state.copyWith(syncError: res.message);
    }
  }

  /// Kural 5: Mutlak bakiye ile üzerine yazma (toplamayıp mutlak değeri atar).
  Future<void> updateCoins(int newTotal) async {
    if (!ref.mounted) return;
    state = state.copyWith(coins: newTotal);
    final repo = ref.read(profileRepositoryProvider);
    await repo.setCoins(newTotal);
  }

  /// Enerji durumunu günceller.
  void updateEnergy(EnergyState energy, [int? serverNowMs]) {
    state = state.copyWith(
      energy: energy,
      serverNowMs: serverNowMs ?? state.serverNowMs,
    );
  }

  /// Ödüllü reklam kotasını günceller.
  void updateAdRewards(AdRewardsInfo adRewards) {
    state = state.copyWith(adRewards: adRewards);
  }

  /// Günlük giriş takvimi ödülünü sunucudan talep eder ve profili günceller.
  Future<DailyCalendarClaimResult> claimDailyCalendar({
    bool deferVisualReward = false,
  }) async {
    final apiClient = ref.read(profileApiClientProvider);
    final res = await apiClient.claimDailyCalendar();
    if (!ref.mounted) return res;

    if (res is DailyCalendarClaimSuccess) {
      final repo = ref.read(profileRepositoryProvider);
      await repo.setCoins(res.balance);
      if (!ref.mounted) return res;
      if (deferVisualReward) {
        final rawCoinDelta = res.balance - state.coins;
        final coinDelta = rawCoinDelta > 0 ? rawCoinDelta : res.coins;
        final rawEnergyDelta =
            (res.energyState != null && state.energy != null)
                ? res.energyState!.current - state.energy!.current
                : res.energy;
        final energyDelta = rawEnergyDelta > 0 ? rawEnergyDelta : 0;
        final currentPending = ref.read(pendingVisualRewardProvider);
        ref.read(pendingVisualRewardProvider.notifier).hold(
              coins: coinDelta,
              energy: energyDelta,
              coinBaseline: currentPending.displayedCoins(state.coins),
              energyBaseline: state.energy != null
                  ? currentPending.displayedEnergy(state.energy!.current)
                  : null,
            );
      }
      state = state.copyWith(
        coins: res.balance,
        energy: res.energyState ?? state.energy,
        dailyCalendar: res.dailyCalendar,
      );
    } else if (res is DailyCalendarAlreadyClaimed) {
      if (res.dailyCalendar != null) {
        state = state.copyWith(dailyCalendar: res.dailyCalendar);
      }
    } else if (res is DailyCalendarDisabled) {
      if (res.dailyCalendar != null) {
        state = state.copyWith(dailyCalendar: res.dailyCalendar);
      } else if (state.dailyCalendar != null) {
        state = state.copyWith(
          dailyCalendar: state.dailyCalendar!.copyWith(
            enabled: false,
            canClaimToday: false,
          ),
        );
      }
    }
    return res;
  }

  /// Kuşanılan avatar çerçevesini yerelde ve durumda günceller.
  Future<void> setEquippedFrame(String frame) async {
    final repo = ref.read(profileRepositoryProvider);
    await repo.setEquippedFrame(frame);
    state = state.copyWith(equippedFrame: frame);
  }

  /// Oyuncu avatarını iyimser olarak günceller; hızlı ardışık dokunmalarda son seçim
  /// kazanır, eş zamanlı istek çakışmaz ve sunucu hata verirse ilk başlangıç değerine geri döner.
  Future<AvatarUpdateResult> setAvatar(String avatarId) async {
    if (!AvatarIds.isValid(avatarId)) {
      return const AvatarUpdateInvalid();
    }

    if (_avatarInFlight == null) {
      _avatarRollbackId = state.avatarId;
      _avatarRollbackUseGooglePhoto = state.useGooglePhoto;
      _avatarRollbackPhotoUrl = state.photoUrl;
    }
    final int reqSeq = ++_avatarRequestSeq;
    final repo = ref.read(profileRepositoryProvider);
    final apiClient = ref.read(profileApiClientProvider);

    state = state.copyWith(
      avatarId: avatarId,
      useGooglePhoto: false,
      clearPhotoUrl: true,
      clearSyncError: true,
    );

    while (_avatarInFlight != null) {
      await _avatarInFlight;
      if (!ref.mounted) return const AvatarUpdateNetworkError();
    }

    if (reqSeq != _avatarRequestSeq) {
      return AvatarUpdateSuccess(
        state.avatarId,
        useGooglePhoto: state.useGooglePhoto,
        photoUrl: state.photoUrl,
      );
    }

    final completer = Completer<void>();
    _avatarInFlight = completer.future;
    try {
      final res = await apiClient.setAvatar(avatarId);
      if (!ref.mounted) return res;

      if (reqSeq != _avatarRequestSeq) {
        return AvatarUpdateSuccess(
          state.avatarId,
          useGooglePhoto: state.useGooglePhoto,
          photoUrl: state.photoUrl,
        );
      }

      if (res is AvatarUpdateSuccess) {
        final confirmedId = AvatarIds.normalize(res.avatarId);
        await repo.setAvatarId(confirmedId);
        if (ref.mounted && reqSeq == _avatarRequestSeq) {
          state = state.copyWith(
            avatarId: confirmedId,
            useGooglePhoto: res.useGooglePhoto,
            photoUrl: res.photoUrl,
            clearPhotoUrl: res.photoUrl == null,
            clearSyncError: true,
          );
        }
      } else if (res is AvatarUpdateInvalid) {
        final rollback = _avatarRollbackId ?? AvatarIds.defaultId;
        final rollbackPhoto = _avatarRollbackPhotoUrl;
        state = state.copyWith(
          avatarId: rollback,
          useGooglePhoto: _avatarRollbackUseGooglePhoto ?? state.useGooglePhoto,
          photoUrl: rollbackPhoto,
          clearPhotoUrl: rollbackPhoto == null,
          syncError: res.message,
        );
      } else if (res is AvatarUpdateNetworkError) {
        final rollback = _avatarRollbackId ?? AvatarIds.defaultId;
        final rollbackPhoto = _avatarRollbackPhotoUrl;
        state = state.copyWith(
          avatarId: rollback,
          useGooglePhoto: _avatarRollbackUseGooglePhoto ?? state.useGooglePhoto,
          photoUrl: rollbackPhoto,
          clearPhotoUrl: rollbackPhoto == null,
          syncError: res.message,
        );
      }
      return res;
    } finally {
      if (identical(_avatarInFlight, completer.future)) {
        _avatarInFlight = null;
      }
      completer.complete();
    }
  }

  /// "Google fotoğrafımı kullan" ayarını iyimser günceller; hızlı ardışık
  /// dokunmalarda son seçim kazanır, hata olursa ilk değere geri döner.
  Future<PhotoSettingResult> setUseGooglePhoto(bool enabled) async {
    if (state.isGuest) {
      return const PhotoSettingGuestUnavailable();
    }
    if (state.photoBlocked) {
      return const PhotoSettingError();
    }

    if (_photoSettingInFlight == null) {
      _photoSettingRollbackUseGooglePhoto = state.useGooglePhoto;
      _photoSettingRollbackPhotoUrl = state.photoUrl;
    }
    final int reqSeq = ++_photoSettingRequestSeq;
    final apiClient = ref.read(profileApiClientProvider);

    state = state.copyWith(
      useGooglePhoto: enabled,
      clearPhotoUrl: !enabled,
      clearSyncError: true,
    );

    while (_photoSettingInFlight != null) {
      await _photoSettingInFlight;
      if (!ref.mounted) return const PhotoSettingError();
    }

    if (reqSeq != _photoSettingRequestSeq) {
      return PhotoSettingSuccess(
        useGooglePhoto: state.useGooglePhoto,
        photoNoticeSeen: state.photoNoticeSeen,
        photoUrl: state.photoUrl,
      );
    }

    final completer = Completer<void>();
    _photoSettingInFlight = completer.future;
    try {
      final res = await apiClient.setPhotoSetting(enabled: enabled);
      if (!ref.mounted) return res;

      if (reqSeq != _photoSettingRequestSeq) {
        return PhotoSettingSuccess(
          useGooglePhoto: state.useGooglePhoto,
          photoNoticeSeen: state.photoNoticeSeen,
          photoUrl: state.photoUrl,
        );
      }

      if (res is PhotoSettingSuccess) {
        state = state.copyWith(
          useGooglePhoto: res.useGooglePhoto,
          photoNoticeSeen: res.photoNoticeSeen,
          photoUrl: res.photoUrl,
          clearPhotoUrl: res.photoUrl == null,
          clearSyncError: true,
        );
      } else {
        final rollbackPhoto = _photoSettingRollbackPhotoUrl;
        final errMsg =
            res is PhotoSettingError ? res.message : AppStrings.photoSettingError;
        state = state.copyWith(
          useGooglePhoto:
              _photoSettingRollbackUseGooglePhoto ?? state.useGooglePhoto,
          photoUrl: rollbackPhoto,
          clearPhotoUrl: rollbackPhoto == null,
          syncError: errMsg,
        );
      }
      return res;
    } finally {
      if (identical(_photoSettingInFlight, completer.future)) {
        _photoSettingInFlight = null;
      }
      completer.complete();
    }
  }

  /// İlk kullanım fotoğraf bilgilendirmesinin görüldüğünü sunucuya bildirir.
  /// Başarısız olursa kullanıcıyı rahatsız etmeden sessizce yok sayar.
  Future<void> markPhotoNoticeSeen() async {
    final apiClient = ref.read(profileApiClientProvider);
    final res = await apiClient.setPhotoSetting(noticeSeen: true);
    if (!ref.mounted) return;
    if (res is PhotoSettingSuccess) {
      state = state.copyWith(
        photoNoticeSeen: res.photoNoticeSeen,
        useGooglePhoto: res.useGooglePhoto,
        photoUrl: res.photoUrl,
        clearPhotoUrl: res.photoUrl == null,
      );
    }
  }

  /// Bilgilendirme diyaloğundan "Kapat" seçildiğinde Google fotoğrafını kapatır
  /// ve bilgilendirmeyi görüldü olarak işaretler.
  Future<PhotoSettingResult> disableGooglePhotoFromNotice() async {
    final prevUse = state.useGooglePhoto;
    final prevUrl = state.photoUrl;
    state = state.copyWith(
      useGooglePhoto: false,
      clearPhotoUrl: true,
      clearSyncError: true,
    );
    final apiClient = ref.read(profileApiClientProvider);
    final res = await apiClient.setPhotoSetting(
      enabled: false,
      noticeSeen: true,
    );
    if (!ref.mounted) return res;
    if (res is PhotoSettingSuccess) {
      state = state.copyWith(
        useGooglePhoto: res.useGooglePhoto,
        photoNoticeSeen: res.photoNoticeSeen,
        photoUrl: res.photoUrl,
        clearPhotoUrl: res.photoUrl == null,
      );
    } else {
      state = state.copyWith(
        useGooglePhoto: prevUse,
        photoUrl: prevUrl,
        clearPhotoUrl: prevUrl == null,
      );
    }
    return res;
  }

  Future<void> clearNickname() async {
    await _awaitCurrentSync();
    final repo = ref.read(profileRepositoryProvider);
    await repo.clear();
    state = const ProfileState(
      nickname: null,
      coins: 100,
      isLoaded: false,
      stats: UserStats(),
    );
  }

  /// Göç bildirimini temizler.
  void clearMigrationNotice() {
    if (state.pendingMigrationNotice != null) {
      state = state.copyWith(clearMigrationNotice: true);
    }
  }

  /// Kullanıcının maç isteklerini açıp kapatmasını sağlar (iyimser güncelleme + tek uçuşlu ardışık kuyruk + hata durumunda geri alma).
  Future<bool> updateAllowMatchRequests(bool allow) async {
    _pendingAllowMatchRequests = allow;
    state = state.copyWith(allowMatchRequests: allow);

    if (_isUpdatingAllowMatchRequests) {
      final existingCompleter = _settingsCompleter;
      if (existingCompleter != null) {
        return existingCompleter.future;
      }
    }

    _isUpdatingAllowMatchRequests = true;
    final completer = Completer<bool>();
    _settingsCompleter = completer;
    bool lastSuccess = true;

    try {
      while (_pendingAllowMatchRequests != null) {
        final target = _pendingAllowMatchRequests!;
        _pendingAllowMatchRequests = null;

        final apiClient = ref.read(profileApiClientProvider);
        final success = await apiClient.updateAllowMatchRequests(target);

        if (success) {
          _lastConfirmedAllowMatchRequests = target;
          lastSuccess = true;
        } else {
          lastSuccess = false;
          // Yeni bir bekleyen istek kuyruğa eklenmediyse, onaylanmış son sunucu değerine geri dön
          if (_pendingAllowMatchRequests == null && ref.mounted) {
            state = state.copyWith(allowMatchRequests: _lastConfirmedAllowMatchRequests);
          }
        }
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[ProfileNotifier] updateAllowMatchRequests error: $e\n$st');
      }
      lastSuccess = false;
      if (_pendingAllowMatchRequests == null && ref.mounted) {
        state = state.copyWith(allowMatchRequests: _lastConfirmedAllowMatchRequests);
      }
    } finally {
      _isUpdatingAllowMatchRequests = false;
      _settingsCompleter = null;
      if (!completer.isCompleted) {
        completer.complete(lastSuccess);
      }
    }

    return lastSuccess;
  }
}

final profileProvider = NotifierProvider<ProfileNotifier, ProfileState>(() {
  return ProfileNotifier();
});
