import 'avatar_ids.dart';

/// Solo rakipler için gerçek oyuncu dağılımına benzer şekilde deterministik
/// pseudo-random avatar kimliği atayıcısı.
///
/// Aynı rakip adı için her zaman aynı avatarı üretir.
/// BotFrameResolver'dan farklı bir tuz/sabit kullanır ki çerçeve ile korelasyon oluşmasın.
/// Dağılım:
/// - ~%50 'm1' (varsayılan)
/// - ~%50 kalan 7 avatar ('m2', 'm3', 'm4', 'f1', 'f2', 'f3', 'f4') arasında eşit
abstract final class BotAvatarResolver {
  static const List<String> _nonDefaultAvatars = [
    'm2',
    'm3',
    'm4',
    'f1',
    'f2',
    'f3',
    'f4',
  ];

  static String resolve(String botName) {
    final trimmed = botName.trim();
    if (trimmed.isEmpty) return AvatarIds.defaultId;

    // FNV-1a 32-bit hash (BotFrameResolver'dan farklı tuz ile)
    int hash = 0x811c9dc5 ^ 0x5A3C96E1;
    for (final unit in trimmed.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }

    final bucket = hash % 100;
    if (bucket < 50) {
      return AvatarIds.defaultId;
    }

    final secondaryIndex = (hash ~/ 100) % _nonDefaultAvatars.length;
    return _nonDefaultAvatars[secondaryIndex];
  }
}
