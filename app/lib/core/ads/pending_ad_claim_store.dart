import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ad_rewards_state.dart';

/// Güvenli 24 karakterli `[A-Za-z0-9_-]` reklam talep kimliği üretir.
String generateSecureAdClaimId({Random? random}) {
  const alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-';
  final rng = random ?? Random.secure();
  return List<String>.generate(
    24,
    (_) => alphabet[rng.nextInt(alphabet.length)],
  ).join();
}

@immutable
class PendingAdClaim {
  /// Eski sunucu akışı için: `'energy'` veya `'coins'`.
  final String type;

  /// Eski sunucu akışı için rastgele claimId.
  final String claimId;

  /// Yeni yer bazlı akış için `/ads/start` oturum belirteci.
  final String? token;

  /// Yeni yer bazlı akış için placement.
  final AdPlacement? placement;

  /// `loss_breath` için seçilen ödül türü.
  final AdRewardKind? rewardKind;

  /// Token son geçerlilik zamanı (epoch ms). Süresi dolduysa yeniden denenmez.
  final int? expiresAtMs;

  final int createdAtMs;

  const PendingAdClaim({
    this.type = '',
    this.claimId = '',
    this.token,
    this.placement,
    this.rewardKind,
    this.expiresAtMs,
    required this.createdAtMs,
  });

  const PendingAdClaim.token({
    required String this.token,
    required AdPlacement this.placement,
    this.rewardKind,
    required int this.expiresAtMs,
    required this.createdAtMs,
  })  : type = '',
        claimId = '';

  bool get isTokenClaim => token != null && token!.isNotEmpty;

  bool isExpiredAt(int nowMs) =>
      isTokenClaim && expiresAtMs != null && nowMs >= expiresAtMs!;

  Map<String, dynamic> toJson() => {
        'type': type,
        'claimId': claimId,
        if (token != null) 'token': token,
        if (placement != null) 'placement': placement!.wireName,
        if (rewardKind != null) 'rewardKind': rewardKind!.wireName,
        if (expiresAtMs != null) 'expiresAtMs': expiresAtMs,
        'createdAtMs': createdAtMs,
      };

  factory PendingAdClaim.fromJson(Map<String, dynamic> json) {
    return PendingAdClaim(
      type: json['type'] as String? ?? '',
      claimId: json['claimId'] as String? ?? '',
      token: json['token'] as String?,
      placement: AdPlacement.fromWire(json['placement'] as String?),
      rewardKind: AdRewardKind.fromWire(json['rewardKind'] as String?),
      expiresAtMs: (json['expiresAtMs'] as num?)?.toInt(),
      createdAtMs: (json['createdAtMs'] as num?)?.toInt() ?? 0,
    );
  }
}

abstract interface class PendingAdClaimStore {
  Future<PendingAdClaim?> load();
  Future<void> save(PendingAdClaim claim);
  Future<void> clear();
}

/// En fazla 1 bekleyen reklam ödülü talebini `SharedPreferences` içinde saklar.
class SharedPreferencesPendingAdClaimStore implements PendingAdClaimStore {
  static const String storageKey = 'pending_ad_reward_claim_v1';

  const SharedPreferencesPendingAdClaimStore();

  @override
  Future<PendingAdClaim?> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final claim = PendingAdClaim.fromJson(Map<String, dynamic>.from(decoded));
      if (claim.isTokenClaim) {
        if (claim.token!.length < 8) return null;
        return claim;
      }
      if ((claim.type != 'energy' && claim.type != 'coins') ||
          claim.claimId.length < 8) {
        return null;
      }
      return claim;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> save(PendingAdClaim claim) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(claim.toJson()));
    } catch (_) {}
  }

  @override
  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (_) {}
  }
}
