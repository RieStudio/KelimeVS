/// Sunucudan gelen profil fotoğrafı URL'lerini istemci tarafında doğrular.
/// Yalnızca https şeması ve googleusercontent.com (alt alanlar dahil) kabul edilir.
abstract final class PhotoUrlHelper {
  static const int maxLength = 512;

  static String? sanitize(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > maxLength) return null;

    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;
    if (uri.scheme.toLowerCase() != 'https') return null;
    if (!uri.hasAuthority || uri.userInfo.isNotEmpty || uri.hasPort) return null;

    final host = uri.host.toLowerCase();
    if (host != 'googleusercontent.com' &&
        !host.endsWith('.googleusercontent.com')) {
      return null;
    }

    return trimmed;
  }
}
