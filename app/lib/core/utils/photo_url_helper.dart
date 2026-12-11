/// Sunucudan gelen profil fotoğrafı URL'lerini istemci tarafında doğrular.
/// Yalnızca https şeması ve googleusercontent.com (alt alanlar dahil) kabul edilir.
abstract final class PhotoUrlHelper {
  static const int maxLength = 512;
  static const int defaultPhotoSizePx = 128;
  static const int maxPhotoSizePx = 256;
  static final RegExp _sizeSuffixRegex = RegExp(r'=s\d+-c$');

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

  /// Doğrulanmış googleusercontent URL'sindeki `=sNNN-c` boyut son ekini
  /// [displayPx] değerine göre 64'ün katına yukarı yuvarlayarak (128..256) günceller.
  /// Son ek yoksa veya beklenmeyen biçimdeyse URL'yi değiştirmeden döndürür.
  static String? withTargetSize(String? raw, {required double displayPx}) {
    final valid = sanitize(raw);
    if (valid == null) return null;

    final uri = Uri.tryParse(valid);
    if (uri == null || !_sizeSuffixRegex.hasMatch(uri.path)) {
      return valid;
    }

    final safePx =
        displayPx.isFinite && displayPx > 0 ? displayPx : defaultPhotoSizePx.toDouble();
    final targetPx = ((safePx / 64.0).ceil() * 64)
        .clamp(defaultPhotoSizePx, maxPhotoSizePx);

    final updatedPath = uri.path.replaceFirst(_sizeSuffixRegex, '=s$targetPx-c');
    final updated = uri.replace(path: updatedPath).toString();
    if (updated.length > maxLength) {
      return valid;
    }
    return updated;
  }
}
