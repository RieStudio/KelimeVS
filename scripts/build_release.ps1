# KelimeVS Android Release (AAB) Derleme Betiği
# Tek desteklenen release derleme yoludur. Gizli kimlik değerlerini asla yazdırmaz.

$ErrorActionPreference = 'Stop'

$RepoRoot = Split-Path -Parent $PSScriptRoot
$AppDir = Join-Path $RepoRoot 'app'
$IdsJsonPath = Join-Path $AppDir 'admob_ids.json'
$PropsPath = Join-Path $AppDir 'android\admob.properties'
$GoogleTestPrefix = 'ca-app-pub-3940256099942544'

function Fail([string]$Message) {
    Write-Host "[HATA] $Message" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path -LiteralPath $AppDir)) {
    Fail "app klasörü bulunamadı."
}

# a) app/admob_ids.json mevcut mu
if (-not (Test-Path -LiteralPath $IdsJsonPath)) {
    Fail "app/admob_ids.json dosyası bulunamadı. Release derlemesi reklam birimi kimlikleri olmadan yapılamaz."
}

try {
    $idsJson = Get-Content -LiteralPath $IdsJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
} catch {
    Fail "app/admob_ids.json dosyası geçerli JSON biçiminde okunamadı."
}

# b) JSON'da ADMOB_ENABLED true mu; ADMOB_BANNER_ID ve ADMOB_REWARDED_ID boş değil ve test kimliği değil mi
$rawEnabled = $idsJson.ADMOB_ENABLED
$isEnabled = $false
if ($rawEnabled -is [bool]) {
    $isEnabled = $rawEnabled
} elseif ($null -ne $rawEnabled) {
    $isEnabled = ($rawEnabled.ToString().Trim().ToLowerInvariant() -eq 'true')
}
if (-not $isEnabled) {
    Fail "app/admob_ids.json içinde ADMOB_ENABLED true olmalıdır. Reklamsız release derlemesi için ALLOW_NO_ADS=true veya -PallowNoAds=true kullanın."
}

$bannerId = if ($null -ne $idsJson.ADMOB_BANNER_ID) { $idsJson.ADMOB_BANNER_ID.ToString().Trim() } else { '' }
$rewardedId = if ($null -ne $idsJson.ADMOB_REWARDED_ID) { $idsJson.ADMOB_REWARDED_ID.ToString().Trim() } else { '' }

if ([string]::IsNullOrWhiteSpace($bannerId) -or [string]::IsNullOrWhiteSpace($rewardedId)) {
    Fail "app/admob_ids.json içinde ADMOB_BANNER_ID ve ADMOB_REWARDED_ID alanları boş olamaz."
}

if ($bannerId.StartsWith($GoogleTestPrefix) -or $rewardedId.StartsWith($GoogleTestPrefix)) {
    Fail "app/admob_ids.json içinde Google test kimliği kullanılamaz; gerçek AdMob birim kimlikleri girilmelidir."
}

# c) app/android/admob.properties mevcut mu ve ADMOB_APP_ID dolu mu
if (-not (Test-Path -LiteralPath $PropsPath)) {
    Fail "app/android/admob.properties dosyası bulunamadı. app/android/admob.properties.example dosyasını kopyalayıp ADMOB_APP_ID değerini girin."
}

$appIdLine = Get-Content -LiteralPath $PropsPath -Encoding UTF8 |
    Where-Object { $_ -match '^\s*ADMOB_APP_ID\s*=' } |
    Select-Object -First 1

$appIdValue = ''
if ($null -ne $appIdLine) {
    $appIdValue = ($appIdLine -replace '^\s*ADMOB_APP_ID\s*=\s*', '').Trim()
}

if ([string]::IsNullOrWhiteSpace($appIdValue)) {
    Fail "app/android/admob.properties içinde ADMOB_APP_ID alanı boş."
}

if ($appIdValue.StartsWith($GoogleTestPrefix)) {
    Fail "app/android/admob.properties içinde Google test App ID'si kullanılamaz; gerçek ADMOB_APP_ID girilmelidir."
}

Push-Location $AppDir
try {
    & flutter build appbundle --release --dart-define-from-file=admob_ids.json
    if ($LASTEXITCODE -ne 0) {
        Fail "flutter build appbundle --release komutu başarısız oldu (çıkış kodu: $LASTEXITCODE)."
    }

    $aabRelPath = 'app/build/app/outputs/bundle/release/app-release.aab'
    $aabFullPath = Join-Path $RepoRoot $aabRelPath
    if (-not (Test-Path -LiteralPath $aabFullPath)) {
        Fail "Derleme tamamlandı ancak beklenen AAB çıktısı bulunamadı: $aabRelPath"
    }

    Write-Host "Reklam yapılandırması doğrulandı, AAB üretildi: $aabRelPath" -ForegroundColor Green
} finally {
    Pop-Location
}
