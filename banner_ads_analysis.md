# KelimeVS Banner Reklam Görünmeme Sorunu — Kök Neden Analizi

## 1. Yönetici Özeti

1. Sorunun temel sebebi **AdMob'un normal geçici dolum (no-fill) / ağ gecikmesi davranışının, kodumuzdaki "tek atımlık / yeniden denemesiz" mimari nedeniyle kalıcı gizlenmeye dönüşmesidir** (hem kod hatası hem AdMob dolum davranışının birleşimi).
2. **En olası 1. neden (`kanıtlı`, yüksek güven — yeni kurulumda ve ana ekranda hiç görünmeme):** `AdBannerSlot._lastRequestedWidth` genişlik kilidi başarısızlıkta asla sıfırlanmıyor ve `GoogleMobileAdsService.loadBanner()` içinde hiçbir yeniden deneme (retry/backoff) yok; ilk istek tek bir `NO_FILL` (kod 3) veya ağ hatası alırsa banner **tüm oturum boyunca kalıcı olarak** kayboluyor (`ad_banner_slot.dart:33-45`, `ad_service.dart:421-436`).
3. **En olası 2. neden (`kanıtlı`, yüksek güven — ana ekranda görünüp maç içinde görünmeme):** `MatchScreen._resolveInMatchBannerDecision()` ilk frame'de banner hazır değilse `_showInMatchBanner = false` olarak kalıcı kilitliyor (`match_screen.dart:160-179`); ön yükleme maçtan yalnızca ~3.5 sn önce başladığı için (`matchmaking_screen.dart:386`, `friend_reveal_screen.dart:85`) 3.5 sn'de dönmeyen veya başarısız olan her istek o maçta banner'ı tamamen gizliyor.
4. **En olası 3. neden (`kanıtlı`, yüksek güven — maç içinde hiç görünmeme):** `screenHeight >= 760.0` dp filtresi (`ad_config.dart:49`, `match_screen.dart:172`) 760 dp altındaki yaygın telefonlarda ana ekran banner'ını gösterip maç içi banner'ı sessizce gizliyor.
5. **Yeni kurulumlara özgü ek etken (`kanıtlı`, orta-yüksek güven):** İlk kurulumda UMP önbelleği boş olduğundan, 8 sn'lik UMP isteği ağ/timeout ile düşerse `canRequestAds = false` kalıyor, `MobileAds.initialize()` atlanıyor ve otomatik yeniden deneme zamanlayıcısı olmadığı için tüm oturum reklamsız kalıyor (`ad_service.dart:312-345`, `ad_providers.dart:56-97`).
6. **1.4.0 (`a93b9e7`) vs 1.5.x farkı:** Yukarıdaki 4 kök nedenin tamamı yayındaki `1.4.0+22` sürümünde de mevcuttur; `1.5.x` sürümü bunlara ek olarak `legalConsentProvider` kapısı ve `npa=1` tercihi eklemiştir (tercih `nonPersonalized` ise AdMob dolum oranı bir miktar daha düşük olabilir, ancak kod kaynaklı tek-atım kilitleri her iki sürümde aynıdır).

---

## 2. Banner Akışı Şeması (Ana Ekran ve Maç İçi)

### A) Ana Ekran / Sekmeler (`AdBannerSlot` -> `loadBanner`)
```text
Uygulama Açılışı (MainShell.initState / network checking->online / 1.5.x'te legalConsent)
  └─> AdConsentNotifier.initialize() -> GoogleMobileAdsService.initialize()
        ├─ UMP requestConsentInfoUpdate (8 sn timeout)
        │    └─ Hata/timeout + YENİ KURULUM (önbellek yok)
        │         └─> canRequestAds() = false -> MobileAds.initialize() ATLANIR!
        │             └─> Otomatik retry YOK (yalnızca app resume / offline->online)
        └─ canRequestAds == true -> MobileAds.instance.initialize() -> _sdkReady = true
              └─> AdBannerSlot.build()
                    └─> isLoaded == false -> _maybeLoadBanner(widthPx)
                          ├─ _lastRequestedWidth = widthPx  (ASLA SIFIRLANMAZ!)
                          └─> adService.loadBanner(adUnitId, widthPx)
                                ├─ getCurrentOrientationAnchoredAdaptiveBannerAdSize == null
                                │     └─> sessizce return (yedek boyut YOK, _lastRequestedWidth kilitli!)
                                ├─ onAdLoaded -> _isBannerLoaded = true -> Ekranda görünür
                                └─ onAdFailedToLoad (code=3 NO_FILL / code=2 NETWORK vb.)
                                      └─> ad.dispose(), _isBannerLoaded = false
                                          └─> Retry YOK + _lastRequestedWidth kilitli
                                              └─> OTURUM BOYUNCA BİR DAHA İSTENMEZ!
```

### B) Maç İçi Banner (`MatchmakingScreen` / `FriendRevealScreen` -> `MatchScreen`)
```text
MatchmakingScreen._startReveal()  VEYA  FriendRevealScreen.initState()
  └─> (~3.5 sn geri sayım başlarken) adService.loadInMatchBanner(adUnitId)
        ├─ Başarısız olursa (onAdFailedToLoad) -> ad.dispose(), retry YOK
        └─ Yavaşsa (> 3.5 sn) -> yükleme hâlâ sürüyor
              ▼ (3.5 sn sonra)
MatchScreen.build() [İLK FRAME]
  └─> _resolveInMatchBannerDecision(context)
        ├─ screenHeight < 760 dp? ----------> _showInMatchBanner = false (KİLİTLİ)
        ├─ isInMatchBannerLoaded == false? -> _showInMatchBanner = false (KİLİTLİ)
        │    (100 ms sonra yüklense bile maç boyunca GÖSTERİLMEZ!)
        └─ Hepsi true -> _showInMatchBanner = true -> AnswerInputBar.topBanner çizilir
              ▼ (Maç biter / çıkılır)
MatchScreen.dispose() -> adService.disposeInMatchBanner()
```

---

## 3. Aday Nedenler Tablosu

| # | Aday Neden | Kanıt (`dosya:satır`) | Etiket | Hangi Belirtiyi Açıklıyor | Aralıklı Olmasını Nasıl Açıklıyor |
|---|---|---|---|---|---|
| 1 | **`AdBannerSlot` genişlik kilidi sıfırlanmıyor + `loadBanner` retry yok** | `app/lib/core/ads/widgets/ad_banner_slot.dart:33-45,81-86`, `app/lib/core/ads/ad_service.dart:421-436` (1.4.0 `a93b9e7` ile birebir aynı) | **kanıtlı** | Yeni kurulumda / ana ekranda hiç görünmeme | AdMob ilk istekte geçici `NO_FILL` (3) veya ağ hatası verirse o oturumda bir daha hiç denenmez; başka oturumda ilk istek dolarsa görünür. |
| 2 | **Maç içi banner 3.5 sn ön yükleme yarışı + ilk frame'de kalıcı `false` kilidi + retry yok** | `app/lib/features/matchmaking/presentation/matchmaking_screen.dart:371-386,423`, `app/lib/features/friend_match/presentation/friend_reveal_screen.dart:78-96`, `app/lib/features/game/presentation/match_screen.dart:160-179`, `app/lib/core/ads/ad_service.dart:470-523` | **kanıtlı** | Ana ekranda görünüp maç içinde görünmeme | Ağ gecikmesi veya AdMob yanıtı 3.5 sn'yi aştığında ya da tek `NO_FILL` geldiğinde karar kalıcı `false` kilitlenir; hızlı yanıt geldiği maçlarda görünür. |
| 3 | **760 dp ekran yüksekliği eşiği** | `app/lib/core/config/ad_config.dart:49`, `app/lib/features/game/presentation/match_screen.dart:170-172` | **kanıtlı** | Ana ekranda görünüp maç içinde hiç görünmeme | Bazı kullanıcıların cihazları (ör. 360×640, 360×720, yüksek ekran ölçeği) < 760 dp olduğu için o cihazlarda maç içi banner hiç çıkmaz; büyük ekranlı cihazlarda çıkar. |
| 4 | **Yeni kurulumda UMP önbelleği yok + 8 sn timeout/hata sonrası otomatik SDK init retry yok** | `app/lib/core/ads/ad_service.dart:312-345`, `app/lib/core/ads/ad_providers.dart:56-97`, `app/lib/main.dart:174-201` (1.4.0 `a93b9e7`'de aynı) | **kanıtlı** | Yeni kurulumda hiç görünmeme (hem ana ekran hem maç içi) | İlk kurulumda UMP önbelleği boş olduğundan geçici ağ yavaşlığı/timeout `canRequestAds=false` bırakır; sonraki kurulum/oturumlarda önbellek dolduğu için görünür. |
| 5 | **`getCurrentOrientationAnchoredAdaptiveBannerAdSize` `null` dönüşünde yedek boyut yok + kilit sıfırlanmıyor** | `app/lib/core/ads/ad_service.dart:401-406`, `app/lib/core/ads/widgets/ad_banner_slot.dart:43-45` | **güçlü şüphe** | Yeni kurulumda / belirli cihazlarda ana ekranda hiç görünmeme | Bazı Android cihaz/ekran yoğunluklarında adaptif boyut hesabı `null` dönebilir; yedek `AdSize.banner` olmadığı ve `_lastRequestedWidth` kilitli kaldığı için banner hiç istenmez. |
| 6 | **Offline -> Online geçişinde `AdBannerSlot` kilidi sıfırlanmıyor** | `app/lib/core/ads/widgets/ad_banner_slot.dart:68-86`, `app/lib/main.dart:238-245` | **kanıtlı** | Ağ gidip geldikten sonra ana ekranda görünmeme | İlk istek zayıf/kopuk ağda başarısız olursa bağlantı geri geldiğinde `_onNetworkRestored()` yalnız `_initAds()` çağırır; SDK zaten açıksa `AdBannerSlot` aynı genişlik için tekrar istek atmaz. |
| 7 | **Yeni kurulum / yeni reklam birimi AdMob dolum oranı + `npa=1` (1.5.x) + `maxAdContentRating: t`** | `app/lib/core/ads/ad_service.dart:206-211,293-303` | **güçlü şüphe** | İkisi (özellikle yeni kurulumda) | Yeni kurulumlarda reklam profili soğuktur; `NO_FILL` (kod 3) sık gelir. Kod #1 ve #2 nedeniyle bu normal geçici `NO_FILL` kalıcı hale gelir. |
| 8 | **Aynı banner reklam birimiyle ana ekran + maç içi eşzamanlı istek ve `AdWidget` yeniden kurulumu** | `app/lib/core/ads/widgets/ad_banner_slot.dart:54`, `app/lib/features/matchmaking/presentation/matchmaking_screen.dart:378`, `app/lib/features/game/presentation/match_screen.dart:174,637` | **zayıf şüphe** | Maç içinde görünmeme | İki ayrı `BannerAd` örneği (`_bannerAd` ve `_inMatchBannerAd`) aynı `bannerAdUnitId` ile tutuluyor; `MatchScreen` her saniye rebuild ederken `buildInMatchBannerWidget()` yeni `AdWidget` sarıcısı dönüyor. Dispose çakışması yok (ayrı alanlar), ancak eski/düşük bellekli cihazlarda ek baskı yaratabilir. |

---

## 4. Detaylı İnceleme Bulguları (Madde 1–10)

### 1. SDK Başlatma (`MobileAds.instance.initialize`)
- **Çağrı yeri:** `MainShell.initState` -> `addPostFrameCallback` (`app/lib/main.dart:174-176`), `didChangeAppLifecycleState(resumed)` (`main.dart:195-201`), `_retryStartupSequence()` (`main.dart:231`), `_onNetworkRestored()` (`main.dart:238`) -> `adConsentProvider.notifier.initialize()` (`ad_providers.dart:56-109`) -> `GoogleMobileAdsService.initialize()` (`ad_service.dart:273-358`).
- **Başlatma bitmeden banner isteği yapılabiliyor mu?** Hayır. Hem `AdBannerSlot.build()` (`ad_banner_slot.dart:70-75`) hem `loadBanner()`/`loadInMatchBanner()` (`ad_service.dart:380,471`) `_sdkReady` / `consent.isSdkInitialized && consent.canRequestAds` kontrolü yapar.
- **Sorun (`kanıtlı`):** Başlatma UMP 8 sn timeout veya ağ hatasıyla `canRequestAds = false` dönerse (`ad_service.dart:312-345`), `AdConsentNotifier` 15 sn'lik `_retryCooldown` tutmasına rağmen (`ad_providers.dart:42`) kendiliğinden tekrar deneyen bir zamanlayıcı **bulunmamaktadır**. İlk açılışta `networkStatusProvider` `checking` -> `online` geçişiyle `_retryStartupSequence()` tetiklenir (`main.dart:278-286`), fakat bu tek deneme de UMP'de düşerse kullanıcı uygulamayı arka plana atıp dönene kadar SDK hiç başlamaz.

### 2. Banner Yaşam Döngüsü (`AdBannerSlot` & `loadBanner`)
- `GoogleMobileAdsService.loadBanner()` (`ad_service.dart:378-446`): `onAdFailedToLoad` (L421-430) yalnızca `adsLog(...)` yazar, reklamı dispose eder ve `_isBannerLoaded.value = false` yapar. **Ödüllü reklamdaki (`_scheduleRewardedRetry`, L633-644) gibi bir backoff/retry mekanizması banner için bulunamadı.**
- `AdBannerSlot` (`ad_banner_slot.dart:32-87`): Satır 81'deki yorum *"kilit genişliğini sıfırla"* dese de `_lastRequestedWidth` **hiçbir yerde sıfırlanmaz**. Sonuç: ilk yükleme başarısız olduğunda `AdBannerSlot` o oturum boyunca bir daha `loadBanner()` çağırmaz.

### 3. Maç İçi Banner (`loadInMatchBanner` & `MatchScreen`)
- **Ön yükleme noktaları:** Yalnızca `MatchmakingScreen._startReveal()` (`matchmaking_screen.dart:386`) ve `FriendRevealScreen.initState()` (`friend_reveal_screen.dart:85`). `MatchScreen` içinde `loadInMatchBanner()` çağrısı **bulunamadı**.
- **Rövanş / sonraki tur:** Sonraki tur aynı `MatchScreen` içinde devam eder (dispose edilmez). Rövanş veya yeni maç yeni `MatchmakingScreen` / `FriendRevealScreen` -> `MatchScreen` açar; önceki `MatchScreen.dispose()` (`match_screen.dart:122`) `disposeInMatchBanner()` çağırır.
- **Kritik kilit (`kanıtlı`):** `MatchScreen._resolveInMatchBannerDecision()` (`match_screen.dart:160-179`), `_showInMatchBanner` alanını ilk frame'de tek sefer belirler. 3.5 sn'lik tanıtım süresinde yükleme bitmediyse `false` kilitlenir ve maç ortasında reklam gelse dahi gösterilmez (bu davranış `match_screen_ad_banner_test.dart:262-279` ile özellikle kilitlenmiştir).
- **Ekran yüksekliği eşiği (`kanıtlı`):** `screenHeight < 760.0` dp ise (`ad_config.dart:49`, `match_screen.dart:172`) hiç gösterilmez.
- **Çakışma / dispose edilmiş reklam:** Ana ekran `_bannerAd` ve maç içi `_inMatchBannerAd` ayrı alanlardır (`ad_service.dart:138-142`); birbirini dispose etmezler. Ancak `match_screen.dart:174` karar sırasında `buildInMatchBannerWidget() != null` diyerek geçici bir `AdWidget` örneği üretip çöpe atar, ardından L637'de tekrar çağırır.
- **Yerleşim kayması:** `AdBannerSlot` yüklenirken `SizedBox.shrink()` döner ve yüklenince `AnimatedSize` (200 ms) ile açılır (`ad_banner_slot.dart:87,96-109`). Maç içinde ise yüklenmemişse `topBanner: null` verildiği için yer ayrılmaz; karar kilitli olduğundan kayma olmaz ama geç yüklenen banner tamamen kaybolur.

### 4. Adaptif Banner Boyutu
- `ad_service.dart:401-406`: `AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(width)` çağrılır (ayrıca Flutter/SDK'da deprecated). `size == null` dönerse **yedek boyut (`AdSize.banner` vb.) yoktur**; `_isBannerLoading = false; return;` ile sessizce çıkılır ve log bile yazılmaz (`adsLog` yok). `AdBannerSlot._lastRequestedWidth` kilitli kaldığı için bir daha denenmez.

### 5. Yapılandırma ve Release Derleme Akışı
- **Akış:** `scripts/build_release.ps1:22-79` önce `app/admob_ids.json` (boolean/string `ADMOB_ENABLED=true`, boş olmayan ve Google test öneki taşımayan `ADMOB_BANNER_ID`/`ADMOB_REWARDED_ID`) ve `app/android/admob.properties` (`ADMOB_APP_ID`) kontrollerini yapar, ardından `flutter build appbundle --release --dart-define-from-file=admob_ids.json` çalıştırır.
- **Gradle doğrulaması:** `app/android/app/build.gradle.kts:22-45,98-99,119-158` `ADMOB_APP_ID` değerini `manifestPlaceholders["admobAppId"]` olarak `AndroidManifest.xml:39-41` (`com.google.android.gms.ads.APPLICATION_ID`) içine yazar; release görevinde `dart-defines` veya `ADMOB_APP_ID` eksikse/test ID ise derlemeyi `GradleException` ile durdurur (`allowNoAds=true` verilmedikçe).
- **Dart tarafı:** `AdConfig.resolve()` (`ad_config.dart:102-129`) release modda kimliklerden biri boşsa veya Google test önekiyle başlıyorsa `isAdsEnabled: false` döner (test kimliği release'e sızamaz). `AdService.initialize()` bunu `initialize skipped: isAdsEnabled=false` olarak loglar (`ad_service.dart:282`).
- **Reklam birimi türü uyumu:** Hem `AdBannerSlot` (`ad_banner_slot.dart:54`) hem `loadInMatchBanner` (`matchmaking_screen.dart:378`, `friend_reveal_screen.dart:86`) `AdConfig.bannerAdUnitId` kullanır; ödüllü reklamlar `AdConfig.rewardedAdUnitId` kullanır (türler uyumludur).

### 6. Ağ, Yaşam Döngüsü ve Bellek
- **Offline -> Online:** `MainShell._onNetworkRestored()` (`main.dart:238-245`) yalnızca `_initAds()` çağırır. SDK zaten başlatılmışsa `AdConsentNotifier.initialize()` hemen döner (`ad_providers.dart:67`), `AdBannerSlot` ise `_lastRequestedWidth` yüzünden yeni banner istemez.
- **Arka plan -> Ön plan (`resumed`):** `main.dart:195-201` ödüllü reklam için `preloadIfReady()` çağırır ama banner için hiçbir yeniden yükleme kontrolü yapmaz.
- **Bellek / Dispose:** `AdService` uygulama boyunca tekil (`Provider`) olarak yaşar; `MainShell.dispose()` içinde `disposeBanner()` çağrısı yoktur (kök widget olduğu için pratikte sorun değil), ancak `MatchScreen.dispose()` (`match_screen.dart:122`) `disposeInMatchBanner()` çağırır. Eğer `MatchmakingScreen` tanıtım aşamasında iptal edilir/kapanırsa yüklenen `_inMatchBannerAd` bir sonraki maça kadar bellekte bekler (büyük sızıntı değil, tek nesne).

### 7. İlk Kurulum Yarışları
- **Oturum / profil / ekonomi bayrağı:** `AdBannerSlot` için sunucudan gelen herhangi bir `adRewards.enabled` veya premium bayrağı koşulu **yoktur** (yalnızca `AdConfig.isAdsEnabled`, `networkStatus`, `adConsentProvider` ve `1.5.x`'te `legalConsentProvider`). Yani profil/ekonomi geç yüklenmesi banner'ı engellemez.
- **Yeni kurulumda açılış yarışı:** `WelcomeScreen` (ve `1.5.x`'te `LegalConsentScreen`) gösterilirken `MainShell` alt gezinme çubuğu (`AdBannerSlot`) henüz mount edilmemiştir; oturum açılıp `HomeScreen` açıldığında `AdBannerSlot` ilk kez mount olur. Eğer bu sırada `1.4.0`'da UMP henüz bitmediyse (`isSdkInitialized: false`), `AdBannerSlot` `SizedBox.shrink()` döner; `adConsentProvider` güncellendiğinde `ref.watch(adConsentProvider)` sayesinde yeniden çizilir ve banner ister — **ancak** UMP başarısız olduysa hiç tetiklenmez.

### 8. Çocuk / Yaş Etiketleri ve `RequestConfiguration`
- Mevcut değerler (`ad_service.dart:293-303`):
  - `maxAdContentRating: MaxAdContentRating.t` (13+ / Teen — yetişkin reklamlarını filtreler; Türkiye oyun kategorisinde normaldir, dolumu hafif azaltabilir ama 13+ hedef kitleyle uyumludur, değiştirilmesi önerilmez).
  - `tagForChildDirectedTreatment: TagForChildDirectedTreatment.no` (dolumu azaltmaz).
  - `tagForUnderAgeOfConsent: TagForUnderAgeOfConsent.no` (dolumu azaltmaz).
- `1.5.x` farkı: Kullanıcı ilk açılışta kişiselleştirilmiş reklam kutusunu işaretlemezse `extras: {'npa': '1'}` gönderilir (`ad_service.dart:206-211`). Kişiselleştirilmemiş reklamlarda AdMob fill rate (dolum oranı) kişiselleştirilmişe göre daha düşük olabilir; bu yüzden retry/backoff eksikliği `1.5.x`'te daha belirgin hissedilecektir.

### 9. Teşhis (`adsLog`) Durumu
- Şu an `adsLog()` (`ads_log.dart:7-10`) release'te de `print('[ADS] ...')` ile logcat'e yazar: `initialize start/end`, `loadBanner skipped`, `banner onAdFailedToLoad code=...`, `inMatchBanner onAdFailedToLoad code=...`.
- **Eksikler:** `size == null` durumu hiç loglanmıyor; `AdBannerSlot` genişlik kilidi nedeniyle isteğin atlandığı loglanmıyor; `MatchScreen` banner kararının neden `false` kilitlendiği (`screenHeight`, `isLoaded`, `sdkReady`) loglanmıyor; oturum içi özet sayaç yok.

### 10. Test Kapsamı Boşlukları
- **Test edilenler:** `ad_ui_and_rewards_test.dart` (yüklü banner görünür, offline/disabled gizli, maç rotası izolasyonu), `match_screen_ad_banner_test.dart` (hazır banner 12 dp konum, klavye açık/kapalı, dispose, `<760 dp` gizleme, geç yüklenince kilitli kalma), `ad_service_test.dart` (UMP sırası, `canRequestAds=false`).
- **Test EDİLMEYENLER (`bulunamadı`):**
  1. `loadBanner` `onAdFailedToLoad` sonrası yeniden deneme (backoff + üst sınır).
  2. `AdBannerSlot` başarısız yükleme sonrası yeniden yükleme / offline -> online geçişi.
  3. `getCurrentOrientationAnchoredAdaptiveBannerAdSize` `null` dönüşünde yedek `AdSize.banner` davranışı.
  4. `loadInMatchBanner` başarısızlık / yavaş yükleme senaryosu ve `MatchScreen` girişinde yeniden istek.
  5. `AdConsentNotifier.initialize()` ilk kurulumda UMP hatası/timeout sonrası yeniden deneme.

---

## 5. Önerilen Düzeltme Planı (Kod Yazmadan Plan)

> **AdMob Politikası Uyarısı:** Başarısız banner istekleri **asla** sık döngüde (ör. her saniye veya her `build()`'de) tekrarlanmamalıdır; aksi halde AdMob "aşırı reklam isteği / geçersiz trafik" nedeniyle reklam gösterimini sınırlayabilir. Aşağıdaki üstel geri çekilme (exponential backoff) aralıkları (**15 sn -> 30 sn -> 60 sn -> 120 sn**, oturum başına en fazla **4 deneme**) bu riski önler ve yalnızca ağ geri geldiğinde veya uygulama ön plana döndüğünde sayacı sıfırlar.

| Öncelik | Çözüm | Değişecek Dosyalar | Risk | Eklenecek Testler |
|---|---|---|---|---|
| **1 (Kritik)** | **`AdBannerSlot` kilidini düzelt + `loadBanner` için sınırlı üstel geri çekilme ekle:** `GoogleMobileAdsService.loadBanner()` içine `_bannerRetryTimer` ve `_bannerRetryAttempt` (15s, 30s, 60s, 120s; max 4 deneme) ekle. `AdBannerSlot` içinde `isBannerLoaded == false` iken kilit mantığını `adService`'in kendi `_isBannerLoading` / retry durumuna bırak; offline -> online ve `AppLifecycleState.resumed` anında banner yüklü değilse retry sayacını sıfırlayıp tek yeniden deneme tetikle. | `app/lib/core/ads/ad_service.dart`, `app/lib/core/ads/widgets/ad_banner_slot.dart`, `app/lib/main.dart` | Düşük (backoff + max 4 deneme ile spam önlenir). | `ad_service_test.dart`: fail -> 15s/30s/60s/120s retry -> max 4'te durur; `ad_ui_and_rewards_test.dart`: offline->online sonrası `loadBanner` çağrılır. |
| **2 (Yüksek)** | **Maç içi banner ön yükleme penceresini genişlet + `MatchScreen` girişinde güvenli bekleme:** `MatchmakingScreen.initState()` (arama başlarken, yalnız `_startReveal()` değil) anında `loadInMatchBanner()` başlat (süre 3.5 sn'den ~6–13 sn'ye çıkar). Ayrıca `MatchScreen` ilk açıldığında banner hâlâ yükleniyorsa (`_isInMatchBannerLoading == true`), en fazla ilk 2–3 sn (veya 1. tur aktif olana kadar) `isInMatchBannerLoadedListenable` dinlenerek gösterilebilir ya da hiç başlamadıysa `MatchScreen.initState`'te tek bir `loadInMatchBanner()` tetiklenebilir. | `app/lib/features/matchmaking/presentation/matchmaking_screen.dart`, `app/lib/features/game/presentation/match_screen.dart`, `app/lib/core/ads/ad_service.dart` | Orta (maç ortasında klavye/giriş kayması olmaması için sadece yükleme 1. tur başlamadan önce biterse açılmalı). | `match_screen_ad_banner_test.dart`: arama başlangıcında `loadInMatchBanner` çağrılır; yükleme başarısızsa yeni maçta yeniden denenir. |
| **3 (Yüksek)** | **Adaptif boyut `null` yedeği:** `getCurrentOrientationAnchoredAdaptiveBannerAdSize(width)` `null` dönerse `AdSize.banner` (320×50) yedeğine düş ve `adsLog('banner adaptive size null, fallback=AdSize.banner')` yaz. (İleride `getLargeAnchoredAdaptiveBannerAdSize` geçişi de değerlendirilebilir.) | `app/lib/core/ads/ad_service.dart` | Çok düşük (320×50 tüm telefonlara sığar). | `ad_service_test.dart`: adaptive size `null` -> `AdSize.banner` ile yükleme yapılır. |
| **4 (Yüksek)** | **Yeni kurulumda UMP/SDK init kurtarma:** Türkiye hedef kitlesi kararımız gereği UMP zorunlu değilse `GoogleMobileAdsService.initialize()` içinde UMP kapısını kaldırıp doğrudan `MobileAds.instance.initialize()` çalıştırmak (veya UMP kalacaksa ilk kurulumda `canRequestAds == false` durumunda 20 sn / 60 sn'de en fazla 2 kez otomatik retry eklemek). | `app/lib/core/ads/ad_service.dart`, `app/lib/core/ads/ad_providers.dart` | Düşük (Türkiye dışı EEA dağıtımı yoksa UMP kapısı tamamen gereksizdir; varsa yalnız 2 retry güvenli olur). | `ad_service_test.dart`: ilk kurulum timeout sonrası SDK'nın kurtarıldığını doğrula. |
| **5 (Orta)** | **760 dp maç içi banner eşiğini gözden geçir:** `AdConfig.inMatchBannerMinScreenHeight = 760.0` değerinin gerçek cihazlarda (ör. 360×720 / 390×740) klavye açıkken `AnswerInputBar` + cevap geçmişine sığıp sığmadığını test edip mümkünse `~680–700 dp` seviyesine çekmek ve gizlenme nedenini `adsLog` ile kaydetmek. | `app/lib/core/config/ad_config.dart`, `app/lib/features/game/presentation/match_screen.dart` | Orta (küçük ekranda klavye açıkken taşma testi şart). | `match_screen_ad_banner_test.dart`: 360×700 + klavye açık taşmasız yerleşim testi. |

---

## 6. Teşhis Önerileri (Madde 9 — Yeni SDK Yok, Kişisel Veri Yok)

Yeni analitik/crash SDK eklemeden mevcut `adsLog` (`ads_log.dart`) ve isteğe bağlı geliştirici tanı ekranıyla şu **sıfır kişisel verili** ölçümler eklenebilir:
1. **Bellek içi oturum sayaçları (`AdDiagnosticsSnapshot` — yalnızca `kDebugMode` / Geliştirici Galerisi + `adsLog`):**
   - `initAttempts`, `initSucceeded`, `umpFailedCount`
   - `bannerRequests`, `bannerLoaded`, `bannerFailed`, `bannerRetryCount`, `bannerAdaptiveNullFallbackCount`
   - `inMatchRequests`, `inMatchLoaded`, `inMatchFailed`, `inMatchSkippedReason` (`height_lt_760`, `not_loaded_at_entry`, `sdk_not_ready`, `offline`)
   - `lastBannerErrorCode` (int: 0/1/2/3), `lastInMatchErrorCode` (int)
2. **Release'te cihazdan teşhis:** Mevcut `adsLog()` zaten `I/flutter: [ADS] ...` yazdığı için USB bağlı herhangi bir release cihazda `adb logcat -s flutter | findstr "[ADS]"` ile hata kodları (özellikle `code=3` NO_FILL vs `code=2` NETWORK vs `skipped`) doğrudan görülebilir.
3. **AdMob Konsolu raporları:** Üretimde kullanıcı bazlı değil toplam istatistik olarak **AdMob Raporları -> Reklam Ağı Raporu** üzerinden *İstekler (Requests)*, *Eşleşme Oranı (Match Rate)* ve *Gösterim Oranı (Show Rate)* ayrı ayrı izlenmelidir:
   - *İstek sayısı düşükse* -> sorun istemcide (SDK başlamıyor / `_lastRequestedWidth` kilitli / `<760 dp` gizli).
   - *İstek yüksek, Eşleşme Oranı (Match Rate) düşükse* -> AdMob dolum (`code=3` NO_FILL) veya hesap kısıtı.
   - *Eşleşme yüksek, Gösterim Oranı (Show Rate) düşükse* -> ön yüklenen maç içi banner 3.5 sn'yi kaçırıp gösterilmeden dispose ediliyor (`_showInMatchBanner = false` kilidi!).

---

## 7. Doğrulanması Gerekenler (AdMob Konsolu ve Kod Dışı)

1. **Uygulama Mağaza Bağlantısı ve Doğrulama:** AdMob Konsolu -> *Uygulamalar -> Uygulama Ayarları* altında KelimeVS'nin Google Play mağaza girişine bağlı ve **Onaylandı (Ready)** durumunda olduğu doğrulanmalı.
2. **`app-ads.txt`:** `https://riestudio.com.tr/app-ads.txt` dosyasının yayında olduğu, doğru AdMob yayıncı kimliğini içerdiği ve AdMob Konsolu -> *app-ads.txt* sekmesinde **"Doğrulandı"** göründüğü kontrol edilmeli (eksikse yeni kurulumlarda ve genel dolumda ciddi düşüş olur).
3. **Politika Merkezi / Reklam Gösterimi Sınırlandı Uyarıları:** AdMob -> *Politika Merkezi* altında **"Reklam gösterimi sınırlandı (Ad serving limit)"** veya geçersiz trafik incelemesi olup olmadığı kontrol edilmeli (yeni yayınlanan uygulamalarda AdMob sıkça geçici sınırlama uygular).
4. **Hata Kodları ve Eşleşme Oranı:** AdMob raporlarında banner reklam birimi için *Eşleşme Oranı (Match Rate)* ve *Gösterim Oranı (Show Rate)* değerlerine bakılmalı; yeni oluşturulan reklam birimlerinde ilk günlerde dolum oranının düşük (`code=3` NO_FILL) olması normaldir.
5. **Release Cihaz Logcat Kontrolü:** Sorunun yaşandığı bir telefonda yeni kurulum yapılıp `adb logcat` üzerinden `[ADS]` satırları incelenerek `code=3` (no fill), `code=0` (internal), `code=2` (network) veya `UMP` timeout satırlarından hangisinin oluştuğu kesinleştirilmelidir.
