abstract final class AppStrings {
  // Alt Gezinme Sekmeleri
  static const String navHome = 'Ana Sayfa';
  static const String navLeaderboard = 'Sıralama';
  static const String navShop = 'Mağaza';
  static const String navProfile = 'Profil';

  // Ana Ekran
  static const String quickMatch = 'Hızlı Maç';
  static const String quickMatchSubtitle = 'Rastgele bir rakiple eşleş';
  static const String playWithFriend = 'Arkadaşınla Oyna';
  static const String comingSoon = 'Yakında';
  static const String recentMatches = 'SON MAÇLARIM';
  static const String noMatchesYet = 'Henüz maç oynamadın. İlk maçını oyna!';
  static const String noMatchesHistoryReset =
      'Maç geçmişi çıkış yapınca veya hesap değiştirince sıfırlanır. Yeni oynadığın maçlar burada görünecek.';
  static const String slogan = 'Hızlı düşün, doğru yaz!';
  static const String defaultPlayerName = 'Oyuncu';
  static const String settings = 'Ayarlar';
  static const String ok = 'Tamam';

  // Sonuç ve Durumlar
  static const String won = 'Kazandın';
  static const String lost = 'Kaybettin';
  static const String wonExclamation = 'Kazandın!';
  static const String lostExclamation = 'Kaybettin!';
  static const String roundWonTitle = 'Turu kazandın!';
  static const String roundLostTitle = 'Turu kaybettin';
  static const String roundDrawTitle = 'Tur berabere';
  static const String roundWonExclamation = 'Turu kazandın!';
  static const String roundLostExclamation = 'Turu kaybettin!';
  static const String timeUp = 'Rakibin süresi doldu';
  static const String reasonOpponentTimeout = 'Rakibin süresi doldu';
  static const String reasonMyTimeout = 'Süren doldu';
  static const String reasonExhausted = 'Tüm cevaplar söylendi';
  static const String reasonRoundLimitReached = 'Tur sınırına ulaşıldı';
  static const String opponentLeftMatch = 'Rakip maçtan ayrıldı';
  static const String youLeftMatch = 'Maçı terk ettin';
  static const String coinSuffix = ' jeton';
  static const String scoreDash = ' – ';

  /// Kazanılan jeton miktarını biçimlendirir.
  /// Kazanılan miktar 0 ise "0 jeton", pozitif ise "+N jeton" döner.
  static String coinReward(int amount) =>
      amount <= 0 ? '0$coinSuffix' : '+$amount$coinSuffix';
  static String formatCoinReward(int amount) => coinReward(amount);

  // Maç Sonu Ödül Dökümü ve Sonraki Hedef
  static const String rewardBreakdownWin = 'Galibiyet';
  static const String rewardBreakdownLoss = 'Mağlubiyet';
  static const String rewardBreakdownFirstWin = 'Günün ilk galibiyeti';
  static const String rewardBreakdownStreak = 'Galibiyet serisi';
  static const String rewardBreakdownComeback = 'Geri dönüş';
  static String rewardBreakdownAmount(int amount) => '+$amount';
  static String rewardTempoReducedNote(int percent) =>
      'Günlük tam ödül doldu · ödüller %$percent';

  // Butonlar ve Eylemler
  static const String matchDetail = 'Maç Detayı';
  static const String cancel = 'Vazgeç';
  static const String appeal = 'İtiraz et';
  static const String homeAction = 'Ana Sayfa';

  // Rövanş (Rematch)
  static const String rematchAction = 'Rövanş';
  static String rematchWaiting(int n) => 'Rövanş bekleniyor · $n sn';
  static const String rematchStarting = 'Rövanş başlıyor...';
  static String rematchOfferedBy(String? name) {
    final sanitized = (name != null && name.trim().isNotEmpty) ? name.trim() : opponent;
    return '$sanitized rövanş istiyor!';
  }
  static String rematchAccept(int n) => 'Kabul Et ($n)';
  static const String rematchDecline = 'Reddet';
  static const String rematchDeclined = 'Rövanş reddedildi';
  static const String rematchExpired = 'Süre doldu';
  static const String rematchNoEnergy = 'Enerjin yetersiz';
  static const String rematchOpponentNoEnergy = 'Rakibin enerjisi yetersiz';
  static const String rematchUnavailable = 'Rakip şu an müsait değil';
  static const String rematchOffline = 'Rakip şu an online değil';
  static const String rematchRequestsDisabled = 'Rakip maç isteklerini kapatmış';

  // Ayarlar - Maç İstekleri
  static const String settingsSectionMatchRequests = 'Maç İstekleri';
  static const String settingsAllowMatchRequestsTitle = 'Maç isteklerine izin ver';
  static const String settingsAllowMatchRequestsSubtitle =
      'Kapalıyken oyuncular sana maç ve rövanş isteği gönderemez.';
  static const String settingsUpdateError = 'Ayar güncellenemedi';

  // Ayarlar - Ses ve Titreşim
  static const String settingsSectionAudioHaptics = 'Ses ve Titreşim';
  static const String settingsSoundEffectsTitle = 'Ses efektleri';
  static const String settingsSoundEffectsSubtitle =
      'Oyun içi eylemler ve bildirim sesleri';
  static const String settingsHapticsTitle = 'Titreşim';
  static const String settingsHapticsSubtitle =
      'Dokunuş ve oyun olaylarında titreşim';

  // Maç İsteği (Match Request)
  static String matchRequestTitleProfile(String name) =>
      '$name seninle maç yapmak istiyor';
  static String matchRequestTitleRematch(String name) =>
      '$name seninle rövanş istiyor';
  static const String matchRequestSubtitleFriendly = 'Dostluk maçı';
  static const String matchRequestSubtitleRanked = 'Dereceli maç · 1 enerji';
  static const String matchRequestAccept = 'Kabul Et';
  static const String matchRequestDecline = 'Reddet';
  static String matchRequestOutgoingChip(String name, int seconds) =>
      '$name yanıtı bekleniyor · $seconds sn';
  static const String matchRequestCancel = 'İptal';
  static const String matchRequestDeclinedToast = 'İstek reddedildi';
  static const String matchRequestExpiredToast = 'İstek yanıtsız kaldı';
  static const String matchRequestUnavailableToast = 'Oyuncu şu an müsait değil';
  static const String matchRequestOfflineToast = 'Oyuncu şu an online değil';
  static const String matchRequestDisabledToast =
      'Bu oyuncu maç isteklerini kapatmış';
  static const String matchRequestUnavailableForAcceptToast =
      'İstek artık geçerli değil';
  static String matchRequestCooldownToast(int seconds) =>
      'Tekrar istek göndermek için $seconds sn bekle';
  static const String matchRequestRateLimitedToast =
      'Çok fazla istek gönderdin, biraz bekle';
  static const String matchRequestInvalidToast = 'İstek gönderilemedi';
  static const String matchRequestOpponentNoEnergyToast =
      'Rakibin enerjisi yetersiz';
  static const String matchRequestConnectingToast =
      'Bağlantı kuruluyor, tekrar dene';
  static const String matchRequestAlreadyPendingToast =
      'Zaten bekleyen bir maç isteğin var';
  static const String matchRequestSendAction = 'Maç İsteği Gönder';
  static const String matchRequestWaitingAction = 'İstek Bekleniyor';

  // Eşleşme
  static const String searchingOpponent = 'Rakip aranıyor…';
  static const String opponentFound = 'Rakip bulundu!';
  static const String firstRoundCategory = '1. TUR KATEGORİSİ';
  static const String firstQuestionLabel = 'İlk soru';
  static const String nextQuestionLabel = 'Sıradaki soru';
  static const String vs = 'VS';
  static const String versusSemantic = 'Karşılaşma';
  static const String searchTipTitle = 'İPUCU';

  // Maç Öncesi İpucu Havuzu
  static const String matchTipBestOfThree =
      'Maçlar 3 turun en iyisidir; 2 tur kazanan maçı alır.';
  static String matchTipAnswerSeconds(int seconds) =>
      'Her cevap için $seconds saniyen var; süre bitmeden kelimeni yazmalısın.';
  static const String matchTipWrongDoesNotLose =
      'Yanlış cevap turu kaybettirmez; süren bitene kadar tekrar deneyebilirsin.';
  static const String matchTipNoRepeats =
      'Daha önce söylenmiş bir cevabı tekrar yazamazsın; rakibini iyi takip et!';
  static const String matchTipTurkishCharsOptional =
      'Türkçe karakter kullanmasan da olur, "turkiye" yazman yeterli.';
  static const String matchTipCaseInsensitive =
      'Büyük ya da küçük harf fark etmez; nasıl rahatsan öyle yaz.';
  static const String matchTipAliasesAccepted =
      'Bazı cevapların yaygın alternatif yazımları da kabul edilir.';
  static const String matchTipForfeit =
      'Maçı terk edersen rakibin maçı kazanır.';
  static const String matchTipReconnection =
      'Bağlantın koparsa 30 saniye içinde geri dönüp maça kaldığın yerden devam edebilirsin.';
  static String matchTipRankedCoins({int winCoins = 30, int lossCoins = 5}) =>
      'Sıralamalı maçlarda galibiyete +$winCoins, mağlubiyete +$lossCoins jeton kazanırsın.';
  static const String matchTipFriendlyNoCoins =
      'Arkadaş düellosu enerji harcamaz; jeton kazandırmaz ve sıralamaya sayılmaz.';
  static const String matchTipStoreFrames =
      'Kazandığın jetonlarla Mağaza\'dan avatar çerçeveleri alabilirsin.';
  static const String matchTipExhaustedDraw =
      'Sorudaki tüm cevaplar tükenirse tur berabere biter.';
  static const String matchTipTurnSwitch =
      'Cevaplar sırayla verilir; sen doğru bilince sıra rakibe geçer.';
  static const String matchTipPunctuationCleaned =
      'Noktalama işaretleri otomatik temizlenir, uğraşma.';
  static const String matchTipNearMiss =
      '"Çok yakın!" uyarısı alırsan harfleri kontrol et; doğru kelimeye çok az kalmış demektir.';
  static const String matchTipOpponentMistakesVisible =
      'Rakibinin hatalı denemelerini sen de görürsün.';
  static String matchTipRankedPowerup({int extraTimeSeconds = 5}) =>
      'Sıralamalı maçlarda jetonla Süre (+$extraTimeSeconds sn) veya Cevap Ver jokerini birer kez kullanabilirsin.';
  static const String matchTipLeaderboardReset =
      'Haftalık sıralama her pazartesi sıfırlanır.';
  static String matchTipEnergyCostAndRegen({
    int costPerMatch = 1,
    int regenMinutes = 20,
  }) =>
      'Sıralamalı maç $costPerMatch enerji harcar; enerjin her $regenMinutes dakikada bir yenilenir.';
  static const String matchTipRematchRules =
      'Maç bitince rakibine rövanş isteği gönderebilirsin. İstek 45 saniye geçerli; her maç için tek hakkın var.';
  static const String matchTipDisableMatchRequests =
      'Ayarlar\'dan maç ve rövanş isteklerini istediğin zaman kapatabilirsin.';
  static const String matchTipBlockUser =
      'Uygunsuz oyuncuları profilinden engelleyebilirsin; engellediklerinle eşleşmezsin.';
  static const String matchTipLeaderboardProfileMatchRequest =
      'Sıralamadaki bir oyuncunun profiline dokunarak istatistiklerine bakabilir, ona dostluk maçı isteği gönderebilirsin.';
  static const String matchTipLeaderboardPairWinCap =
      'Aynı rakibe karşı haftada en fazla 20 galibiyetin sıralamaya sayılır.';
  static const String matchTipDrawsAndRoundLimit =
      'Berabere biten turlar skora sayılmaz; bir maç en fazla 5 tur sürer.';

  /// Maç öncesi ipucu havuzundaki tüm metinlerin listesi.
  /// [answerSeconds] değeri MatchConfig'ten dinamik geçirilebilir.
  static List<String> getMatchTips({
    int answerSeconds = 20,
    int winCoins = 30,
    int lossCoins = 5,
    int extraTimeSeconds = 5,
    int energyCostPerMatch = 1,
    int energyRegenMinutes = 20,
  }) => [
        matchTipBestOfThree,
        matchTipAnswerSeconds(answerSeconds),
        matchTipWrongDoesNotLose,
        matchTipNoRepeats,
        matchTipTurkishCharsOptional,
        matchTipCaseInsensitive,
        matchTipAliasesAccepted,
        matchTipForfeit,
        matchTipReconnection,
        matchTipRankedCoins(winCoins: winCoins, lossCoins: lossCoins),
        matchTipFriendlyNoCoins,
        matchTipStoreFrames,
        matchTipExhaustedDraw,
        matchTipTurnSwitch,
        matchTipPunctuationCleaned,
        matchTipNearMiss,
        matchTipOpponentMistakesVisible,
        matchTipRankedPowerup(extraTimeSeconds: extraTimeSeconds),
        matchTipLeaderboardReset,
        matchTipEnergyCostAndRegen(
          costPerMatch: energyCostPerMatch,
          regenMinutes: energyRegenMinutes,
        ),
        matchTipRematchRules,
        matchTipDisableMatchRequests,
        matchTipBlockUser,
        matchTipLeaderboardProfileMatchRequest,
        matchTipLeaderboardPairWinCap,
        matchTipDrawsAndRoundLimit,
      ];

  // Maç İçi
  static const String you = 'Sen';
  static const String opponent = 'Rakip';

  /// Rakip adı boş veya salt boşluk gelirse güvenli yedek olarak [opponent] döner.
  static String safeOpponentName(String? opponentName) {
    final trimmed = opponentName?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return opponent;
    }
    return trimmed;
  }
  static const String inputPlaceholder = 'Cevabını yaz…';
  static const String questionMark = '?';

  // Geliştirme / Galeri / Debug / Soru Testi
  static const String componentGallery = 'Bileşen Galerisi';
  static const String firebaseUidPrefix = 'Firebase UID: ';
  static const String authErrorPrefix = 'Bağlantı hatası: ';
  static const String authSigningIn = 'Giriş yapılıyor…';
  static const String authNoUser = 'Giriş yapılmadı';
  static const String questionTest = 'Soru Testi';
  static const String questionTestTitle = 'Soru Test Sayfası';
  static const String newQuestion = 'Yeni Soru';
  static const String resultCorrect = 'Doğru!';
  static const String resultRepeated = 'Daha önce söylendi!';
  static const String resultWrong = 'Yanlış cevap!';
  static const String resultEmpty = 'Lütfen bir cevap yazın.';
  static const String resultExhausted = 'Tüm cevaplar bitti!';
  static const String remainingAnswersPrefix = 'Kalan cevap sayısı: ';
  static const String givenAnswers = 'Söylenen Cevaplar';
  static const String loadingQuestions = 'Sorular yükleniyor…';
  static const String noQuestionsFound = 'Soru bulunamadı.';
  static const String categoryPrefix = 'Kategori: ';
  static const String send = 'Gönder';

  // Maç Test Sayfası (Geçici)
  static const String matchTest = 'Maç Testi';
  static const String matchTestTitle = 'Maç Test Sayfası';
  static const String matchTestNotice =
      'Bu sayfa geçicidir, sonraki adımlarda gerçek ekranlarla değiştirilecek.';
  static const String roundPrefix = 'Tur ';
  static const String roundTemplate = 'Tur {n}';
  static String round(int n) => roundTemplate.replaceAll('{n}', '$n');
  static const String timeLeftPrefix = 'Kalan Süre: ';
  static const String secondsSuffix = ' sn';
  static const String turnPrefix = 'Sıra: ';
  static const String turnMy = 'Sende';
  static const String turnOpponent = 'Rakipte';
  static const String newMatch = 'Yeni Maç';
  static const String matchFinishedTitle = 'Maç Bitti!';
  static const String winnerPrefix = 'Kazanan: ';
  static const String eventLogTitle = 'Olay Günlüğü';
  static const String scorePrefix = 'Skor: ';
  static const String nearMissExclamation = 'Çok yakın!';
  static const String leaveMatch = 'Maçtan Çık';
  static const String leaveMatchConfirmTitle = 'Maçtan çıkmak istiyor musun?';
  static const String leaveMatchConfirmMessage =
      'Maçı terk edersen maçı kaybedeceksin. Devam etmek istiyor musun?';
  static const String leaveMatchConfirm = 'Çık ve Terk Et';
  static const String eventWrongAnswer = 'Yanlış cevap';
  static const String eventAlreadySaid = 'Daha önce söylendi';
  static const String eventForfeit = 'Maçı terk etti';
  static const String eventTimeout = 'Süre doldu';
  static const String eventExhausted = 'Cevaplar tükendi';

  // Maç Ekranı
  static const String matchScreen = 'Maç Ekranı';
  static const String leaveMatchPrompt = 'Maçtan çıkarsan maçı kaybedersin.';
  static const String exit = 'Çık';
  static const String turnOpponentHint = 'Sıra rakipte';
  static const String wrongAnswer = 'Yanlış cevap';
  static const String alreadySaid = 'Bu cevap zaten bulundu';
  static String alreadySaidWithAnswer(String answer) =>
      'Zaten bulundu: $answer';
  static const String nearMiss = 'Çok yakın!';
  static const String timeLeftLabel = 'Kalan süre';
  static const String roundEndedTitle = 'Tur bitti';
  static const String temporaryTodoNotice =
      'TODO: sonraki adımda gerçek ekranla değişecek';
  static const String close = 'Kapat';

  // Maç Detayı ve İtiraz
  static const String back = 'Geri';
  static const String draw = 'Berabere';
  static const String incomplete = 'Yarım kaldı';
  static const String noAttemptsInRound = 'Bu turda deneme yok';
  static const String defaultQuestionText = 'Soru';
  static const String objectionSent = 'Bildirildi';
  static const String objectionThanks = 'Teşekkürler, inceleyeceğiz';
  static const String shouldAcceptAction = 'Bu doğru sayılmalıydı';
  static const String typoInAnswerPrompt = 'Bu cevapta yazım hatası mı var?';
  static const String reportTypoAction = 'Bildir';
  static const String suggestionAction = 'Bir önerim var';
  static const String suggestionHint = 'Bu soru için önerdiğin cevap';
  static const String suggestionSubmit = 'Gönder';
  static const String suggestionEmptyError = 'Lütfen bir cevap yaz.';
  static const String suggestionTooLongError = 'En fazla 40 karakter yazabilirsin.';
  static const String suggestionInvalidError = 'Lütfen geçerli bir cevap yaz.';
  static const String suggestionProfanityError = 'Uygunsuz ifade içeremez.';
  static const String objectionAlreadySentError = 'Bu bildirim daha önce gönderildi.';
  static const String objectionDailyLimitError =
      'Günlük bildirim limitine ulaştın. Yarın tekrar deneyebilirsin.';
  static const String objectionNetworkError =
      'Gönderilemedi. Bağlantını kontrol edip tekrar dene.';
  static const String alreadySaidNotice = 'Bu cevap daha önce söylenmişti';
  static const String roundUpperPrefix = 'TUR ';
  static const String roundLabelWon = 'KAZANDIN';
  static const String roundLabelLost = 'KAYBETTİN';
  static const String roundLabelDraw = 'BERABERE';
  static const String roundLabelIncomplete = 'YARIM KALDI';
  static const String dotSeparator = ' · ';
  static String objectionPrompt(String text) =>
      '“$text” kabul edilmedi. Sence doğru muydu?';

  // Sunucu Bağlantı Testi (Debug)
  static const String serverTestButton = 'Sunucu Testi';
  static const String serverTestRunning = 'Sunucu test ediliyor…';
  static const String serverTestTitle = 'Sunucu Bağlantı Testi';
  static const String serverTestSuccessSummary = 'Tüm testler başarılı!';
  static const String serverTestFailedSummary = 'Bağlantı testi başarısız oldu';

  // Ağ Tanılama (Debug)
  static const String networkDiagnosticsButton = 'Ağ Tanılama';
  static const String networkDiagnosticsRunning = 'Ağ test ediliyor…';
  static const String networkDiagnosticsTitle = 'Ağ Tanılama Sonuçları';

  // Online Protokol Testi (Debug)
  static const String onlineTestButton = 'Online test';

  // Çevrimiçi Maç Bağlantı Durumu
  static const String connectionLostNotice =
      'Bağlantı koptu. Ana ekrana dönülüyor.';
  static const String connectionReconnecting =
      'Bağlantı koptu, yeniden bağlanılıyor…';
  static const String connectionRestored = 'Bağlandı';
  static const String matchReplacedNotice = 'Maçı başka bir cihazda açtın';
  static const String yourConnectionLost = 'Bağlantın koptu';
  static const String opponentConnectionLost = 'Rakibin bağlantısı koptu';
  static const String scoreBeforeDisconnectNote =
      'Skor, bağlantı kopmadan önceki duruma göredir.';

  // Global Ağ & Çevrimdışı Durumu (DESIGN.md 6b)
  static const String noInternetTitle = 'İnternet Bağlantısı Yok';
  static const String noInternetMessage =
      'KelimeVS oynamak için aktif bir internet bağlantısı gerekiyor. Lütfen bağlantını kontrol et.';
  static const String noInternetBanner =
      'İnternet bağlantısı kesildi. Yeniden bağlanılıyor…';
  static const String noInternetConnected = 'İnternet bağlantısı sağlandı';
  static const String retryConnection = 'Tekrar Dene';
  static const String noInternetActionError =
      'Bu işlem için internet bağlantısı gerekiyor.';

  // Profil ve Onboarding
  static const String welcomeTitle = 'Hoş Geldin!';
  static const String welcomePrompt = 'KelimeVS’de seni nasıl çağıralım?';
  static const String nicknameHint = 'Takma adın';
  static const String nicknameRuleHint =
      '3–16 karakter. Harf, rakam ve alt çizgi.';
  static const String continueAction = 'Devam';
  static const String profileTitle = 'Profil';
  static const String changeNickname = 'Adı Değiştir';
  static const String newNicknamePrompt = 'Yeni Takma Ad';
  static const String save = 'Kaydet';

  // Oyuncu İstatistikleri
  static const String statsTitle = 'İstatistikler';
  static const String statsPlayed = 'Oynanan Maç';
  static const String statsCorrectAnswers = 'Doğru Cevap';
  static const String statsWinRate = 'Kazanma';
  static const String statsNoData = '—';

  // Google Hesap Bağlama ve Çıkış
  static const String linkGoogle = 'Google ile Bağla';
  static const String signInWithGoogle = 'Google ile Giriş Yap';
  static const String continueAsGuest = 'Misafir Olarak Devam Et';
  static const String authServiceError =
      'Giriş servisine ulaşılamadı. Lütfen tekrar dene.';
  static const String serverProfileLoadError =
      'Sunucu profili yüklenemedi. Lütfen tekrar dene.';
  static const String googleLinkedNoProfileNotice =
      'Bu Google hesabında henüz KelimeVS hesabı yok. Bir takma ad seç, hesabın bu Google hesabına bağlı olarak oluşturulsun.';
  static const String linkedAccount = 'Bağlı Hesap';
  static const String switchAccount = 'Hesabı değiştir';
  static const String switchAccountDialogTitle = 'Hesabı değiştir';
  static const String switchAccountDialogMessage =
      'Mevcut Google oturumun kapatılacak ve giriş ekranına döneceksin. Devam etmek istiyor musun?';
  static const String exitWithoutNicknameDialogTitle = 'Giriş ekranına dön';
  static const String exitWithoutNicknameDialogMessage =
      'Takma ad belirlemeden çıkmak istiyor musun? Giriş ekranına döneceksin.';
  static const String signOut = 'Çıkış Yap';
  static const String linkConflictDialogTitle = 'Farklı Bir Hesap Bulundu';
  static const String linkConflictDialogMessage =
      'Bu Google hesabı daha önce başka bir hesaba bağlanmış. Bu Google hesabına geçersen şu anki misafir ilerlemen (jetonlar, çerçeveler, istatistikler ve maç geçmişi) yeni hesaba taşınmaz ve kaybolur. Devam edilsin mi?';
  static const String nicknameReservedError =
      'Bu takma ad sistem tarafından ayrılmıştır, lütfen başka bir ad seçin.';
  static const String nicknameBlockedError = 'Bu takma ad kullanılamaz';
  static const String nicknameGuestPatternError =
      'Bu takma ad kalıbı (M-####) misafir oyuncular için ayrılmıştır.';
  static const String guestNicknameInfo =
      'Misafir hesabın otomatik bir ad kullanır. Google ile giriş yaparak kendi adını seçebilirsin.';
  static const String guestNicknameLocked =
      'Misafir hesaplar takma ad değiştiremez.';
  static const String nicknameCooldownError =
      'Takma adını 24 saat içinde en fazla 2 kez değiştirebilirsin.';
  static const String profileLoadErrorTitle = 'Profil yüklenemedi';
  static const String profileLoadErrorMessage =
      'Profil bilgilerin alınamadı. Lütfen internet bağlantını kontrol edip tekrar dene.';
  static const String signOutDialogTitle = 'Çıkış Yap';
  static const String signOutDialogMessage =
      'Hesabından çıkmak istediğinden emin misin?\nÇıkış yaptığında bu cihazdaki yerel maç geçmişin sıfırlanır. Google hesabınla tekrar giriş yaparak ilerlemeni sürdürebilirsin.';
  static const String networkError =
      'İnternet bağlantını kontrol edip tekrar dene.';
  static const String authGenericError =
      'İşlem gerçekleştirilemedi. Lütfen tekrar dene.';

  // Haftalık Liderlik Tablosu
  static const String leaderboardTitle = 'Haftalık Sıralama';
  static const String leaderboard = 'Sıralama';
  static const String emptyLeaderboard = 'Bu hafta henüz maç yok';
  static const String emptyLeaderboardSubtitle =
      'Hızlı Maç oynayarak haftanın ilk galibiyetini sen al!';
  static const String winsSuffix = ' galibiyet';
  static const String yourRankLabel = 'Senin Sıran';
  static String yourRank(int rank, int wins) =>
      'Senin sıran: #$rank ($wins$winsSuffix)';
  static const String notRankedYet = 'Sıralamada değilsin';
  static const String remainingTimePrefix = 'Kalan süre: ';
  static const String leaderboardLoading = 'Sıralama yükleniyor…';
  static const String leaderboardError = 'Sıralama yüklenemedi';
  static const String retry = 'Tekrar Dene';
  static const String daysUnit = 'g';
  static const String hoursUnit = 's';
  static const String minutesUnit = 'd';
  static const String timeExpired = 'Süre doldu';

  // Hesap Silme
  static const String deleteAccount = 'Hesabı Sil';
  static const String deleteAccountDialogTitle = 'Hesabı Sil';
  static const String deleteAccountDialogMessage =
      'Hesabını ve tüm verilerini kalıcı olarak silmek istediğinden emin misin?\nBu işlem geri alınamaz; takma adın, istatistiklerin, jetonların ve maç geçmişin tamamen silinecektir.';
  static const String deleteAccountConfirm = 'Evet, Hesabı Sil';
  static const String deleteAccountInProgress = 'Hesap siliniyor…';
  static const String deleteAccountSuccess = 'Hesabın başarıyla silindi.';
  static const String deleteAccountNetworkError =
      'Hesap silinirken bir bağlantı hatası oluştu. Lütfen internetini kontrol edip tekrar dene.';
  static const String accountDeletedNotice =
      'Hesabın silindiği için oturumun sonlandırıldı.';
  static const String accountDeleted = 'Hesap silinmiş';
  static const String deleteAccountGoogleReauthNote =
      'Güvenlik için Google hesabını bir kez daha seçmen istenecek.';
  static const String reauthWrongAccountError =
      'Lütfen uygulamaya bağlı Google hesabını seç.';

  // Oyuncu Engelleme ve İstemci Rapor Katmanı
  static const String blockAction = 'Engelle';
  static const String blockedStatus = 'Engellendi';
  static const String reportAlreadyReported =
      'Bu maç için zaten bildirim yaptın.';
  static const String reportDailyLimit = 'Günlük bildirim sınırına ulaştın.';
  static const String reportMatchExpired =
      'Maç süresi dolduğu için bildirim yapılamadı.';
  static const String reportGenericError =
      'Bildirim gönderilemedi. Lütfen internetini kontrol et.';

  static const String blockDialogTitle = 'Oyuncuyu Engelle';
  static String blockDialogMessage([String? nickname]) {
    final trimmed = nickname?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return 'Bu oyuncuyu engellemek istediğinden emin misin?\nBir daha bu oyuncuyla eşleştirilmeyeceksin.';
    }
    return '$trimmed adlı oyuncuyu engellemek istediğinden emin misin?\nBir daha bu oyuncuyla eşleştirilmeyeceksin.';
  }
  static const String blockConfirm = 'Engelle';
  static String blockSuccess([String? nickname]) {
    final trimmed = nickname?.trim();
    if (trimmed == null || trimmed.isEmpty) {
      return 'Oyuncu engellendi.';
    }
    return '$trimmed engellendi.';
  }
  static const String blockLimitReached =
      'En fazla 100 oyuncu engelleyebilirsin.';
  static const String blockMatchExpired =
      'Maç süresi dolduğu için engelleme yapılamadı.';
  static const String blockGenericError =
      'Engelleme işlemi gerçekleştirilemedi.';

  // Engellenen Oyuncular Ekranı (Profil)
  static const String blockedUsersTitle = 'Engellenenler';
  static const String blockedUsersTileTitle = 'Engellenen Oyuncular';
  static const String blockedUsersTileSubtitle =
      'Engellediğin oyuncularla eşleşmezsin';
  static const String emptyBlockedUsers = 'Henüz engellenen oyuncu yok';
  static const String emptyBlockedUsersSubtitle =
      'Oyuncunun profilinden uygunsuz oyuncuları engelleyebilirsin.';
  static const String unblockAction = 'Kaldır';
  static const String unblockSuccess = 'Engel kaldırıldı.';
  static const String unblockGenericError =
      'Engel kaldırılırken bir hata oluştu.';
  static const String blockedUsersLoading = 'Engellenenler yükleniyor…';
  static const String blockedUsersError = 'Engellenenler yüklenemedi';

  // Herkese Açık Oyuncu Profili
  static const String publicProfileTitle = 'Profil';
  static const String profileNotFound = 'Profil bulunamadı.';
  static const String profileDeleted = 'Bu hesap silinmiş.';
  static const String profileAlreadyReported = 'Bu oyuncuyu zaten bildirdin.';
  static const String profileDailyReportLimit =
      'Günlük bildirim sınırına ulaştın.';
  static const String profileBlockLimit =
      'En fazla 100 oyuncu engelleyebilirsin.';
  static const String profileConnectionError =
      'Bağlantı hatası oluştu. Lütfen internetini kontrol et.';
  static const String profileBlockedSuccess = 'Oyuncu engellendi.';
  static const String profileUnblockedSuccess = 'Engel kaldırıldı.';
  static const String profileCannotBlockSelf = 'Kendini engelleyemezsin.';
  static const String profileCannotReportSelf = 'Kendini bildiremezsin.';
  static const String profileGenericError =
      'Bir hata oluştu. Lütfen tekrar dene.';
  static const String statsWon = 'Galibiyet';
  static const String profileBlockedBanner =
      'ENGELLENDİ · Seninle eşleşmeyecek';
  static const String profileDeletedTitle = 'Bu oyuncu hesabını silmiş';
  static const String profileDeletedMessage =
      'Bu oyuncunun profiline artık ulaşılamıyor.';
  static const String backAction = 'Geri Dön';
  static String openProfileSemantic(String name) => '$name profilini aç';
  static const String openOwnProfileSemantic = 'Kendi profilini aç';

  // Arkadaşla Düello
  static const String friendDuel = 'Arkadaşla Düello';
  static const String duelStarting = 'Düello başlıyor!';
  static const String friendDuelSubtitle =
      'Kendi odanı kur veya arkadaşının koduna katıl';
  static const String createRoom = 'Oda Kur';
  static const String createRoomSubtitle =
      'Bir davet kodu oluştur ve arkadaşına gönder';
  static const String joinRoom = 'Koda Katıl';
  static const String joinRoomSubtitle =
      'Arkadaşının paylaştığı 6 haneli kodu gir';
  static const String yourInviteCode = 'DAVET KODUN';
  static const String copyCode = 'Kodu Kopyala';
  static const String codeCopied = 'Davet kodu panoya kopyalandı!';
  static const String shareCode = 'Kodu Paylaş';
  static const String pasteCode = 'Yapıştır';
  static const String waitingForOpponent = 'Arkadaşının katılması bekleniyor…';
  static const String codeValidity = 'Kalan süre:';
  static const String cancelRoom = 'Odayı Kapat';
  static const String roomExpiredTitle = 'Süre Doldu';
  static const String roomExpiredMessage =
      'Odanın 5 dakikalık süresi doldu. Dilersen yeni bir oda kurabilirsin.';
  static const String enterInviteCode = 'Davet Kodunu Gir';
  static const String enterInviteCodeDescription =
      'Arkadaşının seninle paylaştığı 6 haneli davet kodunu gir:';
  static const String joinMatch = 'Maça Katıl';
  static const String joiningRoom = 'Odaya bağlanılıyor…';
  static const String creatingRoom = 'Oda kuruluyor…';
  static const String roomNotFound = 'Bu oda bulunamadı veya süresi dolmuş.';
  static const String roomFull = 'Bu odaya zaten başka bir oyuncu katılmış.';
  static const String cannotJoinOwnRoom =
      'Kendi oluşturduğun odaya katılamazsın.';
  static const String friendRoomUnavailable = 'Bu odaya şu anda katılınamıyor.';
  static const String friendRoomRateLimited =
      'Çok fazla hatalı deneme yaptın. Lütfen biraz bekleyip tekrar dene.';
  static const String friendRoomLobbyBusy =
      'Lobi şu anda yoğun. Lütfen birkaç dakika sonra tekrar dene.';
  static const String friendMatchNote = 'Arkadaş maçı';

  // Güçlendiriciler (Power-ups)
  static const String powerups = 'Jokerler';
  static const String extraTimePowerup = 'Süre';
  static const String extraTimeUsed = 'Kullanıldı';
  static const String extraTimeAdded = '+5 sn eklendi!';
  static const String opponentUsedExtraTime = 'Rakip +5 sn ek süre kullandı';
  static String opponentUsedExtraTimeSec(int seconds) =>
      'Rakip +$seconds sn ek süre kullandı';
  static String notEnoughCoinsForExtraTime(int cost) =>
      'Yetersiz jeton ($cost gerekli)';
  static const String extraTimeAlreadyUsed =
      'Bu maçta ek süre hakkını zaten kullandın.';
  static const String notYourTurnPowerup =
      'Ek süre sadece kendi sıranda kullanılabilir.';
  static const String powerupGenericError =
      'Joker şu anda kullanılamıyor.';
  static const String powerupTemporaryError =
      'Şu anda kullanılamıyor, tekrar dene.';

  // Cevap Ver (give_answer) Güçlendiricisi
  static const String giveAnswerPowerup = 'Cevap Ver';
  static const String giveAnswerUsed = 'Kullanıldı';
  static String notEnoughCoinsForGiveAnswer(int cost) =>
      'Yetersiz jeton ($cost gerekli)';
  static const String notYourTurnGiveAnswer =
      'Cevap Ver sadece kendi sıranda kullanılabilir.';
  static const String noAnswersLeft =
      'Bu soru için kullanılabilecek cevap kalmadı.';
  static const String giveAnswerGenericError =
      'Cevap Ver şu an kullanılamıyor.';
  static const String giveAnswerAlreadyUsed =
      'Bu maçta Cevap Ver hakkını zaten kullandın.';

  // İleride Play Store linki açıldığında buraya URL yazılacak:
  static const String storeShareUrl = '';

  static String friendDuelShareText(String code) {
    if (storeShareUrl.isEmpty) {
      return 'KelimeVS\'de benimle kelime düellosuna var mısın? Davet kodum: $code\nKelimeVS uygulamasını aç, "Koda Katıl" seçeneğiyle hemen maça başla!';
    }
    return 'KelimeVS\'de benimle kelime düellosuna var mısın? Davet kodum: $code\nOyunu indir ve hemen başla: $storeShareUrl';
  }

  // Mağaza & Avatar Çerçeveleri
  static const String storeTitle = 'Mağaza';
  static const String storeLoadError = 'Mağaza yüklenemedi';
  static const String avatarFramesSection = 'AVATAR ÇERÇEVELERİ';
  static const String equipAction = 'Kuşan';
  static const String equippedStatus = 'Kuşanıldı';
  static const String buyAction = 'Satın Al';
  static const String cancelAction = 'Vazgeç';
  static const String insufficientCoins = 'Yetersiz jeton';
  static const String framePurchasedSuccess = 'Çerçeve satın alındı';
  static const String frameEquippedSuccess = 'Çerçeve kuşandı';
  static const String alreadyOwnedError = 'Bu çerçeveye zaten sahipsin.';
  static const String itemNotOwnedError = 'Bu çerçeveye henüz sahip değilsin.';
  static const String alreadyInCollection = 'Koleksiyonunda Mevcut';
  static const String storeInvalidFrameError = 'Geçersiz çerçeve seçildi.';
  static const String storeServerError =
      'Sunucu hatası oluştu, lütfen daha sonra tekrar dene.';
  static const String storeNetworkError =
      'Bağlantı hatası. Lütfen internetini kontrol et.';
  static const String storeGenericError =
      'İşlem gerçekleştirilemedi, lütfen tekrar dene.';
  static const String storeUnsupportedClientVersion =
      'Bu çerçeveyi almak için uygulamayı güncelleyin';

  // Çerçeve adları
  static const String frameClassic = 'Klasik';
  static const String frameMint = 'Nane';
  static const String frameSunset = 'Gün Batımı';
  static const String frameOcean = 'Okyanus';
  static const String frameGold = 'Altın';
  static const String frameNeon = 'Neon';
  static const String frameRainbow = 'Gökkuşağı';
  static const String frameDiamond = 'Elmas';
  static const String frameVine = 'Sarmaşık';
  static const String frameSilverEngraved = 'Gümüş Oyma';
  static const String frameBronzeEngraved = 'Bronz Oyma';
  static const String frameGoldLeaf = 'Altın Yaprak';
  static const String frameEmerald = 'Zümrüt';
  static const String frameSakura = 'Kiraz Çiçeği';
  static const String frameIce = 'Buz';
  static const String frameGear = 'Dişli';
  static const String frameNazar = 'Nazar Boncuğu';
  static const String frameWood = 'Ahşap';
  static const String frameRope = 'Denizci Halatı';
  static const String frameCarbon = 'Karbon';
  static const String frameIznik = 'İznik Çini';
  static const String frameAmethyst = 'Ametist';
  static const String frameCelestial = 'Gece';
  static const String frameFlame = 'Alev';
  static const String frameCyber = 'Siber';
  static const String frameLaurel = 'Şampiyon Defnesi';

  static String frameMigrationNotice(int refundedCoins) =>
      'Eski çerçeveler kaldırıldı, $refundedCoins jeton hesabına iade edildi.';

  static String frameDisplayName(String frameId) {
    switch (frameId.toLowerCase()) {
      case 'mint':
        return frameMint;
      case 'sunset':
        return frameSunset;
      case 'ocean':
        return frameOcean;
      case 'gold':
        return frameGold;
      case 'neon':
        return frameNeon;
      case 'rainbow':
        return frameRainbow;
      case 'diamond':
        return frameDiamond;
      case 'vine':
        return frameVine;
      case 'silver_engraved':
        return frameSilverEngraved;
      case 'bronze_engraved':
        return frameBronzeEngraved;
      case 'gold_leaf':
        return frameGoldLeaf;
      case 'emerald':
        return frameEmerald;
      case 'sakura':
        return frameSakura;
      case 'ice':
        return frameIce;
      case 'gear':
        return frameGear;
      case 'nazar':
        return frameNazar;
      case 'wood':
        return frameWood;
      case 'rope':
        return frameRope;
      case 'carbon':
        return frameCarbon;
      case 'iznik':
        return frameIznik;
      case 'amethyst':
        return frameAmethyst;
      case 'celestial':
        return frameCelestial;
      case 'flame':
        return frameFlame;
      case 'cyber':
        return frameCyber;
      case 'laurel':
        return frameLaurel;
      case 'classic':
      default:
        return frameClassic;
    }
  }

  static String avatarSemantics({String? name, String? frameId}) {
    final frameName = frameDisplayName(frameId ?? 'classic');
    if (name != null && name.trim().isNotEmpty) {
      return '$name, $frameName çerçeveli avatar';
    }
    return '$frameName çerçeveli avatar';
  }

  // Avatar Seçici & Google Profil Fotoğrafı
  static const String avatarPickerTitle = 'Avatarını seç';
  static const String changeAvatarSemantics = 'Avatarını değiştir';
  static const String avatarUpdateError = 'Avatar değiştirilemedi, tekrar dene';
  static String avatarOptionSemantics(String avatarId) => 'Avatar $avatarId';

  static const String useGooglePhotoLabel = 'Google fotoğrafımı kullan';
  static const String photoBlockedNotice = 'Profil fotoğrafın şu an gizli.';
  static const String photoSettingError =
      'Fotoğraf ayarı güncellenemedi, tekrar dene';
  static const String photoNoticeTitle = 'Profil fotoğrafın';
  static const String photoNoticeBody =
      'Google profil fotoğrafın diğer oyunculara görünür. İstersen buradan kapatıp hazır bir avatar kullanabilirsin.';
  static const String photoNoticeGotIt = 'Anladım';
  static const String photoNoticeDisable = 'Kapat';

  static const String reportUserAction = 'Oyuncuyu bildir';
  static const String reportDialogTitle = 'Oyuncuyu Bildir';
  static const String reportReasonInappropriateNickname = 'Uygunsuz takma ad';
  static const String reportReasonCheating = 'Hile / kural ihlali';
  static const String reportReasonProfilePhoto = 'Uygunsuz profil fotoğrafı';
  static const String reportReasonOther = 'Diğer';
  static const String reportOtherDialogTitle = 'Ne oldu?';
  static const String reportOtherDetailsHint = 'Sorunu kısaca anlat';
  static const String reportOtherInvalidDetails =
      'Açıklama en fazla 300 karakter olabilir.';
  static String reportOtherCounter(int current, int max) => '$current/$max';
  static const String reportSuccess = 'Bildirimin alındı.';

  // Mağaza Sekmeleri & Enerji Sistemi (DESIGN.md 9a & 9b)
  static const String tabCoins = 'Jeton';
  static const String tabEnergy = 'Enerji';
  static const String tabFrames = 'Çerçeve';

  static const String coinsTabTitle = 'Jeton paketleri çok yakında';
  static const String coinsTabDescription =
      'Gerçek parayla jeton satın alma ve özel teklifler yakında burada olacak!';

  static const String energyTitle = 'Enerji';
  static const String energyFull = 'Tüm enerjin doldu';
  static const String energyFullButton = 'Enerjin dolu';
  static const String nextEnergyPrefix = 'Sonraki enerji: ';
  static const String energyPackOneTitle = '+1 Enerji';
  static const String energyPackOneDesc = 'Hemen 1 enerji doldur';
  static const String energyPackFullTitle = 'Tam Doldur';
  static String energyPackFullDesc(int addAmount) =>
      'Eksik enerjini tamamla (+$addAmount)';
  static const String energyPackRemainingCapTitle = 'Kalan Hakkını Doldur';
  static String energyPackRemainingCapDesc(int addAmount) =>
      'Bugünkü hakkınla +$addAmount enerji';
  static const String energyPackPurchased =
      'Enerji paketi başarıyla satın alındı!';
  static const String energyAlreadyFull = 'Enerjin zaten dolu';
  static String energyBuyPackAction(int cost) => '1 Enerji  ·  $cost Jeton';
  static String energyBuyOneOption(int cost) => '+1 Enerji · $cost Jeton';
  static String energyCompleteOption(int addAmount, int cost) =>
      'Enerjiyi tamamla (+$addAmount) · $cost Jeton';
  static const String energyDailyPurchaseLimitReached = 'Bugünkü hakkın doldu';
  static const String energyInsufficientCoinsShort = 'Yeterli jetonun yok';
  static String energyPillSemantics(int current, int max) => current > max
      ? '$current / $max Enerji (${current - max} bonus enerji)'
      : '$current / $max Enerji';
  static String energyOverflowBonusLabel(int bonus) => '+$bonus bonus enerji';
  static const String energyAdUnavailableLimit = 'Bugünkü reklam hakkın doldu';
  static const String energyAdUnavailableOffline =
      'Reklam için internet bağlantısı gerekiyor';
  static const String energyDisabled = 'Enerji sistemi şu anda aktif değil';

  static const String energyDepletedTitle = 'Enerjin dinleniyor';

  // Ayarlar Ekranı
  static const String settingsTitle = 'Ayarlar';
  static const String settingsSectionLegal = 'Yasal';
  static const String settingsSectionSupport = 'Destek';
  static const String settingsSectionDeveloper = 'Geliştirici';
  static const String privacyPolicy = 'Aydınlatma Metni ve Gizlilik Politikası';
  static const String termsOfUse = 'Kullanım Koşulları';
  static const String adPreferenceTitle = 'Reklam Tercihi';
  static const String adPreferencePersonalized = 'Kişiselleştirilmiş';
  static const String adPreferenceNonPersonalized = 'Kişiselleştirilmemiş';
  static const String adPreferenceUnset = 'Seçilmedi';
  static const String adPreferenceUpdated = 'Reklam tercihin güncellendi.';
  static const String adPreferenceDialogTitle = 'Reklam Tercihi';
  static const String adPreferenceDialogDescription =
      'Tercihini istediğin zaman değiştirebilirsin. Reklamlar her iki seçenekte de gösterilmeye devam eder.';
  static const String welcomeLegalLinksSeparator = ' · ';
  static const String thirdPartyLicenses = 'Üçüncü Taraf Lisansları';
  static const String adPrivacyOptions = 'Reklam Gizliliği Seçenekleri';

  // İlk Açılış Yasal Onay ve Reklam Tercihi Ekranları
  static const String legalConsentTitle = 'Başlamadan Önce';
  static const String legalConsentInfo =
      'KelimeVS, oyun deneyimini sunmak ve hesabını yönetmek için temel verilerini işler. Ayrıntılar için Aydınlatma Metni\'ni inceleyebilirsin.';
  static const String legalConsentPrivacyLink =
      'Aydınlatma Metni ve Gizlilik Politikası';
  static const String legalConsentTermsPrefix = '';
  static const String legalConsentTermsLink = 'Kullanım Koşulları';
  static const String legalConsentTermsAndAgeSuffix =
      "'nı okudum, kabul ediyorum ve 13 yaşını doldurdum.";
  static const String legalConsentPersonalizedAdsLabel =
      'İlgi alanlarıma uygun kişiselleştirilmiş reklamlar gösterilsin.';
  static const String legalConsentPersonalizedAdsHint =
      'İsteğe bağlı · Ayarlar\'dan her zaman değiştirebilirsin.';
  static const String legalConsentContinue = 'Devam Et';
  static const String adConsentTitle = 'Reklam Tercihin';
  static const String adConsentInfo =
      'KelimeVS ücretsiz kalabilmek için reklam gösterir. Reklam kimliği, ilgi alanlarına daha uygun reklamlar sunmak için kullanılabilir. Tercihini Ayarlar üzerinden her zaman değiştirebilirsin.';
  static const String adConsentAllowPersonalized =
      'Kişiselleştirilmiş reklamlara izin ver';
  static const String adConsentContinueNonPersonalized =
      'Kişiselleştirilmemiş reklamlarla devam et';
  static String adWatchForEnergy(int amount) => 'Reklam İzle +$amount Enerji';
  static String adWatchForCoins(int amount) => 'Reklam İzle +$amount Jeton';
  static String adWallEnergyButton(int amount) => 'Reklamla +$amount enerji';
  static String adStoreCoinsButton(int amount) => '+$amount jeton';
  static String adRemainingToday(int remaining, int cap) =>
      'Bugün $remaining/$cap';
  static String adWinDoubleButton(int amount) =>
      'Ödülü ikiye katla +$amount';
  static String adWinDoubleClaimed(int amount) => 'Eklendi · +$amount';
  static const String adStoreCoinsDailyLimitDone = 'Bugünkü ödül doldu';
  static const String adRewardCoinsLimitToast =
      'Bugünkü ücretsiz jeton hakkın doldu. Yarın tekrar gel!';
  static const String adRewardEnergyLimitToast =
      'Bugünkü ücretsiz enerji hakkın doldu. Yarın tekrar gel!';
  static const String adRewardLoading = 'Reklam yükleniyor...';
  static const String adRewardVerifying = 'Doğrulanıyor...';
  static const String adRewardVerifyingPendingInfo =
      'Ödülün doğrulanınca eklenecek';
  static String adRewardCooldown(int seconds) => 'Bekle: $seconds sn';
  static const String adRewardNotReady =
      'Reklam şu an hazır değil, lütfen biraz sonra tekrar dene.';
  static const String adRewardDismissed =
      'Ödül için reklamı sonuna kadar izlemelisin.';
  static String adRewardEnergyGranted(int amount) => '+$amount enerji eklendi!';
  static String adRewardCoinsGranted(int amount) => '+$amount jeton eklendi!';
  static String adRewardTooSoon(int seconds) =>
      'Yeni reklam için $seconds sn bekle.';
  static const String adRewardDailyLimitError =
      'Bugünkü reklam ödülü sınırına ulaştın.';
  static const String adRewardEnergyFullError = 'Enerjin zaten dolu.';
  static const String adRewardDisabledError =
      'Ödüllü reklamlar şu anda aktif değil.';
  static const String adRewardAlreadyClaimedError = 'Bu ödül zaten alındı.';
  static const String adRewardTokenExpiredError =
      'Reklam süresi doldu, tekrar deneyebilirsin.';
  static const String adRewardMatchWindowExpiredError =
      'Bu maç için süre doldu.';
  static const String adRewardMatchNotEligibleError =
      'Bu maç için ödül uygun değil.';
  static const String adRewardGenericError =
      'Ödül doğrulanamadı, lütfen tekrar dene.';
  static const String licensesTitle = 'Lisanslar';
  static String licenseCount(int count) => '$count lisans';
  static const String noLicensesFound = 'Lisans bulunamadı.';
  static const String contactSupport = 'İletişim ve Destek';
  static const String devComponentGallery = 'Bileşen Galerisi (Geliştirici)';
  static const String linkOpenError =
      'Bağlantı açılamadı. Lütfen tekrar deneyin.';
  static String appVersionFooter(String version, String build) =>
      'KelimeVS v$version ($build)';
  static const String companyName = 'RieStudio';
  static const String copyrightPrefix = '© 2026 ';
  static const String copyright = '© 2026 RieStudio';

  // Genel
  static const String more = 'Daha fazla';

  // Başarım Rozetleri
  static String achievementBadgeSemantic(String title, int count) =>
      count >= 2 ? '$title, $count kez kazanıldı' : title;
  static String achievementFirstUnlocked(String formattedDate) =>
      'İlk açılış: $formattedDate';
  static String achievementRepeatCount(int count) =>
      'x$count kez kazanıldı';

  // Günlük Giriş Takvimi
  static const String dailyCalendarTitle = 'Günlük Ödül';
  static String dailyCalendarCellDay(int day) => 'Gün $day';
  static const String dailyCalendarDay7Label = 'Gün 7 · Büyük ödül';
  static const String dailyCalendarTodayBadge = 'BUGÜN';
  static const String dailyCalendarNote =
      'Bir gün kaçırsan da kaldığın yerden devam edersin.';
  static const String dailyCalendarInfoSemantic = 'Bilgi';
  static const String dailyCalendarClaimButton = 'Ödülü Al';
  static const String dailyCalendarClaimedButton = 'Harika!';
  static const String dailyCalendarTomorrowPrefix = 'Yarın:';
  static const String dailyCalendarNetworkError =
      'Bağlantı hatası. Tekrar dene.';
  static const String dailyCalendarCloseSemantic = 'Kapat';
  static const String dailyCalendarStateClaimed = 'alındı';
  static const String dailyCalendarStateToday = 'bugün';
  static const String dailyCalendarStateUpcoming = 'gelecek';
  static String dailyCalendarCellSemantic({
    required int day,
    required int coins,
    required int energy,
    required String stateLabel,
  }) {
    final energyPart = energy > 0 ? ', $energy enerji' : '';
    return 'Gün $day, $coins jeton$energyPart, $stateLabel';
  }

  // Arkadaşlık Sistemi Hata ve Durum Mesajları
  static const String friendsGuestUnavailableError =
      'Arkadaş eklemek için Google ile giriş yapmalısın.';
  static const String friendsInvalidCodeError =
      'Geçersiz arkadaş kodu. Lütfen kontrol edip tekrar dene.';
  static const String friendsCodeNotFoundError =
      'Bu arkadaş koduna sahip bir oyuncu bulunamadı.';
  static const String friendsCodeRateLimitedError =
      'Çok fazla kod denemesi yaptın. Lütfen biraz bekle.';
  static const String friendsCannotAddSelfError =
      'Kendine arkadaşlık isteği gönderemezsin.';
  static const String friendsRequestUnavailableError =
      'Bu kullanıcıya şu an istek gönderilemiyor.';
  static const String friendsAlreadyFriendsError =
      'Bu oyuncu zaten arkadaş listende.';
  static const String friendsRequestPendingError =
      'Bu oyuncuya zaten bekleyen bir isteğin var.';
  static const String friendsRequestCooldownError =
      'Bu oyuncuya tekrar istek göndermeden önce biraz beklemelisin.';
  static const String friendsRequestRateLimitedError =
      'Günlük arkadaşlık isteği sınırına ulaştın.';
  static const String friendsOutgoingLimitError =
      'Bekleyen giden istek sınırına ulaştın.';
  static const String friendsIncomingLimitError =
      'Bu oyuncunun bekleyen istek kutusu şu an dolu.';
  static const String friendsLimitReachedError =
      'Arkadaş listesi sınırına ulaşıldı.';
  static const String friendsRequestNotFoundError =
      'Arkadaşlık isteği bulunamadı veya artık geçerli değil.';
  static const String friendsServiceUnavailableError =
      'Arkadaşlık hizmeti şu an kullanılamıyor. Lütfen tekrar dene.';
  static const String friendsNetworkError =
      'Bağlantı kurulamadı. İnternetini kontrol edip tekrar dene.';
  static const String friendsTimeoutError =
      'İstek zaman aşımına uğradı. Lütfen tekrar dene.';
  static const String friendsUnauthorizedError =
      'Oturumun doğrulanamadı. Lütfen tekrar giriş yap.';
  static const String friendsGenericError =
      'İşlem tamamlanamadı. Lütfen tekrar dene.';

  // Oda Daveti Hata Mesajları
  static const String roomInviteNotFriendsError =
      'Sadece arkadaşlarına oda daveti gönderebilirsin.';
  static const String roomInviteFriendOfflineError =
      'Arkadaşın şu an çevrimdışı.';
  static const String roomInviteFriendBusyError =
      'Arkadaşın şu an başka bir maçta.';
  static const String roomInviteRoomNotActiveError =
      'Oda artık açık değil.';
  static const String roomInviteRateLimitedError =
      'Çok sık davet gönderdin. Lütfen biraz bekle.';
  static const String roomInviteUnavailableError =
      'Bu oyuncuya şu an davet gönderilemiyor.';
  static const String roomInviteDisconnectedError =
      'Bağlantı yok. İnternetini kontrol edip tekrar dene.';
  static const String roomInviteTimeoutError =
      'Davet yanıtı alınamadı. Lütfen tekrar dene.';

  // Arkadaşınla Oyna ve Arkadaş Ekle Ekranları
  static const String friendsAddButtonSemantic = 'Arkadaş ekle';
  static const String friendsCreateRoomDescription =
      'Bir davet kodu oluştur ve arkadaşına gönder';
  static const String friendsJoinRoomDescription =
      'Arkadaşının paylaştığı 6 haneli kodu gir';
  static const String friendsJoinAction = 'Katıl';
  static const String friendsCodeInputHint = 'Kodu gir';
  static const String friendsRequestsSectionTitle = 'İstekler';
  static const String friendsAddedYouSubtitle = 'seni ekledi';
  static const String friendsAcceptAction = 'Kabul';
  static const String friendsDeclineSemantic = 'Reddet';
  static const String friendsListSectionTitle = 'Arkadaşlar';
  static const String friendsInviteAction = 'Davet et';
  static const String friendsInviteSentToast = 'Davet gönderildi';
  static const String friendsGuestCardMessage =
      'Arkadaş eklemek için Google ile giriş yap';
  static const String friendsEmptyMessage =
      'Henüz arkadaşın yok. Kodunu paylaş ya da profillerden arkadaş ekle.';
  static const String friendsAddFriendTitle = 'Arkadaş Ekle';
  static const String friendsYourCodeTitle = 'Senin arkadaş kodun';
  static const String friendsYourCodeDescription =
      'Arkadaşların bu kodu yazarak sana istek gönderebilir.';
  static const String friendsCopyAction = 'Kopyala';
  static const String friendsCopiedToast = 'Kopyalandı';
  static const String friendsShareAction = 'Paylaş';
  static String friendsShareCodeMessage(String code) =>
      'KelimeVS\'de beni arkadaş olarak ekle: $code';
  static const String friendsOrDivider = 'ya da';
  static const String friendsAddByCodeTitle = 'Kod ile ekle';
  static const String friendsAddByCodePlaceholder = 'Arkadaşının kodu';
  static const String friendsAddAction = 'Ekle';
  static const String friendsRequestSentToast = 'İstek gönderildi';
  static const String friendsAutoAcceptedToast = 'Artık arkadaşsınız';
  static const String friendsOutgoingSectionTitle = 'Gönderilen istekler';
  static const String friendsOutgoingWaitingLabel = 'Bekliyor';
  static const String friendsCancelAction = 'İptal';
  static String playWithFriendBadgeSemantic(int count) =>
      count > 9
          ? 'Arkadaşınla Oyna, 9\'dan fazla bekleyen istek'
          : 'Arkadaşınla Oyna, $count bekleyen istek';

  // Oda Bekleme Ekranı & Arkadaş Davet Listesi
  static const String friendHostYouSlot = 'Sen';
  static const String friendHostWaitingSlot = 'Bekleniyor';
  static const String friendHostInviteSectionTitle = 'Arkadaşını davet et';
  static const String friendHostInvitedLabel = 'Davet gitti';
  static const String friendHostCloseRoom = 'Odayı Kapat';

  // Gelen Oda Daveti & Canlı Arkadaşlık İsteği Bildirimleri
  static String roomInviteBannerTitle(String nickname) =>
      '$nickname seni oyuna davet ediyor';
  static String friendRequestBannerTitle(String nickname) =>
      '$nickname sana arkadaşlık isteği gönderdi';
  static const String roomInviteDismissSemantic = 'Daveti kapat';

  // Profil Ekranı Arkadaşlık Aksiyonları
  static const String profileAddFriendAction = 'Arkadaş Ekle';
  static const String profileRequestSentLabel = 'İstek Gönderildi';
  static const String profileAcceptFriendAction = 'Kabul Et';
  static const String profileFriendsBadgeLabel = 'Arkadaşsınız';
  static const String profileWithdrawRequestTitle = 'İsteği geri çek';
  static const String profileWithdrawRequestMessage =
      'Gönderdiğin arkadaşlık isteğini geri çekmek istiyor musun?';
  static const String profileWithdrawRequestConfirm = 'İsteği geri çek';
  static const String profileDismissAction = 'Vazgeç';
  static const String profileRequestWithdrawnToast = 'İstek geri çekildi';
  static const String profileRemoveFriendAction = 'Arkadaşlıktan Çıkar';
  static String profileRemoveFriendDialogMessage(String nickname) =>
      '$nickname ile arkadaşlığı bitirmek istiyor musun?';
  static const String profileRemoveFriendConfirm = 'Çıkar';
  static const String profileFriendRemovedToast = 'Arkadaşlıktan çıkarıldı';
  static const String profileRequestDeclinedToast = 'İstek reddedildi';

  // Arkadaş Maçı Bağlantı ve Başlatma Durumları
  static const String friendlyMatchVoidedNotice = 'Rakip maça bağlanamadı.';
  static const String connectingToMatch = 'Maça bağlanılıyor...';
  static const String matchStartTimeoutNotice =
      'Maça bağlanılamadı. Lütfen tekrar dene.';

  // Zorunlu Uygulama Güncellemesi
  static const String forceUpdateTitle = 'Güncelleme Gerekli';
  static const String forceUpdateMessage =
      'KelimeVS\'nin yeni sürümü hazır. Oyuna devam etmek için lütfen uygulamayı güncelle.';
  static const String forceUpdateButton = 'Şimdi Güncelle';
  static const String forceUpdateChecking = 'Kontrol ediliyor...';
  static const String forceUpdateStoreError =
      'Google Play Store açılamadı. Lütfen mağazadan manuel olarak güncelle.';
}
