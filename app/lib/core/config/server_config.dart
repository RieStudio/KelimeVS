/// Sunucu adresi, WebSocket URL dönüşümü ve uç nokta yapılandırması.
///
/// Varsayılan sunucu adresi [defaultServerUrl]'dir.
/// `--dart-define=SERVER_URL=...` derleme bayrağı ile dinamik olarak ezilebilir.
abstract final class ServerConfig {
  /// Varsayılan sunucu adresi.
  static const String defaultServerUrl = 'https://api.riestudio.com.tr';

  /// Ortam değişkeninden (`--dart-define=SERVER_URL=...`) alınan veya varsayılan sunucu adresi.
  static const String serverUrl = String.fromEnvironment(
    'SERVER_URL',
    defaultValue: defaultServerUrl,
  );

  /// HTTP(S) adresini WebSocket (WS/WSS) adresine dönüştürür.
  ///
  /// - `https://example.com` -> `wss://example.com`
  /// - `http://localhost:8787` -> `ws://localhost:8787`
  /// - Zaten `wss://` veya `ws://` ile başlıyorsa aynen döner.
  static String toWebSocketUrl(String url) {
    final trimmed = url.trim();
    if (trimmed.startsWith('https://')) {
      return 'wss://${trimmed.substring('https://'.length)}';
    } else if (trimmed.startsWith('http://')) {
      return 'ws://${trimmed.substring('http://'.length)}';
    } else if (trimmed.startsWith('wss://') || trimmed.startsWith('ws://')) {
      return trimmed;
    }
    return 'wss://$trimmed';
  }

  /// Sunucunun WebSocket ana adresi.
  static String get wsUrl => toWebSocketUrl(serverUrl);

  /// Sağlık kontrolü yolu.
  static const String healthPath = '/health';

  /// Kullanıcı profili yolu.
  static const String mePath = '/me';

  /// Takma ad güncelleme yolu.
  static const String nicknamePath = '/me/nickname';

  /// Çerçeve kuşanma yolu.
  static const String framePath = '/me/frame';

  /// Avatar seçme yolu.
  static const String avatarPath = '/me/avatar';

  /// Google fotoğrafı tercihi ve bilgilendirme yolu.
  static const String photoSettingPath = '/me/photo-setting';

  /// Mağaza durumu yolu.
  static const String storePath = '/store';

  /// Satın alma yolu.
  static const String purchasePath = '/store/purchase';

  /// Enerji satın alma yolu.
  static const String energyPath = '/store/energy';

  /// Ödüllü reklam oturum başlatma yolu.
  static const String adsStartPath = '/ads/start';

  /// Ödüllü reklam talep yolu.
  static const String adsRewardPath = '/ads/reward';

  /// Günlük giriş takvimi ödül talep yolu.
  static const String calendarClaimPath = '/calendar/claim';

  /// Güçlendirici harcama yolu.
  static const String powerupsSpendPath = '/powerups/spend';

  /// Solo maç sonucu bildirme yolu.
  static const String soloMatchPath = '/matches/solo';

  /// Liderlik tablosu yolu.
  static const String leaderboardPath = '/leaderboard';

  /// Kullanıcı ayarları yolu.
  static const String settingsPath = '/me/settings';

  /// Kullanıcı bildirim ve maç isteği WebSocket yolu.
  static const String userWsPath = '/ws/user';

  /// Eşleştirme WebSocket yolu.
  static const String matchmakingWsPath = '/ws/matchmaking';

  /// Maç WebSocket yolu şablonu.
  static String matchWsPath(String matchId) => '/ws/match/$matchId';

  /// Tam Sağlık Kontrolü HTTP URL'si.
  static String get healthUrl => joinUrl(serverUrl, healthPath);

  /// Tam Profil HTTP URL'si.
  static String get meUrl => joinUrl(serverUrl, mePath);

  /// Tam Günlük Takvim Ödül Talep HTTP URL'si.
  static String get calendarClaimUrl => joinUrl(serverUrl, calendarClaimPath);

  /// Tam Takma Ad Güncelleme HTTP URL'si.
  static String get nicknameUrl => joinUrl(serverUrl, nicknamePath);

  /// Tam Çerçeve Güncelleme HTTP URL'si.
  static String get frameUrl => joinUrl(serverUrl, framePath);

  /// Tam Avatar Güncelleme HTTP URL'si.
  static String get avatarUrl => joinUrl(serverUrl, avatarPath);

  /// Tam Google Fotoğrafı Ayarı HTTP URL'si.
  static String get photoSettingUrl => joinUrl(serverUrl, photoSettingPath);

  /// Tam Mağaza HTTP URL'si.
  static String get storeUrl => joinUrl(serverUrl, storePath);

  /// Tam Satın Alma HTTP URL'si.
  static String get purchaseUrl => joinUrl(serverUrl, purchasePath);

  /// Tam Enerji Satın Alma HTTP URL'si.
  static String get energyUrl => joinUrl(serverUrl, energyPath);

  /// Tam Ödüllü Reklam Talep HTTP URL'si.
  static String get adsRewardUrl => joinUrl(serverUrl, adsRewardPath);

  /// Tam Güçlendirici Harcama HTTP URL'si.
  static String get powerupsSpendUrl => joinUrl(serverUrl, powerupsSpendPath);

  /// Tam Solo Maç Sonucu HTTP URL'si.
  static String get soloMatchUrl => joinUrl(serverUrl, soloMatchPath);

  /// Tam Liderlik Tablosu HTTP URL'si.
  static String get leaderboardUrl => joinUrl(serverUrl, leaderboardPath);

  /// Tam Kullanıcı Ayarları HTTP URL'si.
  static String get settingsUrl => joinUrl(serverUrl, settingsPath);

  /// Tam Eşleştirme WebSocket URL'si.
  static String get matchmakingWsUrl => joinUrl(wsUrl, matchmakingWsPath);

  /// Tam Kullanıcı Bildirim ve Maç İsteği WebSocket URL'si.
  static String get userWsUrl => joinUrl(wsUrl, userWsPath);

  /// Tam Maç WebSocket URL'si.
  static String matchWsUrl(String matchId) =>
      joinUrl(wsUrl, matchWsPath(matchId));

  /// İki URL parçasını güvenle birleştirir.
  static String joinUrl(String base, String path) {
    final cleanBase = base.endsWith('/')
        ? base.substring(0, base.length - 1)
        : base;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    return '$cleanBase$cleanPath';
  }
}
