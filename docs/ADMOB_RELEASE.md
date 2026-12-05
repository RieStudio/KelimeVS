# AdMob Release Yapılandırması

Uygulama geliştirme (debug/profile) modunda otomatik olarak Google'ın test kimliklerini kullanır.
Release derlemelerinde gerçek AdMob kimlikleri verilmeden sessizce reklamsız AAB üretilmesini önlemek için Gradle koruması ve doğrulama betiği devrededir.

## 1. Tek Desteklenen Release Derleme Komutu

Proje kök dizininden şu PowerShell betiğini çalıştırın:

```powershell
.\scripts\build_release.ps1
```

Betik sırasıyla `app/admob_ids.json` (etkinlik, boş olmayan ve test ön eki taşımayan banner/ödüllü birim kimlikleri) ile `app/android/admob.properties` (`ADMOB_APP_ID`) dosyalarını doğrular, ardından `--dart-define-from-file=admob_ids.json` ile `flutter build appbundle --release` çalıştırır.

## 2. Play Store'a Yüklemeden Önce Kontrol Listesi

1. Üretilen release yapılandırmasını bağlı telefonda aynı bayrakla çalıştırıp banner ve ödüllü reklam butonlarının göründüğünü doğrulayın:
   ```powershell
   cd app
   flutter run --release --dart-define-from-file=admob_ids.json
   ```
2. **Kendi reklamlarına kesinlikle TIKLAMA** (AdMob politikası gereği canlı reklamlara kendi cihazından tıklamak hesap askısına yol açabilir; yalnızca göründüğünü ve butonların aktif olduğunu doğrula).
3. `admob_ids.json` ve `app/android/admob.properties` dosyalarının git tarafından izlenmediğini (`git status`) kontrol edin.

## 3. Android App ID (`ADMOB_APP_ID`)

`flutter build` komutu Gradle'a `-P` bayrağı iletmeyi desteklemediği için Android `APPLICATION_ID` değeri git'e girmeyen şu iki yoldan biriyle okunur:

1. **`app/android/admob.properties`** (önerilen):
   `app/android/admob.properties.example` dosyasını `app/android/admob.properties` olarak kopyalayıp gerçek kimliği yazın (`.gitignore` içindedir, git'e eklenmez):
   ```properties
   ADMOB_APP_ID=ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY
   ```
2. **Ortam değişkeni:** `ADMOB_APP_ID=ca-app-pub-XXXXXXXXXXXXXXXX~YYYYYYYYYY`

> **Güvenlik Koruması:** Release (`assembleRelease` / `bundleRelease` / `packageRelease`) derlemesinde reklam kimlikleri verilmemişse Gradle derlemeyi **hata ile durdurur** ve `scripts/build_release.ps1` kullanımını ister. Bilerek reklamsız release derlemesi gerekiyorsa `-PallowNoAds=true` veya `ALLOW_NO_ADS=true` ortam değişkeni verilmelidir.

## 4. Yalnızca İleri Düzey: Elle Release Komutu

Betik dışında doğrudan `flutter build` çalıştıracaksanız `--dart-define-from-file=admob_ids.json` (veya tek tek `--dart-define`) bayrağını mutlaka ekleyin:

```powershell
cd app
flutter build appbundle --release --dart-define-from-file=admob_ids.json
```

## 5. Kill-Switch Davranışı

Aşağıdaki durumlardan biri geçerliyse release derlemesinde reklamlar tamamen kapalı kalır:
- `ADMOB_ENABLED=false` verilmişse
- `ADMOB_BANNER_ID` veya `ADMOB_REWARDED_ID` boşsa
- Kimliklerden biri Google test kimliği (`ca-app-pub-3940256099942544...`) içeriyorsa
