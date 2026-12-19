# KelimeVS Hukuki Uyumluluk Denetim Raporu (KVKK, Google Play Data Safety, AdMob)

## Yönetici Özeti

1. KelimeVS istemcisi (`app/`) ve sunucusu (`server/`), KVKK, Google Play Data Safety ve AdMob politikaları açısından salt-okunur olarak incelenmiştir; analitik, çökme raporlama ve push bildirim SDK'sı **bulunmamaktadır**.
2. Toplanan başlıca kişisel veriler: Firebase UID, takma ad, Google profil fotoğrafı URL'si, arkadaş kodu, sosyal grafik (arkadaşlar/engeller), maç istatistikleri/tahminleri, şikayet serbest metni, ödüllü reklam SSV kayıtları ve geçici IP/reklam tanımlayıcılarıdır.
3. İlk açılışta zorunlu yasal bilgilendirme, Kullanım Koşulları onayı ve 13+ yaş beyanı ekranı **yoktur**; yalnızca `WelcomeScreen` altında pasif Gizlilik Politikası metni yer almaktadır.
4. `MobileAds.instance.initialize()` çağrısı `MainShell.initState` içinde herhangi bir uygulama içi yasal onay beklenmeden tetiklenmekte, Türkiye kullanıcıları için UMP dışında ayrı bir açık reklam rızası sorulmamaktadır.
5. Ödüllü reklam butonları (`coins_tab_view`, `energy_tab_view`, `energy_depleted_bottom_sheet`, `match_end_view`) reklam rızası (`canRequestAds`) durumunu kontrol etmeden gösterilmektedir.
6. `DELETE /me` çoğu sunucu verisini temizlese de Firebase Auth kaydını sunucudan silmemekte; `ReportStore.reports` (90 gün), karşı tarafın `blocked_users` ve iptal edilen arkadaşlık istekleri ile istemcideki bazı `SharedPreferences` anahtarları kalmaktadır.
7. Tüm sunucu verileri Cloudflare Workers/Durable Objects (AB yargı bölgesi kısıtı olmadan) üzerinde tutulmakta; Firebase Auth, Google OAuth, Firebase RTDB ve Google AdMob (SSV dahil) üzerinden **yurt dışına veri aktarımı** yapılmaktadır.
8. Sunucuda `console.error` çağrılarında 5 noktada doğrudan `uid` loglanmakta ve Cloudflare Workers Observability (`wrangler.jsonc:77-79`) açık olduğu için bu loglar dışarıda saklanmaktadır.
9. Yaş/çocuk korumasına dair uygulama içi kontrol ve sunucu alanı **bulunmamaktadır**; AdMob yapılandırması tüm kullanıcılar için sabit `tagForChildDirectedTreatment: no` ve `tagForUnderAgeOfConsent: no` kullanmaktadır.
10. Raporun sonunda, mevcut mimariye uyumlu ilk açılış yasal ekranı, isteğe bağlı reklam rızası akışı ve Ayarlar "Yasal" bölümü için kod değişikliği içermeyen uygulama planı sunulmuştur.

---

## A. İstemci Tarafı Veri Envanteri (`app/`)

### A.1 `pubspec.yaml` Bağımlılıkları ve Gradle / Gizli Dosya Referansları

`app/pubspec.yaml:30-47` içindeki kişisel veri veya cihaz/uygulama tanımlayıcısı toplayabilecek paketler:

| Paket | Satır | Toplayabileceği Veri / Tanımlayıcı |
|---|---|---|
| `firebase_core: ^4.15.0` | `app/pubspec.yaml:36` | Firebase proje bağlantısı, temel uygulama/cihaz kurulum tanımlayıcıları (Firebase Installations ID). |
| `firebase_auth: ^6.7.0` | `app/pubspec.yaml:37` | Firebase UID (anonim veya Google), ID Token, Google oturumunda e-posta, görünen ad ve profil fotoğrafı URL'si, oturum açma IP/zaman damgaları. |
| `google_sign_in: ^7.2.0` | `app/pubspec.yaml:38` | Google hesap kimliği, OAuth ID Token, Google profil bilgileri (ad, e-posta, fotoğraf URL'si). |
| `google_mobile_ads: ^9.2.0` | `app/pubspec.yaml:45` | Android Reklam Kimliği (AAID / `AD_ID`), IP adresi, yaklaşık konum, cihaz/OS/ekran bilgileri, reklam etkileşim/gösterim verileri, SSV için gönderilen `userId` (Firebase UID); dahili olarak Google UMP SDK'sını içerir. |
| `shared_preferences: ^2.5.6` | `app/pubspec.yaml:40` | Cihaz içi yerel anahtar-değer depolama (takma ad, UID bazlı istatistikler, maç geçmişi, itirazlar, bekleyen reklam/maç kuyrukları). |
| `connectivity_plus: ^6.1.0` | `app/pubspec.yaml:42` | Ağ bağlantı türü (Wi-Fi/mobil/çevrimdışı); sunucuya gönderilmez, yerel akış kontrolü için kullanılır. |
| `package_info_plus: ^8.3.0` | `app/pubspec.yaml:44` | Uygulama sürümü ve build numarası (`X-App-Build` başlığı ile sunucuya gider, `app/lib/core/config/app_build_info.dart:106`). |
| `url_launcher: ^6.3.1` | `app/pubspec.yaml:43` | Harici tarayıcıda URL açma (Gizlilik Politikası) ve `mailto:` istemcisi başlatma; doğrudan veri toplamaz. |
| `share_plus: ^10.1.4` | `app/pubspec.yaml:41` | İşletim sistemi paylaşım sayfası (arkadaş kodu/oda kodu paylaşımı); doğrudan veri toplamaz. |
| `flutter_riverpod`, `flutter_svg`, `characters`, `audioplayers`, `vibration` | `app/pubspec.yaml:34-47` | Kişisel veri toplamaz. |

**Android Gradle Eklentileri:**
- `app/android/settings.gradle.kts:20-27` ve `app/android/app/build.gradle.kts:5-12`: `com.android.application`, `com.google.gms.google-services`, `dev.flutter.flutter-gradle-plugin`, `org.jetbrains.kotlin.android`. Ekstra Firebase Analytics, Crashlytics veya Performance eklentisi **bulunamadı**.

**Gizli / Yapılandırma Dosyalarının Varlığı ve Kullanım Noktaları (İçerikleri Okunmadı):**
- `app/admob_ids.json` (mevcut): `scripts/build_release.ps1:8,22-53,79` (`--dart-define-from-file=admob_ids.json`), `app/android/app/build.gradle.kts:33-45,119-143`, `app/lib/core/config/ad_config.dart:50-79` (`ADMOB_ENABLED`, `ADMOB_BANNER_ID`, `ADMOB_REWARDED_ID`).
- `app/android/admob.properties` (mevcut): `app/android/app/build.gradle.kts:22-31,98-99,122,144-158` (`manifestPlaceholders["admobAppId"]`), `scripts/build_release.ps1:9,56-75`.
- `app/android/key.properties` (mevcut): `app/android/app/build.gradle.kts:14-20,74-89,94-96,160-175` (release imzalama yapılandırması).
- `app/android/local.properties` (mevcut): `app/android/settings.gradle.kts:4-8`.
- `app/android/app/google-services.json` (mevcut): `app/android/app/build.gradle.kts:8` (`com.google.gms.google-services`).
- `app/lib/firebase_options.dart` (mevcut): `app/lib/main.dart:38,58` (`DefaultFirebaseOptions.currentPlatform`).
- `app/ios/Runner/GoogleService-Info.plist`: **bulunamadı**.

---

### A.2 `AndroidManifest.xml` (main, debug, profile) ve `Info.plist`

- **`app/android/app/src/main/AndroidManifest.xml`**:
  - `<uses-permission>`:
    - `android.permission.INTERNET` (L2)
    - `android.permission.VIBRATE` (L3)
    - `com.google.android.gms.permission.AD_ID` (L4)
    - `<uses-permission tools:node="remove">`: **bulunamadı**
  - `<uses-feature>`:
    - `android.hardware.screen.portrait` (`android:required="false"`, L5)
  - `<meta-data>` anahtar adları:
    - `io.flutter.embedding.android.NormalTheme` (L25-28)
    - `flutterEmbedding` (L36-38)
    - `com.google.android.gms.ads.APPLICATION_ID` (L39-41, placeholder üzerinden)
  - `<queries>`:
    - `android.intent.action.PROCESS_TEXT` (`text/plain`, L49-52)
    - `android.intent.action.VIEW` (`https`, L54-57)
    - `android.intent.action.SENDTO` (`mailto`, L59-62)
- **`app/android/app/src/debug/AndroidManifest.xml`** ve **`app/android/app/src/profile/AndroidManifest.xml`**:
  - Her ikisinde yalnızca `android.permission.INTERNET` (L6). Başka izin veya meta-data **bulunamadı**.
- **`app/ios/Runner/Info.plist`** (L1-65):
  - Standart Flutter şablonu; `NSUserTrackingUsageDescription`, `GADApplicationIdentifier` veya bildirim/kamera/mikrofon izni **bulunamadı**.

---

### A.3 Kullanıcıdan Alınan Tüm Girdiler (`app/lib/`)

| Girdi | Alındığı Dosya ve Satır | Sunucuya Gidiyor mu? | Başka Oyunculara Gösteriliyor mu? |
|---|---|---|---|
| **Takma ad (ilk kurulum — Google)** | `app/lib/features/profile/presentation/onboarding_nickname_screen.dart:323-343` | Evet — `PUT /me/nickname` (`profile_api_client.dart:478-488`) | **Evet** (maç, liderlik, kamu profili, arkadaşlar, istekler) |
| **Takma ad (değiştirme)** | `app/lib/features/profile/presentation/profile_screen.dart:900-920` | Evet — `PUT /me/nickname` (`profile_api_client.dart:478-488`) | **Evet** |
| **Avatar seçimi** | `app/lib/features/profile/presentation/widgets/avatar_picker_bottom_sheet.dart:50-77` | Evet — `POST /me/avatar` (`profile_api_client.dart:703-716`) | **Evet** |
| **Google profil fotoğrafı tercihi / bildirim onayı** | `app/lib/features/profile/presentation/profile_screen.dart:288-294,1050-1100` | Evet — `POST /me/photo-setting` (`enabled`, `noticeSeen`; `profile_api_client.dart:758-777`). URL istemciden gönderilmez; sunucu Firebase token `picture` alanından alır (`server/src/auth.ts:324-329`). | **Evet** (`useGooglePhoto: true` iken diğer oyunculara görünür) |
| **Arkadaş kodu** | `app/lib/features/friends/presentation/add_friend_screen.dart:389`, `friends_hub_screen.dart:495`, `friend_code_text_field.dart:49` | Evet — `POST /friends/requests` (`friends_api_client.dart:124-146`) | Hayır (yalnızca hedef kullanıcı eşleştirmesi) |
| **Arkadaş odası kodu** | `app/lib/features/friend_match/presentation/friend_join_screen.dart:267-296` | Evet — `WS /ws/matchmaking` `join_room` (`friend_match_client.dart:144,188-192`) | Hayır |
| **Oyuncu şikayet / rapor ("Diğer" serbest metin dahil)** | `app/lib/features/profile/presentation/public_profile_screen.dart:1286,1368-1399` | Evet — `POST /users/:uid/report` (`reason`, `details`; `public_profile_api_client.dart:257-278`; bot UID'ler engellenir L30-34) | Hayır (moderasyon amaçlı) |
| **Soru/kelime itirazı & önerisi (serbest metin)** | `app/lib/features/match_detail/presentation/match_detail_screen.dart:1053,1156-1206` | Evet — `POST /objections` (`questionId`, `word`, `type`; `objection_api_client.dart:49-82`) | Hayır (sunucuda anonim toplulaştırma yapılır) |
| **Maç içi kelime tahminleri** | `app/lib/core/widgets/answer_input_bar.dart:325`, `match_screen.dart:39,569-595` | Evet — çevrimiçi maçta `WS /ws/match/:matchId` (solo/bot maçta yerel) | **Evet** (rakibe ve maç geçmişine yansır; serbest sohbet/chat alanı **yoktur**) |
| **Maç isteklerine izin tercihi** | `app/lib/features/settings/presentation/settings_screen.dart:142-170` | Evet — `PUT /me/settings` (`allowMatchRequests`; `profile_api_client.dart:578-588`) | Dolaylı (maç isteği gönderilebilirliği) |

---

### A.4 Cihazda Yerel Saklanan Veriler

- `FlutterSecureStorage`, `path_provider`, `sqflite`: **bulunamadı**.
- `dart:io` `File`: Yalnızca `app/lib/core/text_filter/app_text_filter.dart:320` içinde salt-okunur küfür listesi okuma fallback'i için kullanılır; kullanıcı verisi yazılmaz.
- **`SharedPreferences` anahtarları:**

| Anahtar | Dosya ve Satır | Amaç | Çıkışta Silinir mi? | Hesap Silmede Silinir mi? |
|---|---|---|---|---|
| `user_nickname`, `user_coins`, `user_equipped_frame`, `user_avatar_id`, `user_nickname_sync_pending`, `user_stats_last_uid`, `user_stats_{played,won,lost,correct}_<uid>` | `app/lib/features/profile/data/profile_repository.dart:29-40` | Profil, bakiye, kozmetik ve UID bazlı istatistik önbelleği | Evet (`auth_notifier.dart:269`) | Evet (`auth_notifier.dart:343`) |
| `economy_config_v1` | `app/lib/features/profile/data/profile_repository.dart:35` | Sunucu ekonomi ayarları JSON önbelleği (kişisel veri değil) | Hayır (`profile_repository.dart:175-191`) | Hayır |
| `kelimego_match_history` | `app/lib/features/game/data/local_match_history_repository.dart:15` | Son 10 maç geçmişi (rakip adı/UID, skor, tahminler) | Evet (`auth_notifier.dart:257`) | Evet (`auth_notifier.dart:334`) |
| `kelimego_objections_v2`, `kelimego_objections` | `app/lib/features/game/data/local_objection_repository.dart:8-9` | Gönderilen kelime itirazları/önerileri (en fazla 500) | Evet (`auth_notifier.dart:268`) | Evet (`auth_notifier.dart:342`) |
| `pending_ad_reward_claim_v1` | `app/lib/core/ads/pending_ad_claim_store.dart:97` | Bekleyen ödüllü reklam SSV oturum token'ı | **Hayır** | **Hayır** |
| `pending_solo_match_submissions` | `app/lib/features/game/data/solo_match_queue_repository.dart:17` | Gönderilememiş solo maç sonuç kuyruğu (en fazla 20) | **Hayır** | **Hayır** |
| `kelimevs_blocked_bots` | `app/lib/features/profile/data/local_bot_block_repository.dart:11` | Yerel engellenen bot adları ve zaman damgası | **Hayır** | **Hayır** |
| `kelimevs_recent_bot_names` | `app/lib/features/game/domain/bot/bot_opponent_names.dart:8` | Son 3 bot rakip adı | **Hayır** | **Hayır** |
| `settings.sound_enabled`, `settings.haptics_enabled` | `app/lib/core/audio/audio_settings_provider.dart:18-19` | Ses ve titreşim tercihleri | Hayır (cihaz tercihi) | Hayır (cihaz tercihi) |
| `last_matchmaking_tip_index` | `app/lib/features/matchmaking/domain/match_tip_selector.dart:17` | Son gösterilen bekleme ipucu indeksi | Hayır (cihaz tercihi) | Hayır (cihaz tercihi) |

---

### A.5 Reklam Entegrasyonu (`google_mobile_ads`)

1. **`MobileAds.instance.initialize` ne zaman çağrılıyor?**
   - `app/lib/main.dart:174-176`: `MainShell.initState` içinde `addPostFrameCallback` ile (çevrimiçiyse) `_initAds()` -> `adConsentProvider.notifier.initialize()` tetiklenir. Ayrıca `didChangeAppLifecycleState(resumed)` (`main.dart:195-198`), `_retryStartupSequence()` (`main.dart:231`) ve `_onNetworkRestored()` (`main.dart:238`) içinde çağrılır.
   - `MainShell` ilk açılışta oturum yokken bile mount olduğu için, **uygulama içi herhangi bir yasal onay veya yaş beyanı beklenmeden** reklam/UMP başlatma akışı çalışır.
   - `MobileAds.instance.initialize()` çağrısı (`app/lib/core/ads/ad_service.dart:293-303`) UMP `canRequestAds == true` olduğunda çalışır.
2. **UMP (User Messaging Platform) kullanımı:**
   - **Mevcut**: `app/lib/core/ads/ad_service.dart:163-169,190-232,271-290,318-330` (`requestConsentInfoUpdate`, `loadAndShowConsentFormIfRequired`, `canRequestAds`, `getPrivacyOptionsRequirementStatus`, `showPrivacyOptionsForm`).
   - Ayarlar ekranındaki "Reklam Gizliliği Seçenekleri" yalnızca `privacyOptionsStatus == AdConsentPrivacyStatus.required` olduğunda görünür (`app/lib/features/settings/presentation/settings_screen.dart:71-72,314-336`). EEA/UK dışındaki Türkiye kullanıcılarında UMP formu genellikle tetiklenmediğinden `canRequestAds` doğrudan `true` döner ve KVKK kapsamında ayrı bir açık rıza alınmaz.
3. **`RequestConfiguration`, çocuk/yaş etiketleri, `npa`:**
   - `app/lib/core/ads/ad_service.dart:253-264`: `maxAdContentRating: MaxAdContentRating.t` (L255), `tagForChildDirectedTreatment: TagForChildDirectedTreatment.no` (L257), `tagForUnderAgeOfConsent: TagForUnderAgeOfConsent.no` (L259), `ConsentRequestParameters(tagForUnderAgeOfConsent: false)` (L273).
   - Kişiselleştirilmemiş reklam (`nonPersonalizedAds` / `npa`): **bulunamadı**; tüm reklam istekleri `const AdRequest()` kullanır (`ad_service.dart:366,443,538`).
4. **Ödüllü Reklam SSV Akışında Gönderilen Kimlik:**
   - `app/lib/core/ads/ad_providers.dart:409-435`: `POST /ads/start` (`ad_rewards_api_client.dart:217-238`) ile tek kullanımlık `token` alınır ve `showRewarded(userId: uid.trim(), customData: token)` çağrılır.
   - `app/lib/core/ads/ad_service.dart:632-641`: `ServerSideVerificationOptions(userId: userId, customData: customData)` ile **Firebase UID** ve sunucu oturum **token**'ı Google AdMob SSV sunucularına, oradan da `GET /ads/ssv` üzerinden KelimeVS sunucusuna gider.
5. **Ödüllü Reklam Butonlarının ve Banner'ların UI Konumları:**
   - **Ödüllü reklam butonları (4 ekran — hiçbiri `adConsentProvider.canRequestAds` kontrolü yapmıyor):**
     1. `app/lib/features/store/presentation/widgets/coins_tab_view.dart:71-72,99`
     2. `app/lib/features/store/presentation/widgets/energy_tab_view.dart:239,274`
     3. `app/lib/features/store/presentation/widgets/energy_depleted_bottom_sheet.dart:267,374`
     4. `app/lib/features/game/presentation/match_end_view.dart:1489-1493,1553`
   - **Banner reklamlar:**
     - `app/lib/core/ads/widgets/ad_banner_slot.dart:58-63` (`consent.isSdkInitialized && consent.canRequestAds` kontrolü mevcut).
     - Maç içi banner: `matchmaking_screen.dart:371-386`, `friend_reveal_screen.dart:85`, `match_screen.dart:174,575-591` (`_sdkReady` kontrolü `ad_service.dart:422` içinde).

---

### A.6 Analitik, Çökme Raporlama ve Performans İzleme
- **Yok** (`bulunamadı`). `firebase_analytics`, `firebase_crashlytics`, `firebase_performance`, `sentry`, `mixpanel`, `amplitude` paket veya çağrısı yoktur.

---

### A.7 Bildirimler (FCM / Yerel Bildirim)
- **Yok** (`bulunamadı`). `firebase_messaging`, `flutter_local_notifications`, `POST_NOTIFICATIONS` izni veya bildirim izin diyaloğu yoktur.

---

## B. Mevcut Yasal Arayüzün Durumu (`app/`)

### B.1 İlk Açılış Akışı ve Yasal Bildirimler
- Başlangıç akışı: `main()` (`app/lib/main.dart:40-65`) -> `KelimeVSApp` (`main.dart:74-129`, `GlobalMatchRequestOverlay` -> `FriendsNotificationOverlay` -> `GlobalOfflineBanner`) -> `SplashGate` (`app/lib/core/widgets/splash_gate.dart:33-171`) -> `MainShell` (`main.dart:144-472`).
- Oturum yoksa `MainShell.build()` (`main.dart:328-331`) `WelcomeScreen`'i gösterir.
- Ayrı bir ilk açılış yasal ekranı, onay kutusu (checkbox), Kullanım Koşulları bağlantısı veya yaş beyanı **bulunamadı**.
- Yalnızca `app/lib/features/auth/presentation/welcome_screen.dart:240-275` altında tıklanabilir pasif metin vardır: `"Devam ederek Gizlilik Politikası'nı kabul etmiş olursun."`

### B.2 Ayarlar, Profil ve Diğer Ekranlardaki Yasal Bağlantılar
- **URL kaynağı:** `app/lib/core/config/app_config.dart:20-27` (sabit değerler):
  - Gizlilik Politikası URL'si: `https://riestudio.com.tr/privacy/kelimevs` (L20-21)
  - Destek e-posta: `contact@riestudio.com.tr` (L24, konu `KelimeVS Destek` L27)
  - Kullanım Koşulları URL'si, KVKK Aydınlatma Metni URL'si, web veri/silme talebi URL'si: **bulunamadı**.
- **Ekranlar:**
  - `app/lib/features/settings/presentation/settings_screen.dart:245-339` ("Yasal ve Bilgilendirme"): `Gizlilik Politikası` (L261-284), `Üçüncü Taraf Lisansları` (L290-313), koşullu `Reklam Gizliliği Seçenekleri` (L314-336). Destek bölümünde `İletişim ve Destek` (L357-387). Ayarlar ekranında **Hesabı Sil** seçeneği **bulunamadı**.
  - `app/lib/features/profile/presentation/profile_screen.dart:332-347`: Hesabı Sil seçeneği profil sağ üst üç nokta menüsündedir.
  - `app/lib/features/auth/presentation/welcome_screen.dart:142-161,241-275`: Gizlilik Politikası bağlantısı.

### B.3 İstemci Hesap Silme Akışı
1. **Giriş noktası:** `app/lib/features/profile/presentation/profile_screen.dart:332-347,361-363` -> onay diyaloğu (`profile_screen.dart:410-454`).
2. **Çalıştırılan akış (`AuthNotifier.deleteAccount`, `app/lib/features/auth/application/auth_notifier.dart:294-356`):**
   - Google bağlıysa yeniden kimlik doğrulama: `reauthenticateGoogle()` (`auth_repository.dart:188-227`).
   - Sunucu isteği: `DELETE /me` (`profile_api_client.dart:554-575`; 200 veya 410 kabul edilir).
   - Firebase Auth silme: `user.delete()` (`auth_repository.dart:230-242`).
   - Yerel temizlik (`auth_notifier.dart:334-343`): `matchHistoryRepositoryProvider.clear()`, `objectionRepositoryProvider.clear()`, `profileProvider.notifier.clearNickname()` ve 7 Riverpod provider invalidate.
   - Oturum sıfırlama: `completeAccountDeletionAndReset()` (`auth_repository.dart:245-265`) -> `GoogleSignIn.instance.signOut()` (`disconnect()` değil) + `FirebaseAuth.instance.signOut()`.
   - Yönlendirme: `profile_screen.dart:463-476` SnackBar + `popUntil((route) => route.isFirst)` -> `WelcomeScreen`.
3. **İstemcide silinmeyen / atlanan veriler ve durumlar:**
   - `pending_ad_reward_claim_v1`, `pending_solo_match_submissions`, `kelimevs_blocked_bots`, `kelimevs_recent_bot_names` `SharedPreferences`'tan temizlenmez.
   - `presenceControllerProvider`, `matchRequestsProvider`, `userInboxClientProvider` `deleteAccount()` içinde invalidate edilmemiştir (`signOut()` ve `handleAccountDeletedElsewhere()` içinde mevcuttur).

### B.4 `AppStrings` Yasal Metinleri ve "Bot / Yapay Zeka / Alıştırma Maçı" İfadeleri
- **Dosya:** `app/lib/core/strings/app_strings.dart` (1078 satır).
- **Yasal/bilgilendirici metin blokları:**
  - Hesap silme: L476-492
  - Engelleme: L190-191, L494-564
  - Şikayet / raporlama: L789-800
  - Google profil fotoğrafı bilgilendirmesi: L779-787 (*"Google profil fotoğrafın diğer oyunculara görünür. İstersen buradan kapatıp hazır bir avatar kullanabilirsin."*)
  - Yasal ve reklam gizliliği: L845-853, destek: L898.
- **"bot", "yapay zeka", "alıştırma maçı", "hayalet", "ghost", "solo", "tek kişi" ifadeleri:** Kullanıcıya görünen üretim metinlerinde **bulunamadı**. Bot rakipler `app/lib/features/game/domain/bot/bot_opponent_names.dart:37-60` üzerinden misafir formatında (`M-100000..M-999999`) adlandırılmaktadır.

### B.5 Yaş ile İlgili Kontrol veya İfade
- Kullanıcı arayüzünde herhangi bir yaş kontrolü, doğum tarihi alanı veya yaş ifadesi **bulunamadı**.
- Kodda yalnızca AdMob SDK'ya gönderilen sabit değerler vardır: `app/lib/core/ads/ad_service.dart:257,259,273`.

### B.6 Oturum Açma Akışı ve Sunucuya Veri Aktarımı
- **Yöntemler:** Anonim misafir girişi (`FirebaseAuth.instance.signInAnonymously()`, `auth_repository.dart:164-170`), Google ile giriş (`GoogleSignIn.instance.authenticate()` + `signInWithCredential()`, `google_auth_service.dart:16-34`, `auth_repository.dart:130-161`) ve misafirden Google'a hesap bağlama (`linkWithCredential()`, `auth_repository.dart:89-127`).
- **Aktarım aşamaları:**
  1. Firebase Auth'a anonim oturum veya Google OAuth `idToken` (Google e-posta, ad, fotoğraf URL'si Firebase tarafında işlenir) gider.
  2. KelimeVS sunucusuna (`https://api.riestudio.com.tr`, `server_config.dart:7`) tüm HTTP istekleri `Authorization: Bearer <Firebase ID Token>` ve `X-App-Build` başlıklarıyla gider (`auth_http_executor.dart:116-132`, `app_build_info.dart:106`).
  3. Giriş sonrası `GET /me` (`profile_api_client.dart:409-418`) çağrılır; sunucu token içindeki `sub` (UID), `sign_in_provider` ve `picture` (Google profil fotoğrafı URL'si) bilgilerini okuyarak profili oluşturur/günceller.

---

## C. Sunucu Tarafı Veri Envanteri (`server/`)

### C.1 Kalıcı Depolanan Tablolar ve Alanlar

Altyapı (`server/wrangler.jsonc:10-80`): 6 adet SQLite/KV destekli Cloudflare Durable Object (`USER_PROFILE`, `FRIEND_DIRECTORY`, `LEADERBOARD`, `REPORT_STORE`, `MATCHMAKER`, `MATCH_ROOM`). KV, D1, R2, Queues veya Analytics Engine bağlaması **bulunamadı**. AB yargı bölgesi (`jurisdiction`) kısıtı **bulunamadı**. Gizli dosyalar `server/.dev.vars` ve `server/.ghost-session.json` mevcuttur, içerikleri okunmamıştır.

#### 1. `UserProfile` DO (`server/src/userProfile.ts`, SQLite, kullanıcı başına bir örnek)
| Tablo | Alanlar (Satırlar) | Kişisel Veri mi? | Amaç |
|---|---|---|---|
| `profiles` | `uid`, `nickname`, `coins`, `played`, `won`, `lost`, `created_at` (L621-629); `equipped_frame` (L741), `avatar_id` (L749), `use_google_photo` (L762), `google_photo_url` (L766), `photo_blocked` (L770), `photo_notice_seen` (L774), `energy` (L793), `energy_updated_at` (L800), `loss_streak` (L828), `correct_answers` (L835), `nickname_updated_at` (L842), `calendar_day_index` (L849), `last_calendar_claim_day_key` (L858), `is_guest` (L865), `is_system_nickname` (L872), `allow_match_requests` (L928), `current_streak` (L935), `max_streak` (L942), `achievements_initialized` (L949), `friend_code` (L955), `played_solo` (L961), `won_solo` (L968) | **Evet** (kimlik, takma ad, Google fotoğraf URL'si, arkadaş kodu, tercih ve oyun profili) | Temel kullanıcı profili, ekonomi, istatistik ve gizlilik ayarları |
| `user_achievements` | `id`, `unlocked_at`, `match_id`, `count` (L631-636, L978) | **Evet** (UID'ye bağlı davranış/başarım) | Başarım takibi |
| `daily_coins`, `daily_progress`, `daily_solo_matches` | Günlük sayaç/ekonomi sütunları (L639-642, L989-992, L1084-1094, L1148-1158) | **Evet** (UID'ye bağlı aktivite) | Günlük ödül/maç limitleri |
| `processed_matches` | `match_id`, `applied_at`, `outcome`, `coins_awarded` (L644-649) | **Evet** (maç sonuç geçmişi) | Ödül idempotency |
| `tombstone` | `uid`, `deleted_at` (L651-654) | **Evet** (`uid`, silme zamanı) | 24 saat boyunca silinen profilin yeniden oluşmasını engelleme |
| `blocked_users` | `id`, `blocked_uid`, `blocked_nickname`, `blocked_at` (L656-661) | **Evet** (sosyal engel ilişkisi + engellenen kişinin UID/takma adı) | Kullanıcı engel listesi |
| `powerup_purchases`, `owned_items`, `energy_spends`, `energy_purchases`, `economy_ledger` | Sanal ekonomi işlem ve envanter kayıtları (L663-692, L1071-1079) | **Evet** (UID'ye bağlı sanal işlem geçmişi) | Oyun içi ekonomi ve denetim izi |
| `ad_rewards_daily`, `processed_ad_rewards`, `ad_sessions`, `processed_ssv_transactions`, `ad_match_claims` | `uid`, `token`, `placement`, `ssv_transaction_id`, zaman damgaları (L694-731, L810-820) | **Evet** (reklam izleme geçmişi, AdMob SSV işlem kimliği) | Ödüllü reklam limit ve SSV doğrulama |
| `nickname_changes` | `id`, `changed_at` (L898-901) | **Evet** (aktivite zaman damgası) | 24 saatlik takma ad değiştirme hız limiti |
| `daily_objections` | `day_key`, `objection_key` (SHA-256 özeti), `created_at` (L994-999; `objections.ts:73-89`) | **Takma adlı / hız limiti** (ham kelime yok) | Günlük itiraz kotası |
| `solo_tickets` | `ticket_id`, `match_id`, `issued_at`, `expires_at`, `used` (L1001-1007) | **Evet** (solo oturum) | Solo maç doğrulama |
| `incoming_requests`, `outgoing_requests`, `match_request_cooldowns`, `match_request_rate_limits`, `user_presence` | Karşı tarafın `uid`, `nickname`, `photo_url`, çevrimiçi/meşgul durumu (L1029-1069, L1169-1181) | **Evet** (etkileşim, profil fotoğrafı URL'si, çevrimiçi durum) | Maç istekleri ve çevrimiçi durum |
| `friends`, `friend_requests_in`, `friend_requests_out`, `friend_request_cooldowns`, `friend_request_rate_limits`, `friend_code_attempts` | Arkadaş/istek tarafının `uid`, `nickname`, `photo_url`, galibiyet sayısı, zaman damgaları (L1096-1139) | **Evet** (sosyal grafik, fotoğraf URL'si) | Arkadaş listesi, istekler ve hız limitleri |

#### 2. Diğer Durable Object'ler
- **`FriendDirectory` (`server/src/friendDirectory.ts:100-106`):** `friend_codes` (`code`, `uid`, `created_at`) — **Evet** (`uid` <-> kalıcı arkadaş kodu eşleşmesi).
- **`Leaderboard` (`server/src/leaderboard.ts:94-150`):**
  - `week_wins` (`week_key`, `uid`, `nickname`, `wins`, `losses`, `reached_at`, `frame`, `avatar_id`, `photo_url`) — **Evet** (haftalık sıralama).
  - `pair_wins` (`week_key`, `winner_uid`, `loser_uid`, `count`) — **Evet** (çift kazanma limiti).
  - `processed_matches` (`match_id`, `processed_at`) — **Dolaylı**.
- **`ReportStore` (`server/src/reportStore.ts:187-235`):**
  - `reports` (`id`, `reporter_uid`, `reported_uid`, `match_id`, `reason`, `reported_nickname`, `answers_json`, `created_at`, `details` [300 karaktere kadar serbest metin]) — **Evet** (şikayet/moderasyon).
  - `objections` ve `objection_display_variants` (L204-226) — **Hayır** (UID veya matchId içermez, anonim toplu sayaçtır, L683-684).
- **`Matchmaker` (`server/src/matchmaker.ts`, DO KV):**
  - `queue` (`uid`, `name`, `frame`, `avatarId`, `photoUrl`, `joinedAt`, `blockedUids`, L31-41,187,321) — **Evet**.
  - `friend_rooms` (ev sahibi/katılan `uid`, ad, fotoğraf URL'si, L133-151,191,1286) — **Evet**.
  - `pending_energy_refunds` (`uid`, `matchId`, `amount`, L23-29,205,1087) — **Evet**.
  - *(Yalnızca bellekte, kalıcı değil)* `failedAttemptsByIp` (`cf-connecting-ip`/`x-forwarded-for`, L179,222-225,1295-1352) ve WebSocket hibernation etiketi `ip:${ip}` (L240) — **Evet (geçici IP)**.
- **`MatchRoom` (`server/src/matchRoom.ts:90-119,196,2199`, DO KV):**
  - `roomData` (`p1`/`p2` `uid`, `name`, `photoUrl`, `engineState` içindeki ham kelime tahminleri `rawInput`/`displayText` [`storage.ts:25-45`], skorlar) — **Evet**.

---

### C.2 Saklama Süreleri ve Temizleme (Prune / TTL / Alarm)

**Otomatik silinen veriler:**
- `MatchRoom.roomData`: Maç bitiminden **10 dakika** sonra `alarm()` -> `deleteAll()` (`scheduler.ts:45,54`; `matchRoom.ts:885-886,1079`).
- `Matchmaker.friend_rooms`: **5 dakika** (`matchmaker.ts:381-386,451,1036-1058`); bellekteki IP hız limiti **1 dakika**, UID hız limiti **1 saat** (`matchmaker.ts:1295-1335`).
- `UserProfile.tombstone` ve DO'nun tamamı: `deleteProfile()` sonrası **24 saat** içinde `alarm()` -> `deleteAll()` (`userProfile.ts:1329-1356`).
- `UserProfile` maç istekleri: 45 sn bekleme + bitişten **5 dakika** sonra (`userProfile.ts:1358-1378`); hız limiti **1 dakika** (L1387-1390).
- `UserProfile` arkadaşlık istekleri: **30 gün** (`friendDirectory.ts:39,47`; `userProfile.ts:7647-7660`); cooldown/hız limiti **24 saat**, kod denemesi **1 saat** (L7650-7672).
- `UserProfile.economy_ledger`: **90 gün** (aktivite sırasında günde en fazla 1 kez, `userProfile.ts:1235-1244`).
- `UserProfile.processed_matches` & `processed_ad_rewards`: Son **100 kayıt** (`userProfile.ts:2248-2253,7412-7417`).
- `UserProfile.daily_progress`, `daily_solo_matches`, `powerup_purchases`, `processed_ssv_transactions`, `ad_rewards_daily`: **7 gün** (tembel temizleme — yalnızca kullanıcı aktifse çalışır, `userProfile.ts:2374-2380,2806-2810,3227-3231,7059-7063,7419-7423`).
- `UserProfile.ad_sessions`: `2 * tokenTtlSeconds` (`userProfile.ts:6955-6958`); `nickname_changes`: **24 saat** (L1893-1897); `daily_objections`: **1 gün** (L7605-7608); `solo_tickets` (`used = 1` olanlar): **30 gün** (L2801-2805).
- `Leaderboard`: `week_wins` ve `pair_wins` **8 hafta**, `processed_matches` **14 gün** (`leaderboard.ts:169-183,661-666`).
- `ReportStore`: `reports` **90 gün** (`reportStore.ts:323,668-673,1035-1042`); `objections` **90 gün** veya en fazla 10.000 kayıt (`reportStore.ts:952-1033`).

**Hiç otomatik silinmeyen (hesap silinene kadar süresiz saklanan) veriler:**
- `UserProfile`: `profiles`, `user_achievements`, `owned_items`, `friends`, `blocked_users`, `daily_coins`, `energy_spends`, `energy_purchases`, `ad_match_claims` ve `used = 0` kalan `solo_tickets` kayıtları (`userProfile.ts:621-731,1096-1105,2803`). Ayrıca kullanıcı pasif kalırsa tembel temizleme (lazy prune) tabloları da süresiz kalır.
- `FriendDirectory.friend_codes` (`friendDirectory.ts:101-106`).

---

### C.3 Sunucu Hesap Silme Akışı (`DELETE /me`) ve Kalan Veriler

`server/src/index.ts:1599-1674` sırasıyla şunları yapar:
1. `Matchmaker.removeFromQueue(uid)` (`matchmaker.ts:360-379`): Kuyruk ve açık arkadaş odaları temizlenir, WS `4001` ile kapatılır.
2. `Leaderboard.deleteUserData(uid)` (`leaderboard.ts:316-328`): Tüm haftalardaki `week_wins` ve `pair_wins` satırları silinir.
3. Karşı kullanıcıların `UserProfile.clearRelationshipWith(uid)` (`index.ts:1629-1645`, `userProfile.ts:8929-8960`): `friends` kaydı silinir, bekleyen arkadaşlık istekleri `'cancelled'` yapılır.
4. `FriendDirectory.deleteByUid(uid)` (`friendDirectory.ts:176-181`): Arkadaş kodu silinir.
5. `ReportStore.clearDetailsByReporter(uid)` (`reportStore.ts:596-617`): Şikayet edenin `details` alanı `NULL` yapılır, satır korunur.
6. `UserProfile.deleteProfile(uid)` (`userProfile.ts:1262-1333`): 31 tablonun tamamı `DELETE FROM` ile boşaltılır, 24 saatlik `tombstone` yazılır, `/ws/user` kapatılır ve 24 saat sonra `ctx.storage.deleteAll()` çalışır (`accountDeletionCompliance.test.ts:170-714` ile test edilmiştir).

**Atlanan / Kalan Veriler:**
1. **Firebase Auth hesabı sunucudan silinmez:** `server/src/` içinde Firebase Identity Toolkit / Admin Auth `accounts:delete` çağrısı **bulunamadı**; silme tamamen istemciye bırakılmıştır.
2. **`ReportStore.reports` (90 güne kadar):** Silinen kullanıcı `reporter_uid` ise `reporter_uid` ve `match_id` kalır; `reported_uid` ise **hiçbir alan silinmez/anonimleştirilmez** (`reported_uid`, `reported_nickname`, `answers_json`, `details` 90 gün kalır ve `GET /admin/reports` [`index.ts:2897-2950`] bunları döndürmeye devam eder).
3. **Diğer kullanıcıların `blocked_users` tablosu:** Başka bir kullanıcı silinen hesabı engellediyse, o kullanıcının `blocked_users` tablosunda `blocked_uid` ve `blocked_nickname` süresiz kalır (`userProfile.ts:656-661`).
4. **Diğer kullanıcıların `friend_requests_in` / `friend_requests_out` tabloları:** `clearRelationshipWith()` satırı silmek yerine `status = 'cancelled'` yapar (`userProfile.ts:8937-8944`); silinen kullanıcının `uid`, `nickname`, `photo_url` bilgileri 30 güne kadar karşı DO'da kalır.
5. **Devam eden `MatchRoom`:** Aktif maç varsa bitip 10 dakikalık temizleme alarmı çalışana kadar `roomData` saklanır (`matchRoom.ts:885-886`).
6. **`Matchmaker.pending_energy_refunds`:** `DELETE /me` sırasında doğrudan silinmez.
7. **Hata yutma:** `index.ts:1614-1665` içindeki alt servis (Leaderboard, FriendDirectory, ReportStore, karşı UserProfile) hataları yakalanıp yoksayılır ve yine de `200 OK` döner; tekrar deneme kuyruğu yoktur.

---

### C.4 Sunucu Loglaması

`server/wrangler.jsonc:77-79` üzerinde `"observability": { "enabled": true }` açıktır; tüm `console.*` çıktıları Cloudflare Workers Logs'a yazılır.
- **Doğrudan kişisel veri (`uid`) loglanan yerler (5 nokta):**
  1. `server/src/matchmaker.ts:1126`: `console.error('Giving up on energy refund after 10 attempts:', item)` (`item.uid` içerir)
  2. `server/src/matchmaker.ts:1201`: `console.error(\`issueSoloTicket failed for uid ${item.uid}:\`, err)`
  3. `server/src/matchRoom.ts:1485`: `console.error(\`spendCoins failed for uid ${uid}:\`, errMsg)`
  4. `server/src/matchRoom.ts:1709`: `console.error(\`spendCoins failed for uid ${uid}:\`, errMsg)`
  5. `server/src/matchRoom.ts:1920`: `console.error('refundPowerup transient error for uid:', item.uid, err)`
- **Loglanmadığı doğrulanan veriler:** İstemci IP adresi (`cf-connecting-ip`/`x-forwarded-for`), e-posta, takma ad, `photoUrl`, kimlik doğrulama token'ı, şikayet serbest metni (`details`), itiraz kelimeleri ve maç tahminleri herhangi bir `console.*` çağrısında loglanmamaktadır. `contentDiagnostics.ts:100-145` e-posta ve JWT'leri aktif olarak maskeler.

---

### C.5 Dış Servisler ve Yurt Dışına Veri Aktarım Noktaları

| Servis / Sağlayıcı | Kod Konumu | Aktarılan Kişisel Veri | Yurt Dışı Aktarım |
|---|---|---|---|
| **Cloudflare Workers & Durable Objects (Global / ABD)** | `server/wrangler.jsonc:10-80` | C.1'deki tüm kalıcı veriler, HTTP/WS üst verileri (IP), Observability logları (`uid` içeren 5 hata logu dahil) | **EVET (Yurt dışı)** — AB yargı bölgesi kısıtı yok |
| **Google Firebase Authentication (ABD / Global)** | İstemci: `firebase_auth` + `google_sign_in`; Sunucu: `server/src/auth.ts:34-35,143` (JWK doğrulama) | İstemciden Google/Firebase'e UID, OAuth `idToken`, e-posta, ad, fotoğraf URL'si, IP. Sunucu dışarı kullanıcı verisi göndermez, yalnızca genel JWK anahtarlarını çeker. | **EVET (Yurt dışı)** |
| **Google AdMob & SSV (ABD / Global)** | İstemci: `ad_service.dart:632-641`; Sunucu: `server/src/adSsv.ts:1-2,180`, `index.ts:1149-1190` | İstemci AAID, IP, cihaz/etkileşim verileri ve ödüllü reklamda `user_id` (Firebase UID) + `custom_data` token'ını Google'a gönderir; Google SSV callback ile sunucuya geri iletir. | **EVET (Yurt dışı)** |
| **Google User Content (`*.googleusercontent.com`)** | `server/src/photoUrl.ts:15-56`, `auth.ts:324-329` | Sunucu görseli çekmez; yalnızca Google profil fotoğrafı URL'sini saklar ve istemcilere iletir. İstemciler görseli Google CDN'den çeker. | **EVET (Yurt dışı)** |
| **Google OAuth2 & Firebase RTDB (`europe-west1`)** | `server/src/content/serviceAccountAuth.ts:27,277`, `realtimeDbContentProvider.ts:348-519`, `wrangler.jsonc:100` | **Son kullanıcı kişisel verisi aktarılmaz** (yalnızca soru havuzu ve içerik sürümü okunur). | Altyapı yurt dışı, kişisel veri yok |

---

### C.6 Başka Oyunculara Açık Görünen Veriler

| Uç / Kanal | Satırlar | Gösterilen Alanlar | Kim Görebilir | Gizlilik / Engelleme Kontrolü |
|---|---|---|---|---|
| `GET /users/:uid/public` | `index.ts:2463-2556`, `userProfile.ts:1553-1628` | `uid`, `nickname`, `equippedFrame`, `avatarId`, `photoUrl`, `stats` (`played`, `won`, `lost`, `winRate`), `isBlocked`, `isGuest`, `achievements`, `friendshipStatus` | `uid` bilen **herhangi bir oturumlu kullanıcı** | Silinmişse `410`. `useGooglePhoto=false` veya `photoBlocked=true` ise `photoUrl: null`. Engelleme kamu profilini gizlemez. |
| `GET /leaderboard` | `index.ts:1677-1699`, `leaderboard.ts:505-659` | İlk 100 oyuncu: `rank`, `uid`, `nickname`, `wins`, `frame`, `avatarId`, `photoUrl` | **Tüm oturumlu kullanıcılar** | `wins > 0` ve takma adı olanlar listelenir; fotoğraf tercihi/engeli senkronize edilir. |
| `GET /friends` | `index.ts:1954-2155`, `userProfile.ts:120-151` | Arkadaş/istek tarafının `uid`, `nickname`, `avatarId`, `photoUrl`, `frame`, `wins` | **Arkadaşlar / istek tarafları** (misafirlere kapalı) | Engelleme arkadaşlığı ve istekleri temizler; kod sorgusu saatte 10 ile sınırlı. |
| `WS /ws/matchmaking` & `WS /ws/match/:matchId` | `matchmaker.ts:498-560`, `storage.ts:101-117,200-286` | `opponentUid`, `opponentName`, `opponentFrame`, `opponentAvatarId`, `opponentPhotoUrl`, skorlar, kelime tahminleri | **Eşleşilen rakip** | Karşılıklı `blockedUids` eşleşmeyi engeller; tahminler küfür filtresinden geçer (`maskInappropriateText`, `storage.ts:108`). |
| `WS /ws/user` | `protocol.ts:252-332`, `userProfile.ts:5055-5453` | Maç/arkadaş/oda isteği gönderenin `uid`, `nickname`, `avatarId`, `photoUrl`, `frame` | **Hedef kullanıcı** | `allow_match_requests` ayarı; engellenen kişiye engel bilgisini sızdırmamak için genel `offline` hatası döner (`userProfile.ts:5086-5112`). |

---

### C.7 Yönetici (Admin) Uçları

- **Yetkilendirme:** Üretim uçlarında `Authorization: Bearer <token>` sabit zamanlı XOR karşılaştırması ile `env.ADMIN_TOKEN` üzerinden doğrulanır (`server/src/index.ts:110-122`). Geliştirme amaçlı 2 liderlik ucu yalnızca `ALLOW_DEV_AUTH === 'true'` ile açıktır (`index.ts:3649-3723`).
- **Kişisel veri döndüren / değiştiren uçlar:**
  - `GET /admin/reports` (`index.ts:2897-2950`): Şikayet kayıtları (`reporterUid`, `reportedUid`, `reportedNickname`, `answers`, `details`, `photoBlocked`).
  - `POST /admin/users/:uid/photo-block` (`index.ts:2953-3016`): `photo_blocked` bayrağını günceller.
  - `GET /admin/photo-reports` (`index.ts:3019-3113`) ve `DELETE /admin/photo-reports/:uid` (`index.ts:3116-3149`): Fotoğraf şikayet özeti (`uid`, `nickname`, `photoUrl`, sayaçlar).
  - `GET /admin/user-reports` (`index.ts:3152-3267`) ve `DELETE /admin/user-reports/:uid` (`index.ts:3270-3319`): Kullanıcı şikayet özeti ve son 10 `otherDetails` serbest metni.
  - `POST /admin/grant` (`index.ts:3520-3591`) ve `GET /admin/ledger` (`index.ts:3594-3646`): Kullanıcının jeton/enerji/çerçeve ve `economy_ledger` kayıtları.
  - `GET / DELETE /admin/objections` (`index.ts:3413-3517`): Anonim toplulaştırılmış veridir, kişisel veri içermez.

---

### C.8 Yaş, Ülke, Dil ve Çocuk Koruması Alanları
- **Bulunamadı.** `server/src/` içinde yaş, doğum tarihi, ülke (`cf.country`), dil/yerel ayar, çocuk koruması veya yasal onay sürüm/zaman damgası alanı yoktur.

---

## D. Google Play Data Safety Çıkarım Tablosu

| Veri Türü (Google Play Kategorisi) | Toplanıyor mu? | Paylaşılıyor mu? (Kime) | Zorunlu / İsteğe Bağlı | Amaç | Uygulama İçinde Silinebiliyor mu? |
|---|---|---|---|---|---|
| **Kullanıcı Kimlikleri (Firebase UID, Arkadaş Kodu)** | Evet | Evet — Google Firebase Auth (kimlik), Google AdMob SSV (ödüllü reklam doğrulama için `user_id`), Cloudflare (barındırma) | Zorunlu (UID) / İsteğe bağlı (arkadaş kodu yalnızca Google hesabında) | Uygulama işlevselliği, hesap yönetimi, dolandırıcılık önleme | Kısmen — `DELETE /me` profili siler; ancak `ReportStore.reports` (90 gün), karşı taraf `blocked_users` ve sunucu hata loglarındaki `uid` kalabilir |
| **Ad / Takma Ad (Nickname)** | Evet | Hayır (barındırma için Cloudflare'de işlenir; diğer oyunculara uygulama içinde görünür) | İsteğe bağlı (misafirlerde sistem üretimi `M-####`, Google'da kullanıcı seçimi) | Uygulama işlevselliği, sosyal özellikler | Kısmen — Profil ve liderlikten silinir; ancak karşı tarafın `blocked_users`, iptal edilen arkadaşlık istekleri (30 gün) ve `ReportStore` (90 gün) içinde kalabilir |
| **E-posta Adresi** | Evet (yalnızca Google ile girişte Firebase Auth tarafından) | Hayır (yalnızca Google / Firebase Auth üzerinde tutulur; KelimeVS sunucusu saklamaz) | İsteğe bağlı (Google ile giriş seçilirse) | Hesap yönetimi, kimlik doğrulama | Evet — İstemci `user.delete()` ile Firebase Auth'tan silinir *(doğrulanmalı: web üzerinden silme eklendiğinde sunucu tarafı silme gerekir)* |
| **Fotoğraflar (Google Profil Fotoğrafı URL'si)** | Evet (Google ile girişte) | Hayır (Cloudflare'de URL saklanır, görsel Google CDN'den çekilir; diğer oyunculara gösterilir) | İsteğe bağlı (`useGooglePhoto` kapatılabilir) | Uygulama işlevselliği, profil kişiselleştirme | Kısmen — Profil ve liderlikten silinir; iptal edilen arkadaşlık isteklerinde 30 güne kadar URL kalabilir |
| **Kullanıcı İçeriği (Şikayet "Diğer" metni, kelime tahminleri, itirazlar)** | Evet | Hayır (Cloudflare üzerinde işlenir) | İsteğe bağlı (şikayet/itiraz) / Zorunlu (maç tahmini) | Uygulama işlevselliği, güvenlik ve moderasyon | Kısmen — Şikayet edenin `details` metni silinir; şikayet edilenin `answers_json` ve ona yönelik `details` 90 gün kalır. İtirazlar anonimdir. |
| **Uygulama Etkinliği (Maç istatistikleri, başarımlar, sanal ekonomi, reklam etkileşimi)** | Evet | Evet — Reklam gösterim/tıklama verileri Google AdMob SDK tarafından toplanır/paylaşılır | Zorunlu (oyun içi) / İsteğe bağlı (ödüllü reklam) | Uygulama işlevselliği, reklamcılık, dolandırıcılık önleme | Evet (`UserProfile` ve `Leaderboard` silinir; AdMob tarafındaki veriler Google politikasına tabidir — *doğrulanmalı*) |
| **Cihaz veya Diğer Kimlikler (Android Reklam Kimliği / AAID, Firebase Installations ID)** | Evet | Evet — Google AdMob (`google_mobile_ads` + `AD_ID` izni) ve Google Firebase | Zorunlu (mevcut kodda rızasız başlıyor) | Reklamcılık ve pazarlama, dolandırıcılık önleme | Hayır (Google / cihaz reklam kimliği sıfırlama ayarlarına bağlı — *doğrulanmalı*) |
| **Yaklaşık Konum / IP Adresi** | Evet (geçici) | Evet — Google AdMob SDK (reklam hedefleme/coğrafi sunum), Cloudflare (ağ yönlendirme & geçici hız limiti) | Zorunlu | Güvenlik/hız limiti, reklamcılık | Hayır (geçici; sunucuda kalıcı IP tablosu yok; Cloudflare/AdMob log tutma süreleri — *doğrulanmalı*) |
| **Çökme Kayıtları / Tanılama / Performans** | Hayır (`app/` içinde SDK yok; sunucu hata logları Cloudflare'de) | Hayır *(doğrulanmalı: Google Play Console otomatik ANR/crash raporları hariç)* | Yok | Yok | Uygulanamaz |
| **Finansal Bilgiler / Ödeme** | Hayır (gerçek para / IAP **bulunamadı**) | Hayır | Yok | Yok | Uygulanamaz |

---

## E. Boşluk ve Risk Listesi

1. **İlk açılış yasal ekranı yok / eksik — Öncelik: `Yüksek`**
   - **Gerekçe:** KVKK m. 10 (Aydınlatma Yükümlülüğü) gereği veri işleme başlamadan önce açık bir aydınlatma yapılmalıdır. Mevcut durumda yalnızca `WelcomeScreen` altında pasif Gizlilik Politikası metni vardır (`welcome_screen.dart:240-275`); Kullanım Koşulları bağlantısı/onayı, KVKK Aydınlatma Metni ve sürüm/zaman kaydı yoktur.
2. **Reklam başlatma ve rıza sırası — Öncelik: `Yüksek`**
   - **Gerekçe:** `MainShell.initState` (`main.dart:174-176`) uygulama ilk açıldığında yasal aydınlatma ve rıza beklenmeden UMP + `MobileAds.instance.initialize()` akışını başlatır. Türkiye kullanıcılarında UMP genelde rıza sormadan geçtiği için AAID ve cihaz verileri açık rıza olmadan Google AdMob'a (yurt dışına) aktarılır. Ayrıca 4 ödüllü reklam UI noktası `canRequestAds` kontrolü yapmamaktadır (`coins_tab_view.dart:71`, `energy_tab_view.dart:239`, `energy_depleted_bottom_sheet.dart:267`, `match_end_view.dart:1489`).
3. **Hesap silmede kalan veri — Öncelik: `Yüksek`**
   - **Gerekçe:** `DELETE /me` sonrası (a) Firebase Auth hesabı sunucudan silinmemekte, (b) `ReportStore.reports` içinde şikayet edilenin `reported_uid`, `reported_nickname`, `answers_json` ve `details` verileri 90 gün kalmakta ve `GET /admin/reports` ile erişilebilmekte (`index.ts:2897-2950`), (c) başka kullanıcıların `blocked_users` tablosunda silinen kişinin `uid`/`nickname` bilgisi süresiz kalmakta (`userProfile.ts:656-661`), (d) iptal edilen arkadaşlık istekleri 30 gün boyunca karşı DO'da `nickname`/`photo_url` tutmakta (`userProfile.ts:8937-8944`), (e) istemcide `pending_ad_reward_claim_v1`, `pending_solo_match_submissions`, `kelimevs_blocked_bots` temizlenmemektedir.
4. **Saklama süresi belirsiz veri — Öncelik: `Orta`**
   - **Gerekçe:** KVKK m. 4 ve m. 7 gereği her veri kategorisinin tanımlı saklama ve imha süresi olmalıdır. Pasif kullanıcıların `profiles`, `friends`, `blocked_users`, `daily_coins`, `energy_spends`, `energy_purchases`, `ad_match_claims`, kullanılmamış `solo_tickets` ve `FriendDirectory.friend_codes` kayıtları için otomatik süre/temizleme yoktur; tembel temizlenen tablolar da kullanıcı giriş yapmadıkça süresiz kalır.
5. **Log ve serbest metin riskleri — Öncelik: `Orta`**
   - **Gerekçe:** `wrangler.jsonc:77-79` observability açıkken 5 `console.error` satırı doğrudan `uid` loglamaktadır (`matchmaker.ts:1126,1201`, `matchRoom.ts:1485,1709,1920`). Ayrıca şikayet "Diğer" serbest metni (`reports.details`, 300 karakter) kullanıcıların üçüncü kişilere ait kişisel veri (telefon, isim, hakaret vb.) yazmasına açıktır ve 90 gün saklanır.
6. **Yurt dışına aktarım noktaları — Öncelik: `Yüksek`**
   - **Gerekçe:** Cloudflare Workers/DO (AB kısıtı yok), Google Firebase Auth, Google AdMob (AAID + SSV `user_id`) ve Google CDN üzerinden kişisel veriler yurt dışına aktarılmaktadır. KVKK m. 9 (2024 değişikliği: yeterlilik kararı, standart sözleşme veya arızi/açık rıza şartları) kapsamında Aydınlatma Metni'nde açıkça belirtilmesi ve hukuki dayanağın (standart sözleşme / açık rıza) kurulması zorunludur.
7. **Yaş / çocuk ile ilgili eksikler — Öncelik: `Yüksek`**
   - **Gerekçe:** Uygulamada yaş doğrulama/beyan mekanizması yoktur; buna rağmen AdMob yapılandırması tüm kullanıcılar için sabit `tagForChildDirectedTreatment: no` ve `tagForUnderAgeOfConsent: no` göndermektedir (`ad_service.dart:257,259,273`). Google Play Aile Politikası ve KVKK kapsamında çocuk kullanıcıların hedefli reklama maruz kalması ciddi politika/uyum riskidir.
8. **Web üzerinden silme talebi için gereken veri (kullanıcı doğrulaması) — Öncelik: `Orta`**
   - **Gerekçe:** Google Play hesap silme politikası, uygulama dışından (web sayfasından) hesap silme talebi yapılabilmesini zorunlu kılar.
   - **Doğrulama analizi:**
     - *Google ile bağlı hesaplar:* En güvenli yol, web sayfasında Firebase Web Auth ("Google ile Giriş Yap") ile oturum açtırıp alınan Firebase ID Token ile doğrudan `DELETE /me` çağırmak ve ardından Firebase Auth kaydını silmektir (sunucuda `ServiceAccountTokenProvider` [`serviceAccountAuth.ts`] mevcut olduğundan sunucu tarafında Identity Toolkit `accounts:delete` eklenmesi de mümkündür).
     - *Misafir (anonim) hesaplar:* E-posta veya Google kimliği olmadığından web üzerinden kimlik doğrulaması yapılamaz; ya uygulama içi "Hesabı Sil" yönlendirmesi yapılmalı ya da destek talebi için kullanıcıya Ayarlar ekranında kopyalanabilir bir **Destek/Hesap Kimliği (UID)** ve doğrulama yöntemi sunulmalıdır (yalnızca takma ad veya arkadaş kodu sahiplik kanıtı için yetersizdir).

---

## F. Uygulama Tarafı Uygulama Önerisi (Kod Yazmadan Plan)

### 1. Mevcut Mimariye Uygun Yerleşim
- **Routing / Kök Yapı:** Uygulamada `go_router` yoktur; kök ekran geçişleri `MainShell.build()` (`app/lib/main.dart:274-471`) içinde Riverpod state koşullu render ile yönetilir (`SplashGate` -> `MainShell`).
- **Önerilen Kapı Sırası (`MainShell.build()` içinde):**
  1. Çevrimdışı başlangıç kontrolü (`OfflineSplashScreen` — `main.dart:306-326`)
  2. **İlk Açılış Yasal Karşılama Ekranı (`LegalOnboardingScreen`)** — `legalConsentProvider.needsLegalAcceptance == true` ise gösterilir (`WelcomeScreen` ve ana uygulamadan **önce**; böylece mevcut oturumlu kullanıcılar sürüm güncellemesinde de buradan geçer).
  3. **İsteğe Bağlı Reklam Rıza Ekranı (`AdConsentScreen`)** — `legalConsentProvider.needsAdConsentPrompt == true` ise gösterilir (yalnızca `AdConfig.isAdsEnabled == true` iken).
  4. Mevcut akış: `!authState.isAuthenticated` -> `WelcomeScreen`, ardından profil yükleme -> `OnboardingNicknameScreen` / Ana `Scaffold`.
- **Reklam Başlatma Sırası:**
  - `MainShell.initState` (`main.dart:174-176`), `didChangeAppLifecycleState` (L195-198), `_retryStartupSequence` (L231) ve `_onNetworkRestored` (L238) içindeki `_initAds()` çağrıları **yalnızca** `legalConsent.hasAcceptedCurrentLegal && legalConsent.adConsentGranted == true` olduğunda çalıştırılmalıdır.
  - Kullanıcı reklam rızasını reddederse veya Ayarlar'dan geri alırsa: `MobileAds.instance.initialize()` çağrılmaz (daha önce başlatıldıysa `adConsentProvider` durumu `canRequestAds: false` yapılır, banner dispose edilir ve yeni reklam yüklenmez), 4 ödüllü reklam UI noktası gizlenir.

### 2. Yeni Oluşturulacak Ekranlar ve Servisler
| Yeni Dosya (Öneri) | Sorumluluk |
|---|---|
| `app/lib/core/legal/legal_consent_state.dart` | `LegalConsentState` modeli (`acceptedTermsVersion`, `acceptedAtIso`, `ageConfirmed13Plus`, `adConsentDecision`: `unset \| granted \| declined`, `adConsentUpdatedAtIso`, `currentTermsVersion` sabiti). |
| `app/lib/core/legal/legal_consent_repository.dart` | `SharedPreferences` okuma/yazma (çıkış/hesap silmede temizlenmeyecek cihaz-düzeyi anahtarlar veya hesap silmede sıfırlanacak politika kararı; aşağıda risk notuna bakınız). |
| `app/lib/core/legal/legal_consent_provider.dart` | `NotifierProvider<LegalConsentNotifier, LegalConsentState>` — başlangıçta yerel durumu yükler, belge sürümü değiştiyse `needsLegalAcceptance = true` döner; reklam tercihini günceller ve `adConsentProvider` ile senkronize eder. |
| `app/lib/features/legal/presentation/legal_onboarding_screen.dart` | Tek karşılama ekranı: kısa bilgilendirme + tıklanabilir **"Aydınlatma Metni / Gizlilik Politikası"** bağlantısı (onay kutusuz) + `GameCheckbox` ile **"Kullanım Koşulları'nı okudum ve kabul ediyorum"** + `GameCheckbox` ile **"13 yaşını doldurdum"** + her iki kutu işaretlenmeden pasif olan `PrimaryButton("Devam Et")`. Mevcut `AppColors`, `AppTextStyles`, `GameCheckbox`, `PrimaryButton` kullanılır. |
| `app/lib/features/legal/presentation/ad_consent_screen.dart` | Ayrı, isteğe bağlı reklam rızası ekranı: reklamların ve ödüllü reklamların ne sağladığına dair sade açıklama; eşit görsel ağırlıkta **"Kabul Et"** ve **"Reddet"** butonları; reddedilirse reklamların başlamayacağı ve ödüllü reklamların gizleneceği, Ayarlar'dan değiştirilebileceği bilgisi. |

### 3. Değişecek Mevcut Dosyalar
| Mevcut Dosya | Yapılacak Değişiklik |
|---|---|
| `app/lib/core/config/app_config.dart` | `termsOfUseUrl`, `kvkkNoticeUrl` (veya birleşik `privacyAndKvkkUrl`) ve `currentLegalVersion` sabitleri eklenir. |
| `app/lib/core/strings/app_strings.dart` | İlk açılış yasal ekranı, reklam rızası ekranı ve Ayarlar "Yasal" bölümü metinleri eklenir; `WelcomeScreen` altındaki pasif `"Devam ederek... kabul etmiş olursun"` metni yeni akışla uyumlu hale getirilir. |
| `app/lib/main.dart` | `MainShell.initState` ve yaşam döngüsü kancalarında `_initAds()` yasal onay + reklam rızasına bağlanır; `MainShell.build()` içine `LegalOnboardingScreen` ve `AdConsentScreen` kapıları eklenir. |
| `app/lib/core/ads/ad_providers.dart` & `ad_service.dart` | Kullanıcı reklam rızasını Ayarlar'dan geri aldığında (`revokeAdConsent`) yüklü banner/rewarded reklamları temizleyip `canRequestAds = false` durumuna geçiren metot eklenir. |
| `app/lib/features/store/presentation/widgets/coins_tab_view.dart`, `energy_tab_view.dart`, `energy_depleted_bottom_sheet.dart`, `app/lib/features/game/presentation/match_end_view.dart` | 4 ekranda ödüllü reklam butonunun görünürlük koşuluna `adConsent.canRequestAds && legalConsent.adConsentGranted` şartı eklenir (rıza yoksa tamamen gizlenir). |
| `app/lib/features/settings/presentation/settings_screen.dart` | "Yasal" bölümü güncellenir: **Aydınlatma Metni**, **Gizlilik Politikası**, **Kullanım Koşulları**, **Reklam Tercihi** (Switch/diyalog — rıza ver/geri al + varsa UMP seçeneği), **Üçüncü Taraf Lisansları** ve **Hesabı Sil** (oturum açıksa; mevcut `ProfileScreen` hesap silme diyaloğu ortak bir yardımcıya çıkarılabilir). |
| `app/lib/features/auth/presentation/welcome_screen.dart` | Alt kısımdaki pasif "kabul etmiş olursun" metni kaldırılır veya yalnızca bilgilendirici bağlantı olarak sadeleştirilir (onay zaten önceki ekranda alındığı için). |
| *(Opsiyonel — Sunucu Kaydı Gerekirse)* `server/src/userProfile.ts`, `server/src/index.ts`, `app/lib/features/profile/data/profile_api_client.dart` | `profiles` tablosuna `legal_version`, `legal_accepted_at` kolonları ve `POST /me/legal-consent` ucu eklenerek oturum açıldığında (veya mevcut oturum varsa hemen) sunucuya da senkronize edilir. |

### 4. Mevcut Kullanıcılar İçin Sürüm Güncellemesi Akışı
- Uygulama güncellendiğinde mevcut kullanıcının cihazında `legal_accepted_version` anahtarı bulunmayacak (veya eski sürüm olacak), ancak Firebase oturumu (`authState.isAuthenticated == true`) aktif olacaktır.
- Kapılar `MainShell.build()` içinde **oturum kontrolünden önce** yer aldığı için, mevcut kullanıcı uygulamayı açtığında önce `LegalOnboardingScreen` ve hemen ardından (henüz karar vermediyse) `AdConsentScreen` gösterilir.
- Kullanıcı kabul edip geçtikten sonra mevcut oturumu bozulmadan doğrudan `HomeScreen` açılır; `_initAds()` ancak reklam rızası verildiyse tetiklenir.
- Belge sürümü ileride değişirse (`acceptedTermsVersion != AppConfig.currentLegalVersion`), yalnızca `LegalOnboardingScreen` tekrar gösterilir; mevcut reklam tercihi (`adConsentDecision`) korunur.

### 5. Tahmini İş Büyüklüğü ve Test Etkisi
- **Tahmini iş büyüklüğü:**
  - Yalnızca istemci (yerel kayıt + 2 yeni ekran + reklam kapısı + 4 ödüllü reklam gizleme + Ayarlar): **Orta (yaklaşık 2–3 iş günü)**.
  - Sunucu tarafında onay sürüm/zaman kaydı + `DELETE /me` ve log iyileştirmeleri eklenirse: **+1–2 iş günü**.
- **Etkilenecek mevcut testler (`app/test/`):**
  - `clean_startup_auth_flow_test.dart`, `welcome_screen_test.dart`: Test kurulumlarında `legalConsentProvider` başlangıçta kabul edilmiş olarak override edilmeli; ayrıca yeni ilk açılış akışı için ayrı widget/birim testleri yazılmalı.
  - `settings_screen_test.dart`, `settings_ad_privacy_test.dart`: Yeni "Yasal" satırları, reklam tercihi anahtarı ve Hesabı Sil öğesi için güncellenmeli.
  - `ad_service_test.dart`, `ad_ui_and_rewards_test.dart`, `ad_placements_test.dart`: Rıza verilmediğinde `MobileAds.initialize` çağrılmadığı ve 4 ödüllü reklam butonunun gizlendiği test edilmeli.
- **Mimari Riskler:**
  - **Ödüllü reklamın rıza geri çekildikten sonra kapatılması:** `MobileAds` SDK bir kez başlatıldıktan sonra aynı oturumda tamamen "uninitialize" edilemez; ancak rıza geri alındığında tüm aktif banner'lar dispose edilir, yeni reklam yüklemesi engellenir, ödüllü reklam butonları gizlenir ve bir sonraki uygulama açılışında SDK hiç başlatılmaz.
  - **Geri alma / yeniden verme akışı:** Kullanıcı Ayarlar'dan reklam rızasını sonradan açarsa, `adConsentProvider.notifier.initialize()` o anda çağrılabilmeli ve `AdBannerSlot` + ödüllü reklam butonları yeniden görünür olmalıdır.
  - **13 yaş altı seçimi:** Kullanıcı "13 yaşını doldurdum" kutusunu işaretlemezse "Devam Et" pasif kalır; ileride 13 yaş altı kullanıcılara yönelik bir politika değişikliği olursa yaş kapısı ayrıca değerlendirilmelidir.
  - **Onay ispatının hesap silme sonrası saklanması:** Onay yalnızca `UserProfile` içinde tutulursa `DELETE /me` sonrası 24 saatte silinir; hukuki ispat amacıyla silme sonrası anonimleştirilmiş/ayrı onay kaydı gerekip gerekmediği hukuk danışmanı ile netleştirilmelidir.

---

## Doğrulanması Gereken, Kod İçinde Bulunamayan Şeyler

1. **Cloudflare Dashboard Ayarları:** Workers Logs (Observability) saklama süresi (retention), veri konumu (Data Localization / EU Jurisdiction tercihi), Cloudflare WAF/HTTP erişim loglarında IP tutma süresi ve Cloudflare DPA / KVKK Standart Sözleşme durumu.
2. **Firebase Console Ayarları:** Firebase Authentication proje bölgesi, otomatik silme/saklama politikaları, Google Cloud / Firebase DPA ve KVKK Standart Sözleşme imzalanıp imzalanmadığı.
3. **Google AdMob & Google UMP Konsolu:** AdMob hesabında UMP mesajlarının hangi bölgelerde (EEA/UK/US/TR) aktif olduğu, kişiselleştirilmiş/kişiselleştirilmemiş reklam varsayılanları, çocuklara yönelik uygulama işaretlemesi ve AdMob veri saklama/paylaşım ayarları.
4. **Google Play Console:** Mevcut Data Safety beyanı, Hedef Kitle ve İçerik (Target Audience — 13+ / 18+ yaş grubu), Reklamlar beyanı, Web Hesap Silme URL'si alanı ve Play Console otomatik çökme/ANR raporlama ayarları.
5. **Web Sitesi (`riestudio.com.tr`):** `https://riestudio.com.tr/privacy/kelimevs` sayfasının güncel içeriği; ayrı KVKK Aydınlatma Metni, Kullanım Koşulları ve Google Play için zorunlu Web Hesap Silme sayfasının yayınlanıp yayınlanmadığı.
6. **KVKK İdari Yükümlülükler:** Veri sorumlusu unvanı/iletişim bilgileri, VERBİS yükümlülüğü kontrolü, yurt dışına veri aktarımı için KVKK m. 9 kapsamında Standart Sözleşme bildirimi (Kişisel Verileri Koruma Kurumu'na 5 iş günü içinde bildirim gerekliliği) ve kişisel veri saklama-imha politikası dokümanı.
7. **Bot / Yapay Zeka Şeffaflığı:** Kullanıcıya görünen metinlerde bot rakiplerin misafir oyuncu (`M-####`) gibi sunulmasının Tüketici/Ticari Uygulamalar ve Kullanım Koşulları açısından nasıl açıklanacağı (Kullanım Koşulları'nda bot/alıştırma rakiplerine atıf yapılması gerekebilir).
