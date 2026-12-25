import 'legal_documents.dart';

// TODO: ekonomi kararı

/// Uygulama yapılandırması ve geçici sabitler.
abstract final class AppConfig {
  /// Maç kazanma jeton ödülü (geçici sabit).
  static const int matchWinCoinReward = 30;

  /// Maç kaybetme jeton ödülü (geçici sabit).
  static const int matchLoseCoinReward = 5;

  // TODO: İleride Firebase Remote Config'e bağlanacak
  /// Çevrimiçi eşleştirmenin aktif olup olmadığı (kur-bırak düğmesi).
  /// `--dart-define=ONLINE_MATCHMAKING=false` ile kapatılabilir.
  static const bool onlineMatchmakingEnabled = bool.fromEnvironment(
    'ONLINE_MATCHMAKING',
    defaultValue: true,
  );

  /// Aydınlatma Metni ve Gizlilik Politikası web sayfası adresi.
  static const String privacyPolicyUrl = LegalDocuments.privacyPolicyUrl;

  /// Kullanım Koşulları web sayfası adresi.
  static const String termsOfUseUrl = LegalDocuments.termsOfUseUrl;

  /// Destek ve iletişim e-posta adresi.
  static const String supportEmail = LegalDocuments.supportEmail;

  /// Destek e-postası varsayılan konu başlığı.
  static const String supportSubject = 'KelimeVS Destek';

  /// Android paket kimliği.
  static const String androidPackageName = 'com.kelimevs.app';

  /// Google Play uygulama içi mağaza derin bağlantısı.
  static const String playStoreMarketUrl =
      'market://details?id=$androidPackageName';

  /// Google Play web yedek bağlantısı.
  static const String playStoreWebUrl =
      'https://play.google.com/store/apps/details?id=$androidPackageName';
}

