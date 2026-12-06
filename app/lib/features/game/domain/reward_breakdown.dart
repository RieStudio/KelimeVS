// Saf Dart - Flutter veya harici paket bağımlılığı yoktur.

/// Sunucunun `final` WS mesajı ve `POST /matches/solo` yanıtında
/// `rewardBreakdown` alanında döndüğü maç sonu jeton dökümü.
class RewardBreakdown {
  final int base;
  final int firstWin;
  final int streak;
  final int comeback;
  final int tempoPercent;
  final int matchIndexToday;

  const RewardBreakdown({
    required this.base,
    required this.firstWin,
    required this.streak,
    required this.comeback,
    required this.tempoPercent,
    required this.matchIndexToday,
  });

  int get total => base + firstWin + streak + comeback;

  /// `raw` geçerli bir harita değilse veya zorunlu alanlardan biri eksik/bozuksa `null` döner.
  static RewardBreakdown? tryParse(dynamic raw) {
    if (raw is! Map) return null;
    final map = raw is Map<String, dynamic>
        ? raw
        : Map<String, dynamic>.from(raw);

    final base = _parseNonNegInt(map['base']);
    final firstWin = _parseNonNegInt(map['firstWin']);
    final streak = _parseNonNegInt(map['streak']);
    final comeback = _parseNonNegInt(map['comeback']);
    final tempoPercent = _parseNonNegInt(map['tempoPercent']);
    final matchIndexToday = _parseNonNegInt(map['matchIndexToday']);

    if (base == null ||
        firstWin == null ||
        streak == null ||
        comeback == null ||
        tempoPercent == null ||
        tempoPercent <= 0 ||
        matchIndexToday == null) {
      return null;
    }

    return RewardBreakdown(
      base: base,
      firstWin: firstWin,
      streak: streak,
      comeback: comeback,
      tempoPercent: tempoPercent,
      matchIndexToday: matchIndexToday,
    );
  }

  static int? _parseNonNegInt(dynamic value) {
    if (value is! num || !value.isFinite) return null;
    final v = value.toInt();
    if (v < 0) return null;
    return v;
  }

  Map<String, dynamic> toJson() => {
        'base': base,
        'firstWin': firstWin,
        'streak': streak,
        'comeback': comeback,
        'tempoPercent': tempoPercent,
        'matchIndexToday': matchIndexToday,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RewardBreakdown &&
          runtimeType == other.runtimeType &&
          base == other.base &&
          firstWin == other.firstWin &&
          streak == other.streak &&
          comeback == other.comeback &&
          tempoPercent == other.tempoPercent &&
          matchIndexToday == other.matchIndexToday;

  @override
  int get hashCode => Object.hash(
        base,
        firstWin,
        streak,
        comeback,
        tempoPercent,
        matchIndexToday,
      );

  @override
  String toString() =>
      'RewardBreakdown(base: $base, firstWin: $firstWin, streak: $streak, comeback: $comeback, tempoPercent: $tempoPercent, matchIndexToday: $matchIndexToday)';
}
