/// Yasal belge sürümleri, web adresleri ve iletişim sabitleri (tek kaynak).
abstract final class LegalDocuments {
  /// Yasal belge sürüm numarası.
  ///
  /// Belge içeriği güncellendiğinde bu değer artırılır ve kullanıcıya
  /// ilk açılış yasal onay ekranı yeniden gösterilir.
  static const int legalDocsVersion = 1;

  /// Yasal sayfaların barındırıldığı ana alan adı.
  static const String baseUrl = 'https://riestudio.com.tr';

  /// Aydınlatma Metni ve Gizlilik Politikası web adresi.
  static const String privacyPolicyUrl = '$baseUrl/privacy';

  /// Kullanım Koşulları web adresi.
  static const String termsOfUseUrl = '$baseUrl/terms';

  /// Veri talepleri ve destek iletişim e-posta adresi.
  static const String supportEmail = 'contact@riestudio.com.tr';
}
