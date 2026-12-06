// Saf Dart - Flutter veya harici paket bağımlılığı yoktur.

/// Sunucunun `final` WS mesajı ve `POST /matches/solo` yanıtında
/// `energyBreakdown` alanında döndüğü maç sonu enerji özeti.
class EnergyBreakdown {
  final int winRefund;
  final int breath;
  final int winsToday;

  const EnergyBreakdown({
    required this.winRefund,
    required this.breath,
    required this.winsToday,
  });

  /// `raw` geçerli bir harita değilse veya zorunlu alanlardan biri eksik/bozuksa `null` döner.
  static EnergyBreakdown? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw is Map<String, dynamic>
        ? raw
        : Map<String, dynamic>.from(raw);

    final winRefund = _parseNonNegInt(map['winRefund']);
    final breath = _parseNonNegInt(map['breath']);
    final winsToday = _parseNonNegInt(map['winsToday']);

    if (winRefund == null || breath == null || winsToday == null) {
      return null;
    }

    return EnergyBreakdown(
      winRefund: winRefund,
      breath: breath,
      winsToday: winsToday,
    );
  }

  static int? _parseNonNegInt(dynamic value) {
    if (value is! num || !value.isFinite) return null;
    final v = value.toInt();
    if (v < 0) return null;
    return v;
  }

  Map<String, dynamic> toJson() => {
        'winRefund': winRefund,
        'breath': breath,
        'winsToday': winsToday,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EnergyBreakdown &&
          runtimeType == other.runtimeType &&
          winRefund == other.winRefund &&
          breath == other.breath &&
          winsToday == other.winsToday;

  @override
  int get hashCode => Object.hash(winRefund, breath, winsToday);

  @override
  String toString() =>
      'EnergyBreakdown(winRefund: $winRefund, breath: $breath, winsToday: $winsToday)';
}
