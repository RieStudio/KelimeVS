import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/ads/ad_rewards_state.dart';
import '../../../core/config/server_config.dart';
import '../../../core/network/auth_http_executor.dart';
import '../../../core/strings/app_strings.dart';
import '../../../core/utils/avatar_ids.dart';
import '../../../core/utils/photo_url_helper.dart';
import '../../achievements/domain/user_achievement.dart';
export '../../achievements/domain/user_achievement.dart';
import '../../online/data/auth_token_provider.dart';
import '../domain/daily_calendar.dart';
export '../domain/daily_calendar.dart';
import '../domain/economy_config.dart';
import '../domain/energy_state.dart';

class UserStats {
  final int played;
  final int won;
  final int lost;
  final int correctAnswers;

  const UserStats({
    this.played = 0,
    this.won = 0,
    this.lost = 0,
    this.correctAnswers = 0,
  });

  /// Kazanma oranı (0.0 - 1.0 aralığında). Hiç maç yoksa (played == 0) null döner.
  double? get winRateRatio {
    if (played <= 0) return null;
    return won / played;
  }

  /// Tam sayı yüzde olarak biçimlendirilmiş kazanma oranı (örn. %67, %33, %100, %0).
  /// played == 0 ise "—" döner.
  String get winRateDisplay {
    if (played <= 0) return '—';
    final ratio = won / played;
    final percentage = (ratio * 100).round();
    return '%$percentage';
  }

  factory UserStats.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const UserStats();
    return UserStats(
      played: (json['played'] as num?)?.toInt() ?? 0,
      won: (json['won'] as num?)?.toInt() ?? 0,
      lost: (json['lost'] as num?)?.toInt() ?? 0,
      correctAnswers: (json['correctAnswers'] ?? json['correct_answers'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'played': played,
        'won': won,
        'lost': lost,
        'correctAnswers': correctAnswers,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UserStats &&
          runtimeType == other.runtimeType &&
          played == other.played &&
          won == other.won &&
          lost == other.lost &&
          correctAnswers == other.correctAnswers;

  @override
  int get hashCode =>
      played.hashCode ^ won.hashCode ^ lost.hashCode ^ correctAnswers.hashCode;
}

class FrameMigrationInfo {
  final int refundedCoins;
  final List<String> removedFrames;

  const FrameMigrationInfo({
    required this.refundedCoins,
    required this.removedFrames,
  });

  factory FrameMigrationInfo.fromJson(Map<String, dynamic> json) {
    return FrameMigrationInfo(
      refundedCoins: (json['refundedCoins'] ?? json['refunded_coins'] as num?)?.toInt() ?? 0,
      removedFrames: ((json['removedFrames'] ?? json['removed_frames']) as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}

class ProfileSyncException implements Exception {
  final String message;
  const ProfileSyncException([this.message = 'Sunucu profili yüklenemedi.']);

  @override
  String toString() => 'ProfileSyncException: $message';
}

bool _parseBool(dynamic val, {bool defaultValue = false}) {
  if (val is bool) return val;
  if (val is num) return val != 0;
  if (val is String) {
    final s = val.toLowerCase().trim();
    if (s == 'true' || s == '1') return true;
    if (s == 'false' || s == '0') return false;
  }
  return defaultValue;
}

Map<String, dynamic>? _asMap(dynamic val) {
  if (val == null) return null;
  if (val is Map<String, dynamic>) return val;
  if (val is Map) return Map<String, dynamic>.from(val);
  return null;
}

class UserProfileModel {
  final String uid;
  final String? nickname;
  final int coins;
  final UserStats stats;
  final int createdAt;
  final String equippedFrame;
  final String avatarId;
  final String? photoUrl;
  final bool useGooglePhoto;
  final bool photoBlocked;
  final bool photoNoticeSeen;
  final bool hasGooglePhoto;
  final EnergyState? energy;
  final int? serverNowMs;
  final FrameMigrationInfo? frameMigration;
  final bool isGuest;
  final bool allowMatchRequests;
  final List<UserAchievement> achievements;
  final int currentStreak;
  final int maxStreak;
  final AdRewardsInfo adRewards;
  final EconomyConfig? economy;
  final DailyCalendarInfo? dailyCalendar;

  const UserProfileModel({
    required this.uid,
    required this.nickname,
    required this.coins,
    this.stats = const UserStats(),
    this.createdAt = 0,
    this.equippedFrame = 'classic',
    this.avatarId = AvatarIds.defaultId,
    this.photoUrl,
    this.useGooglePhoto = true,
    this.photoBlocked = false,
    this.photoNoticeSeen = false,
    this.hasGooglePhoto = false,
    this.energy,
    this.serverNowMs,
    this.frameMigration,
    this.isGuest = false,
    this.allowMatchRequests = true,
    this.achievements = const [],
    this.currentStreak = 0,
    this.maxStreak = 0,
    this.adRewards = const AdRewardsInfo.disabled(),
    this.economy,
    this.dailyCalendar,
  });

  int get played => stats.played;
  int get won => stats.won;
  int get lost => stats.lost;
  int get correctAnswers => stats.correctAnswers;
  double? get winRateRatio => stats.winRateRatio;
  String get winRateDisplay => stats.winRateDisplay;

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    final statsJson = _asMap(json['stats']);
    final energyJson = _asMap(json['energy']);
    final migrationJson = _asMap(json['frameMigration'] ?? json['frame_migration']);
    final rawAchievements = json['achievements'] as List<dynamic>?;
    final achievements = rawAchievements != null
        ? rawAchievements
            .whereType<Map>()
            .map((e) => UserAchievement.fromJson(Map<String, dynamic>.from(e)))
            .toList()
        : const <UserAchievement>[];

    final currentStreak =
        (json['currentStreak'] ?? json['current_streak'] as num?)?.toInt() ?? 0;
    final maxStreak =
        (json['maxStreak'] ?? json['max_streak'] as num?)?.toInt() ?? 0;
    final adRewardsJson = _asMap(json['adRewards'] ?? json['ad_rewards']);
    final economyJson = _asMap(json['economy']);
    final parsedEconomy =
        economyJson != null ? EconomyConfig.fromJson(economyJson) : null;

    return UserProfileModel(
      uid: json['uid'] as String? ?? '',
      nickname: json['nickname'] as String?,
      coins: (json['coins'] as num?)?.toInt() ?? 100,
      stats: UserStats.fromJson(statsJson ?? json),
      createdAt: (json['createdAt'] ?? json['created_at'] as num?)?.toInt() ?? 0,
      equippedFrame: (json['equippedFrame'] ?? json['equipped_frame']) as String? ?? 'classic',
      avatarId: AvatarIds.normalize((json['avatarId'] ?? json['avatar_id']) as String?),
      photoUrl: PhotoUrlHelper.sanitize(
        (json['photoUrl'] ?? json['photo_url']) as String?,
      ),
      useGooglePhoto: _parseBool(
        json['useGooglePhoto'] ?? json['use_google_photo'],
        defaultValue: true,
      ),
      photoBlocked: _parseBool(
        json['photoBlocked'] ?? json['photo_blocked'],
      ),
      photoNoticeSeen: _parseBool(
        json['photoNoticeSeen'] ?? json['photo_notice_seen'],
      ),
      hasGooglePhoto: _parseBool(
        json['hasGooglePhoto'] ?? json['has_google_photo'],
      ),
      energy: energyJson != null
          ? EnergyState.fromJson(
              energyJson,
              fallbackMax: parsedEconomy?.energy.max,
              fallbackRegenSeconds: parsedEconomy?.energy.regenSeconds,
            )
          : null,
      serverNowMs: (json['serverNowMs'] ?? json['server_now_ms'] as num?)?.toInt(),
      frameMigration: migrationJson != null
          ? FrameMigrationInfo.fromJson(migrationJson)
          : null,
      isGuest: _parseBool(json['isGuest'] ?? json['is_guest']),
      allowMatchRequests: _parseBool(
        json['allowMatchRequests'] ?? json['allow_match_requests'],
        defaultValue: true,
      ),
      achievements: achievements,
      currentStreak: currentStreak,
      maxStreak: maxStreak,
      adRewards: AdRewardsInfo.fromJson(
        adRewardsJson,
        fallbackEnergyAmount: parsedEconomy?.ads.energyAmount,
        fallbackCoinsAmount: parsedEconomy?.ads.coinsAmount,
      ),
      economy: parsedEconomy,
      dailyCalendar: DailyCalendarInfo.tryParse(
        json['dailyCalendar'] ?? json['daily_calendar'],
      ),
    );
  }
}

sealed class ProfileUpdateResult {
  const ProfileUpdateResult();
}

class ProfileUpdateSuccess extends ProfileUpdateResult {
  final String nickname;
  const ProfileUpdateSuccess(this.nickname);
}

class ProfileUpdateBlockedNickname extends ProfileUpdateResult {
  final String message;
  const ProfileUpdateBlockedNickname([this.message = AppStrings.nicknameBlockedError]);
}

class ProfileUpdateInvalidNickname extends ProfileUpdateResult {
  final String message;
  const ProfileUpdateInvalidNickname(this.message);
}

class ProfileUpdateCooldown extends ProfileUpdateResult {
  final int remainingSeconds;
  final String message;
  const ProfileUpdateCooldown({
    required this.remainingSeconds,
    required this.message,
  });
}

class ProfileUpdateNetworkError extends ProfileUpdateResult {
  final Object error;
  const ProfileUpdateNetworkError(this.error);
}

sealed class DailyCalendarClaimResult {
  const DailyCalendarClaimResult();
}

class DailyCalendarClaimSuccess extends DailyCalendarClaimResult {
  final int coins;
  final int energy;
  final int dayIndexAfter;
  final int balance;
  final EnergyState? energyState;
  final DailyCalendarInfo dailyCalendar;

  const DailyCalendarClaimSuccess({
    required this.coins,
    required this.energy,
    required this.dayIndexAfter,
    required this.balance,
    this.energyState,
    required this.dailyCalendar,
  });
}

class DailyCalendarAlreadyClaimed extends DailyCalendarClaimResult {
  final DailyCalendarInfo? dailyCalendar;

  const DailyCalendarAlreadyClaimed({this.dailyCalendar});
}

class DailyCalendarDisabled extends DailyCalendarClaimResult {
  final DailyCalendarInfo? dailyCalendar;

  const DailyCalendarDisabled({this.dailyCalendar});
}

class DailyCalendarClaimNetworkError extends DailyCalendarClaimResult {
  final String message;

  const DailyCalendarClaimNetworkError([
    this.message = 'Bağlantı hatası. Tekrar dene.',
  ]);
}

sealed class AvatarUpdateResult {
  const AvatarUpdateResult();
}

class AvatarUpdateSuccess extends AvatarUpdateResult {
  final String avatarId;
  final bool useGooglePhoto;
  final String? photoUrl;
  const AvatarUpdateSuccess(
    this.avatarId, {
    this.useGooglePhoto = false,
    this.photoUrl,
  });
}

class AvatarUpdateInvalid extends AvatarUpdateResult {
  final String message;
  const AvatarUpdateInvalid([this.message = 'Geçersiz avatar kimliği.']);
}

class AvatarUpdateNetworkError extends AvatarUpdateResult {
  final String message;
  const AvatarUpdateNetworkError([this.message = 'Avatar güncellenemedi. Tekrar dene.']);
}

sealed class PhotoSettingResult {
  const PhotoSettingResult();
}

class PhotoSettingSuccess extends PhotoSettingResult {
  final bool useGooglePhoto;
  final bool photoNoticeSeen;
  final String? photoUrl;

  const PhotoSettingSuccess({
    required this.useGooglePhoto,
    required this.photoNoticeSeen,
    this.photoUrl,
  });
}

class PhotoSettingGuestUnavailable extends PhotoSettingResult {
  const PhotoSettingGuestUnavailable();
}

class PhotoSettingError extends PhotoSettingResult {
  final String message;
  const PhotoSettingError([this.message = AppStrings.photoSettingError]);
}

abstract interface class ProfileApiClient {
  Future<UserProfileModel?> getProfile();
  Future<ProfileUpdateResult> updateNickname(String nickname);
  Future<AvatarUpdateResult> setAvatar(String avatarId);
  Future<PhotoSettingResult> setPhotoSetting({bool? enabled, bool? noticeSeen});
  Future<bool> deleteProfile();
  Future<bool> updateAllowMatchRequests(bool allow);
  Future<DailyCalendarClaimResult> claimDailyCalendar();
}

class HttpProfileApiClient implements ProfileApiClient {
  final AuthTokenProvider authTokenProvider;
  final HttpClient Function()? clientFactory;
  final void Function()? onAccountDeleted;

  const HttpProfileApiClient({
    required this.authTokenProvider,
    this.clientFactory,
    this.onAccountDeleted,
  });

  @override
  Future<UserProfileModel?> getProfile() async {
    final uri = Uri.parse(ServerConfig.meUrl);

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'GET',
        clientFactory: clientFactory,
      );

      if (response == null) {
        if (kDebugMode) {
          debugPrint('[HttpProfileApiClient] getProfile: response is null (token unavailable or network failure)');
        }
        return null;
      }

      if (response.statusCode == 200) {
        final Map<String, dynamic> decoded;
        try {
          decoded = response.decodeJsonMap();
        } catch (jsonErr, jsonSt) {
          if (kDebugMode) {
            debugPrint(
              '[HttpProfileApiClient] getProfile JSON decode error: $jsonErr\n$jsonSt\nHTTP 200',
            );
          }
          return null;
        }

        try {
          return UserProfileModel.fromJson(decoded);
        } catch (parseError, st) {
          if (kDebugMode) {
            final keys = decoded.keys.toList();
            debugPrint(
              '[HttpProfileApiClient] getProfile UserProfileModel parse error: $parseError\n$st\nHTTP 200, responseKeys: $keys',
            );
          }
          return null;
        }
      } else if (response.statusCode == 410) {
        onAccountDeleted?.call();
        return null;
      }

      if (kDebugMode) {
        List<String>? bodyKeys;
        try {
          final decoded = jsonDecode(response.body);
          if (decoded is Map) {
            bodyKeys = decoded.keys.map((k) => k.toString()).toList();
          }
        } catch (_) {}
        debugPrint(
          '[HttpProfileApiClient] getProfile unexpected HTTP status: ${response.statusCode}, bodyKeys: $bodyKeys',
        );
      }
      return null;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[HttpProfileApiClient] getProfile exception: $e\n$st');
      }
      return null;
    }
  }

  @override
  Future<ProfileUpdateResult> updateNickname(String nickname) async {
    final uri = Uri.parse(ServerConfig.nicknameUrl);

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'PUT',
        clientFactory: clientFactory,
        jsonBody: {'nickname': nickname},
      );

      if (response == null) {
        return const ProfileUpdateNetworkError('Auth token unavailable');
      }

      if (response.statusCode == 200) {
        final decoded = response.decodeJsonMap();
        final normalized = decoded['nickname'] as String? ?? nickname.trim();
        return ProfileUpdateSuccess(normalized);
      } else if (response.statusCode == 410) {
        onAccountDeleted?.call();
        return const ProfileUpdateNetworkError('account_deleted');
      } else if (response.statusCode == 422) {
        String msg = AppStrings.nicknameBlockedError;
        try {
          final decoded = response.decodeJsonMap();
          if (decoded['message'] is String && (decoded['message'] as String).isNotEmpty) {
            msg = decoded['message'] as String;
          }
        } catch (_) {}
        return ProfileUpdateBlockedNickname(msg);
      } else if (response.statusCode == 403) {
        String msg = AppStrings.guestNicknameLocked;
        try {
          final decoded = response.decodeJsonMap();
          msg = decoded['message'] as String? ?? msg;
        } catch (_) {}
        return ProfileUpdateInvalidNickname(msg);
      } else if (response.statusCode == 429) {
        int remainingSeconds = 86400;
        String msg = AppStrings.nicknameCooldownError;
        try {
          final decoded = response.decodeJsonMap();
          msg = decoded['message'] as String? ?? msg;
          if (decoded['remainingSeconds'] is num) {
            remainingSeconds = (decoded['remainingSeconds'] as num).toInt();
          }
        } catch (_) {}
        return ProfileUpdateCooldown(
          remainingSeconds: remainingSeconds,
          message: msg,
        );
      } else if (response.statusCode == 400) {
        String msg = 'Geçersiz takma ad';
        try {
          final decoded = response.decodeJsonMap();
          if (decoded['error'] == 'nickname_blocked') {
            return ProfileUpdateBlockedNickname(
              decoded['message'] as String? ?? AppStrings.nicknameBlockedError,
            );
          }
          msg = decoded['message'] as String? ?? msg;
        } catch (_) {}
        return ProfileUpdateInvalidNickname(msg);
      } else {
        return ProfileUpdateNetworkError(
          'HTTP ${response.statusCode}: ${response.body}',
        );
      }
    } catch (e) {
      return ProfileUpdateNetworkError(e);
    }
  }

  @override
  Future<bool> deleteProfile() async {
    final uri = Uri.parse(ServerConfig.meUrl);

    final response = await AuthHttpExecutor.execute(
      authTokenProvider: authTokenProvider,
      uri: uri,
      method: 'DELETE',
      clientFactory: clientFactory,
    );

    if (response == null) {
      throw const SocketException('Yetkilendirme jetonu alınamadı');
    }

    if (response.statusCode == 200 || response.statusCode == 410) {
      return true;
    }
    throw HttpException(
      'Hesap silinemedi (HTTP ${response.statusCode}: ${response.body})',
      uri: uri,
    );
  }

  @override
  Future<bool> updateAllowMatchRequests(bool allow) async {
    final uri = Uri.parse(ServerConfig.settingsUrl);

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'PUT',
        clientFactory: clientFactory,
        jsonBody: {'allowMatchRequests': allow},
      );

      if (response == null) return false;

      if (response.statusCode == 200) {
        try {
          final map = response.decodeJsonMap();
          if (map['ok'] == false) return false;
          if (map.containsKey('allowMatchRequests')) {
            return map['allowMatchRequests'] == allow;
          }
          return map['ok'] == true;
        } catch (_) {
          return false;
        }
      } else if (response.statusCode == 410) {
        onAccountDeleted?.call();
        return false;
      }
      return false;
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[HttpProfileApiClient] updateAllowMatchRequests exception: $e\n$st');
      }
      return false;
    }
  }

  @override
  Future<DailyCalendarClaimResult> claimDailyCalendar() async {
    final uri = Uri.parse(ServerConfig.calendarClaimUrl);

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'POST',
        clientFactory: clientFactory,
        jsonBody: const <String, dynamic>{},
      );

      if (response == null) {
        return const DailyCalendarClaimNetworkError();
      }

      if (response.statusCode == 200) {
        try {
          final decoded = response.decodeJsonMap();
          final dailyCalendar = DailyCalendarInfo.tryParse(
            decoded['dailyCalendar'] ?? decoded['daily_calendar'],
          );
          final balanceRaw = decoded['balance'];
          if (dailyCalendar == null || balanceRaw is! num) {
            return const DailyCalendarClaimNetworkError();
          }
          final energyJson = _asMap(
            decoded['energyState'] ?? decoded['energy_state'],
          );
          final energyState =
              energyJson != null ? EnergyState.fromJson(energyJson) : null;
          final coins = (decoded['coins'] as num?)?.toInt() ?? 0;
          final energy = (decoded['energy'] as num?)?.toInt() ?? 0;
          final dayIndexAfter =
              (decoded['dayIndexAfter'] as num?)?.toInt() ??
              dailyCalendar.dayIndex;

          return DailyCalendarClaimSuccess(
            coins: coins,
            energy: energy,
            dayIndexAfter: dayIndexAfter,
            balance: balanceRaw.toInt(),
            energyState: energyState,
            dailyCalendar: dailyCalendar,
          );
        } catch (e, st) {
          if (kDebugMode) {
            debugPrint(
              '[HttpProfileApiClient] claimDailyCalendar parse error: $e\n$st',
            );
          }
          return const DailyCalendarClaimNetworkError();
        }
      } else if (response.statusCode == 409) {
        DailyCalendarInfo? dailyCalendar;
        try {
          final decoded = response.decodeJsonMap();
          dailyCalendar = DailyCalendarInfo.tryParse(
            decoded['dailyCalendar'] ?? decoded['daily_calendar'],
          );
        } catch (_) {}
        return DailyCalendarAlreadyClaimed(dailyCalendar: dailyCalendar);
      } else if (response.statusCode == 503) {
        DailyCalendarInfo? dailyCalendar;
        try {
          final decoded = response.decodeJsonMap();
          dailyCalendar = DailyCalendarInfo.tryParse(
            decoded['dailyCalendar'] ?? decoded['daily_calendar'],
          );
        } catch (_) {}
        return DailyCalendarDisabled(dailyCalendar: dailyCalendar);
      } else if (response.statusCode == 410) {
        onAccountDeleted?.call();
        return const DailyCalendarClaimNetworkError('account_deleted');
      }

      return const DailyCalendarClaimNetworkError();
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[HttpProfileApiClient] claimDailyCalendar exception: $e\n$st');
      }
      return const DailyCalendarClaimNetworkError();
    }
  }

  @override
  Future<AvatarUpdateResult> setAvatar(String avatarId) async {
    if (!AvatarIds.isValid(avatarId)) {
      return const AvatarUpdateInvalid();
    }
    final uri = Uri.parse(ServerConfig.avatarUrl);

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'POST',
        clientFactory: clientFactory,
        jsonBody: {'avatarId': avatarId},
      );

      if (response == null) {
        return const AvatarUpdateNetworkError();
      }

      if (response.statusCode == 200) {
        try {
          final map = response.decodeJsonMap();
          if (map['ok'] == true) {
            return AvatarUpdateSuccess(
              AvatarIds.normalize(map['avatarId'] as String?),
              useGooglePhoto: _parseBool(
                map['useGooglePhoto'] ?? map['use_google_photo'],
                defaultValue: false,
              ),
              photoUrl: PhotoUrlHelper.sanitize(
                (map['photoUrl'] ?? map['photo_url']) as String?,
              ),
            );
          }
          return const AvatarUpdateNetworkError();
        } catch (_) {
          return const AvatarUpdateNetworkError();
        }
      } else if (response.statusCode == 400) {
        return const AvatarUpdateInvalid();
      } else if (response.statusCode == 410) {
        onAccountDeleted?.call();
        return const AvatarUpdateNetworkError('account_deleted');
      }

      return const AvatarUpdateNetworkError();
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[HttpProfileApiClient] setAvatar exception: $e\n$st');
      }
      return const AvatarUpdateNetworkError();
    }
  }

  @override
  Future<PhotoSettingResult> setPhotoSetting({
    bool? enabled,
    bool? noticeSeen,
  }) async {
    if (enabled == null && noticeSeen == null) {
      return const PhotoSettingError();
    }
    final uri = Uri.parse(ServerConfig.photoSettingUrl);
    final body = <String, dynamic>{};
    if (enabled != null) body['enabled'] = enabled;
    if (noticeSeen != null) body['noticeSeen'] = noticeSeen;

    try {
      final response = await AuthHttpExecutor.execute(
        authTokenProvider: authTokenProvider,
        uri: uri,
        method: 'POST',
        clientFactory: clientFactory,
        jsonBody: body,
      );

      if (response == null) {
        return const PhotoSettingError();
      }

      if (response.statusCode == 200) {
        try {
          final map = response.decodeJsonMap();
          if (map['ok'] == true) {
            return PhotoSettingSuccess(
              useGooglePhoto: _parseBool(
                map['useGooglePhoto'] ?? map['use_google_photo'],
                defaultValue: enabled ?? true,
              ),
              photoNoticeSeen: _parseBool(
                map['photoNoticeSeen'] ?? map['photo_notice_seen'],
                defaultValue: noticeSeen ?? false,
              ),
              photoUrl: PhotoUrlHelper.sanitize(
                (map['photoUrl'] ?? map['photo_url']) as String?,
              ),
            );
          }
          return const PhotoSettingError();
        } catch (_) {
          return const PhotoSettingError();
        }
      } else if (response.statusCode == 403) {
        return const PhotoSettingGuestUnavailable();
      } else if (response.statusCode == 410) {
        onAccountDeleted?.call();
        return const PhotoSettingError('account_deleted');
      }

      return const PhotoSettingError();
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[HttpProfileApiClient] setPhotoSetting exception: $e\n$st');
      }
      return const PhotoSettingError();
    }
  }
}
