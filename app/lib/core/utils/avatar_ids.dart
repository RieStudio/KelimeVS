/// Gömülü oyuncu avatar kimlikleri ve yardımcı fonksiyonlar.
abstract final class AvatarIds {
  static const String defaultId = 'm1';

  static const List<String> all = [
    'm1',
    'm2',
    'm3',
    'm4',
    'f1',
    'f2',
    'f3',
    'f4',
  ];

  static const Set<String> _validSet = {
    'm1',
    'm2',
    'm3',
    'm4',
    'f1',
    'f2',
    'f3',
    'f4',
  };

  /// Verilen değer geçerli bir avatar kimliği ise true döner.
  static bool isValid(String? value) {
    if (value == null) return false;
    return _validSet.contains(value);
  }

  /// Bilinmeyen, null veya boş değerleri varsayılan 'm1' olarak normalize eder.
  static String normalize(String? value) {
    if (value == null) return defaultId;
    final trimmed = value.trim();
    if (_validSet.contains(trimmed)) return trimmed;
    return defaultId;
  }

  /// Verilen avatar kimliğine karşılık gelen WebP varlık yolunu döner.
  static String assetPath(String? id) {
    return 'assets/avatars/${normalize(id)}.webp';
  }
}
