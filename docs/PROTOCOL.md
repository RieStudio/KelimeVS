# KelimeGo İstemci - Sunucu WebSocket Protokolü (v1)

Bu belge, KelimeGo istemcisi (Flutter) ile eşleştirme ve maç sunucusu (Cloudflare Workers + Durable Objects) arasındaki gerçek zamanlı iletişim protokolünü tanımlar.

---

## 1. Genel Yapı ve Bağlantı Noktaları

Tüm iletişim JSON formatında WebSocket üzerinden gerçekleştirilir.

### Uç Noktalar (Endpoints)
- **Canlı Sunucu Adresi:** `https://api.riestudio.com.tr` (WebSocket: `wss://api.riestudio.com.tr`)
- **Sağlık Kontrolü (HTTP GET):** `GET /health` -> `200 OK` (`"ok"`) (Örn: `https://api.riestudio.com.tr/health`)
- **Eşleştirme (Matchmaking WebSocket):** `/ws/matchmaking` (Örn: `wss://api.riestudio.com.tr/ws/matchmaking`)
- **Canlı Maç Odası (Match Room WebSocket):** `/ws/match/:matchId` (Örn: `wss://api.riestudio.com.tr/ws/match/:matchId`)

### Kimlik Doğrulama ve Jeton Taşıma (Authentication & Transport)
- **Tercih Edilen Taşıma Yöntemi (Üretim & Standart):**
  WebSocket yükseltme isteğinde (handshake) `Authorization: Bearer <jeton>` HTTP başlığı kullanılır.
- **Geliştirme Modu Kolaylığı (`ALLOW_DEV_AUTH=true`):**
  - Yalnızca yerel ortamda (`.dev.vars`) tanımlıysa geçerlidir; üretimde (`wrangler.jsonc`) asla yer almaz.
  - Test ve geliştirme kolaylığı için URL sorgu parametresi (`?token=dev:<uid>`) kabul edilir.
  - Geliştirme modunda olsa dahi gerçek Firebase jetonları `?token=` ile taşınamaz; başlıkla gönderilmelidir.
- **Üretim Modu Güvenlik Kuralı:**
  - URL'ler ara sunucu ve erişim günlüklerine (access logs) yazılabileceğinden, üretim modunda `?token=` sorgu parametresi KESİNLİKLE reddedilir (HTTP 401).
  - Kimlik doğrulama yalnızca `Authorization: Bearer <firebase-id-token>` başlığıyla yapılır.
- **Firebase ID Token Doğrulama Kuralları (Adım 4.3b):**
  - **Algoritma:** Yalnızca `RS256` kabul edilir (`"none"`, `"HS256"` vb. saldırı denemeleri derhal reddedilir).
  - **İmza:** Google'ın açık anahtarları (JWK: `https://www.googleapis.com/service_accounts/v1/jwk/securetoken@system.gserviceaccount.com`) ile Web Crypto (`crypto.subtle`) kullanılarak doğrulanır.
  - **Talepler (Claims):**
    - `aud === env.FIREBASE_PROJECT_ID`
    - `iss === https://securetoken.google.com/${env.FIREBASE_PROJECT_ID}`
    - `sub`: Boş olmayan kullanıcı kimliği (1-128 karakter `uid`)
    - `exp`: Gelecekte, `iat`: Geçmişte, `auth_time`: Geçmişte (60 saniye saat sapması toleransı).
  - **Anahtar Önbelleği:** Bellek içi önbellek (`Cache-Control: max-age` süresince geçerli). Bilinmeyen `kid` geldiğinde dakikada en fazla 1 kez dış istek tetikleyen hız sınırı koruması mevcuttur.
- **Hata Durumları:**
  - Geçersiz, süresi dolmuş veya eksik token: HTTP `401 Unauthorized`.
  - Maç odasına eşleşmemiş yabancı bir kullanıcının bağlanması: HTTP `403 Forbidden`.
  - İptal edilmiş (voided) maça bağlanma: HTTP `410 Gone`.
  - Bulunamayan maç: HTTP `404 Not Found`.

---

## 2. Eşleştirme Protokolü (`/ws/matchmaking`)

### İstemci -> Sunucu Mesajları

#### Kuyruğa Girme (`queue`)
```json
{
  "t": "queue",
  "name": "Ahmet",
  "supportsSoloTicket": true
}
```
- `name`: Oyuncunun ekranda görünecek adı (en fazla 20 karakter, baştaki/sondaki boşluklar kırpılır).
- `supportsSoloTicket`: (opsiyonel boolean). `true` ise sunucu 10.000 ms eşleşme son tarihi kurar; süre dolduğunda rakip bulunamazsa kuyruktan çıkarıp `no_opponent` mesajı ile bilet düzenler. Belirtilmezse veya `false` ise sunucu zamanlayıcı kurmaz (eski uyumlu akış).

#### Kuyruktan Çıkma (`cancel`)
```json
{
  "t": "cancel"
}
```

### Sunucu -> İstemci Mesajları

#### Kuyruğa Alındı (`queued`)
```json
{
  "t": "queued"
}
```

#### Kuyruktan Çıkıldı (`cancelled`)
```json
{
  "t": "cancelled"
}
```

#### Rakip Bulunamadı / Bilet Düzenlendi (`no_opponent`)
10 saniye içinde çevrim içi rakip bulunamadığında `supportsSoloTicket: true` bildiren istemciye iletilir. Enerji bu anda düşülür, tek kullanımlık bilet üretilir ve sunucu içerik önbelleğinde yeterli soru varsa (`>= 8`) seçilen 8 soru `soloQuestions` alanında gönderilir:
```json
{
  "t": "no_opponent",
  "ticketId": "stk_abc123xyz789...",
  "matchId": "bot:1234567890abcdef...",
  "issuedAt": 1700000000000,
  "energy": {
    "current": 4,
    "max": 5,
    "nextEnergyAtMs": 1700000600000
  },
  "soloQuestions": [
    {
      "id": "q_123",
      "text": "Soru metni",
      "answers": {
        "Ana Cevap": ["ana cevap", "alternatif"]
      }
    }
  ]
}
```
- `soloQuestions`: (opsiyonel dizi). Her öğe `{ id, text, answers }` biçimindedir (`answers`, `acceptable_answers` eşlemesiyle uyumlu `anahtar -> alias listesi` nesnesidir). Sunucu içerik sağlayıcıdan soru alamazsa veya 8'den az geçerli soru varsa bu alan gönderilmez; istemci bu durumda gömülü yedek havuzuna düşer.
Eğer kullanıcının enerjisi yetersizse bilet üretilmez, enerji düşülmez ve hata döner:
```json
{
  "t": "no_opponent",
  "error": "no_energy"
}
```

#### Eşleşme Bulundu (`matched`)
```json
{
  "t": "matched",
  "matchId": "m_1728518400000_abc123",
  "opponentName": "Mehmet",
  "opponentFrame": "classic",
  "opponentAvatarId": "m1",
  "opponentUid": "user_xyz789",
  "isFriendly": false
}
```
- `opponentUid`: Rakip oyuncunun kullanıcı kimliği (String). Gerçek oyuncu maçlarında döner; bot maçlarında bu alan hiç gönderilmez (omitted).
- İstemci bu mesajı aldığında eşleştirme WebSocket bağlantısını kapatır ve doğrudan `/ws/match/:matchId` adresine bağlanır.

#### Hata (`error`)
```json
{
  "t": "error",
  "code": "content_unavailable"
}
```
- Olası `code` değerleri:
  - `"content_unavailable"`: Veritabanından soru havuzu alınamadığında veya maç başlatmak için en az 8 uygun soru bulunamadığında her iki oyuncuya gönderilir. Sunucu oyuncuları kuyruktan çıkarır ve bağlantıyı kapatır. İstemci bu hatayı aldığında kullanıcıya uyarı gösterip botlu maça yönlendirebilir.
  - `"already_queued"`: Oyuncunun halihazırda aktif bir kuyruk kaydı varken mükerrer kuyruk isteği geldiğinde gönderilir.

### 2.2. Arkadaşla Düello (Friend Duel) Protokolü

Arkadaş düellosu da `/ws/matchmaking` WebSocket uç noktası üzerinden yönetilir. 28 karakterli alfabeden (`23456789BCDFGHJKMNPQRSTVWXYZ`) üretilen 6 haneli tek kullanımlık davet kodları ile çalışır. Kod 5 dakika geçerlidir. Kurucunun soketi koptuğunda (örn. kodu WhatsApp'ta paylaşırken) oda 5 dakika boyunca askıda tutulur (Grace Period).

#### İstemci -> Sunucu Mesajları

##### Oda Kurma (`create_room`)
```json
{
  "t": "create_room",
  "name": "Ahmet"
}
```

##### Askıdaki Odaya Yeniden Bağlanma (`resume_room`)
```json
{
  "t": "resume_room",
  "code": "K7M9P2"
}
```

##### Koda Katılma (`join_room`)
```json
{
  "t": "join_room",
  "code": "K7M9P2",
  "name": "Zeynep"
}
```

##### Odayı İptal Etme (`cancel_room`)
```json
{
  "t": "cancel_room",
  "code": "K7M9P2"
}
```

#### Sunucu -> İstemci Mesajları

##### Oda Kuruldu (`room_created`)
```json
{
  "t": "room_created",
  "code": "K7M9P2",
  "expiresAt": 1729452000000
}
```

##### Odaya Devam Edildi (`room_resumed`)
```json
{
  "t": "room_resumed",
  "code": "K7M9P2",
  "expiresAt": 1729452000000
}
```

##### Oda Süresi Doldu (`room_expired`)
```json
{
  "t": "room_expired"
}
```

##### Eşleşme Bulundu (`matched`)
```json
{
  "t": "matched",
  "matchId": "m_1729452000000_abc123",
  "opponentName": "Zeynep",
  "opponentFrame": "mint",
  "opponentAvatarId": "f1",
  "isFriendly": true
}
```
- `isFriendly: true` ise maç arkadaş düellosudur. Jeton ödülü verilmez, UserProfile istatistiklerine ve haftalık liderlik tablosuna galibiyet yazılmaz.

##### Hata Durumları (`error`)
- `"room_not_found"`: Oda kodu bulunamadı veya süresi dolmuş.
- `"room_full"`: Odaya zaten başka bir oyuncu katılmış veya katılım işlemi sürüyor.
- `"cannot_join_own_room"`: Kurucu kendi oluşturduğu koda katılamaz.
- `"rate_limited"`: Hatalı kod deneme limiti aşıldı (UID için 5/dk veya 15/saat; IP için 30/dk). `retryAfterSeconds` alanı içerir.
- `"room_unavailable"`: Karşılıklı engelleme durumu var (nedeni sızdırmayan genel gizlilik mesajı).
- `"lobby_busy"`: Küresel açık lobi üst sınırına (1000 oda) ulaşıldı veya benzersiz oda kodu üretilemedi.
- `"account_deleted"`: Silinmiş hesap (tombstone).

---

## 3. Canlı Maç Odası Protokolü (`/ws/match/:matchId`)

### İstemci -> Sunucu Mesajları

#### Kelime Gönderme (`submit`)
```json
{
  "t": "submit",
  "text": "ankara"
}
```
- Gönderim kısıtlamaları:
  - Maksimum mesaj uzunluğu: 200 bayt.
  - Hız sınırı (Rate limit): Saniyede en fazla 10 mesaj.
  - Minimum gönderim aralığı (cooldown): 600 ms.

#### Maçı Terk Etme (`leave`)
```json
{
  "t": "leave"
}
```
- Oyuncu maçı gönüllü terk ettiğinde sunucu maçı derhal bitirir (`endedBy: "forfeit"`), galibiyeti rakibe verir.

#### Durum Senkronizasyonu Talebi (`sync`)
```json
{
  "t": "sync"
}
```
- İstemcinin güncel durumu sunucudan yeniden talep etmesini sağlar.

#### Güçlendirici Kullanma (`use_powerup`)
```json
{
  "t": "use_powerup",
  "type": "extra_time" | "give_answer"
}
```
- Yalnızca online hızlı maçta (ranked), tur aktifken (`roundActive`) ve sıra oyuncudayken kullanılabilir.
- `extra_time`: Maç başına 1 kullanım, 30 jeton (+5 sn ek süre).
- `give_answer`: Maç başına 1 kullanım, 50 jeton (soruya ait henüz kullanılmamış doğru cevaplardan birini otomatik oynar).
- Arkadaş maçında veya bakiye yetersizliğinde reddedilir.

---

### Sunucu -> İstemci Mesajları

#### Maç Durumu (`state`)
Her hamle, tur geçişi veya durum değişikliğinde (veya `sync` istendiğinde) her iki oyuncuya durumlarına göre filtrelenerek gönderilir.

```json
{
  "t": "state",
  "serverNowMs": 1728518400000,
  "phase": "roundActive",
  "roundNumber": 1,
  "scores": {
    "me": 1,
    "opponent": 0
  },
  "question": {
    "id": "q_baskentler",
    "text": "Türkiye'nin başkenti neresidir?"
  },
  "turnIsMine": true,
  "deadlineMs": 1728518415000,
  "myHintsLeft": 1,
  "attempts": [
    {
      "mine": true,
      "text": "izmir",
      "result": "wrong"
    },
    {
      "mine": true,
      "text": "ankra",
      "result": "nearMiss",
      "hintShown": true
    },
    {
      "mine": false,
      "text": "Ankara",
      "result": "correct",
      "viaPowerup": true
    }
  ],
  "powerups": {
    "extraTime": {
      "cost": 30,
      "seconds": 5,
      "remainingUses": 1
    },
    "giveAnswer": {
      "cost": 50,
      "remainingUses": 1
    }
  },
  "opponentName": "Mehmet",
  "opponentFrame": "classic",
  "opponentAvatarId": "m1",
  "opponentConnected": true,
  "nextRoundAtMs": 1728518417000,
  "endedBy": "normal",
  "winnerIsMe": true,
  "lastRound": {
    "winnerIsMe": true,
    "draw": false,
    "reason": "normal"
  }
}
```

##### Alan Açıklamaları:
- `phase`: `"roundActive"` (tur sürüyor), `"roundEnded"` (tur arası bekleme), `"matchFinished"` (maç bitti).
- `roundNumber`: Kaçıncı turun oynandığı (1, 2 veya 3).
- `turnIsMine`: Sıranın bu istemcide olup olmadığı.
- `deadlineMs`: Sıradaki oyuncunun hamle yapması gereken son zaman (Unix ms).
- `myHintsLeft`: Oyuncunun bu tur kalan "çok yakın" ipucu hakkı (başlangıçta 1).
- `attempts`: Turdaki balonlar / denemeler listesi (gizlilik ve görünürlük kurallarına göre filtrelenmiş; aktif turda tekrarlanan cevaplar dahil edilmez). Doğru (`correct`) kabul edilen denemelerde `text` alanı eşleşen ana cevabı (`answer.display`) taşır; böylece kullanıcı alias (ör. `"bjk"`) yazsa bile chat balonunda ana cevap (ör. `"Beşiktaş"`) görünür. Yanlış (`wrong`) denemelerde `text` kullanıcının girdiği ham metni korur. "Cevap Ver" güçlendiricisi ile otomatik oynanan cevaplarda `viaPowerup: true` alanı yer alır (balonda rozet/ikon gösterimi için).
- `powerups`: Online dereceli maçlarda mevcut güçlendiricilerin durumunu (`extraTime`, `giveAnswer`) taşır (maliyet ve kalan kullanım sayısı). Arkadaş maçında `undefined` döner.
- `opponentConnected`: Rakibin bağlantısının aktif olup olmadığı (`false` ise bağlantı koptu ve geri dönüş sayacı çalışıyor).
- `nextRoundAtMs`: Tur arası geçişte bir sonraki turun başlama zamanı.

#### Hamle Geribildirimi (`feedback`)
Yalnızca cevabı gönderen oyuncuya iletilir:
```json
{
  "t": "feedback",
  "kind": "wrong" | "nearMiss" | "alreadySaid" | "ignored",
  "reason": "cooldown" | "not_your_turn" | "empty" | "limit_exceeded" | "round_not_active",
  "answerDisplay": "Ankara"
}
```
- `answerDisplay`: (opsiyonel string) Yalnızca `kind === "alreadySaid"` durumunda ve eşleşen doğru cevap gönderenin görünür denemeleri arasında yer alıyorsa eklenir. İstemcinin tahtada o balon için gördüğü metinle (`attempts[].text`, rakibe aitse maskeleme dâhil) birebir aynıdır; görünür bir eşleşme yoksa alan gönderilmez. Eski istemciler bu alanı yoksayar.

#### Maç Sonu ve Özet (`final`)
Maç sonuçlandığında her iki oyuncuya gönderilir. Maç detay ekranı ve geçmiş kaydı için tüm turların ve denemelerin sansürsüz dökümünü içerir:
```json
{
  "t": "final",
  "rounds": [
    {
      "questionId": "q_baskentler",
      "attempts": [
        { "mine": true, "text": "ankara", "result": "correct" }
      ],
      "winnerIsMe": true,
      "reason": "normal"
    }
  ],
  "scores": {
    "me": 2,
    "opponent": 1
  },
  "opponentName": "Mehmet",
  "opponentFrame": "classic",
  "opponentAvatarId": "m1",
  "opponentUid": "user_xyz789",
  "winnerIsMe": true,
  "endedBy": "normal" | "forfeit",
  "rematchAvailable": true,
  "unlockedAchievements": ["first_match", "first_win"]
}
```
- `opponentUid`: Rakip oyuncunun kullanıcı kimliği (String). Gerçek oyuncu maçlarında döner; bot maçlarında bu alan hiç gönderilmez (omitted).
- `rematchAvailable`: Opsiyonel (boolean). Maç NORMAL yolla bittiyse (`endedBy: 'normal'`) ve her iki taraf da gerçek oyuncuysa `true` döner. Hükmen/terk/kopma/iptal veya bot maçlarında `false` döner (veya eski sürümlerde hiç gönderilmez). İstemci bu bayrağa bakarak maç sonu ekranında "Rövanş" butonunun aktif olup olmayacağını belirler.
- `unlockedAchievements`: Opsiyonel (string[]). Bu maç sonucunda kilidi yeni açılan başarımların kimlik listesi (örn. `["first_match", "first_win"]`). Eğer bu maçta yeni bir başarım eşiği geçilmediyse veya dostluk maçlarında bu alan gönderilmez (omitted). İstemci maç sonu ekranında bu listeyi kullanarak kazanılan başarımları görüntüler.

#### İptal Edilen Maç (`voided`)
Maçın kazanan olmadan iptal edildiğini bildirir. İptal durumunda jeton verilmez, lig/istatistik kaydı yapılmaz ve maça enerji harcamış tüm oyunculara enerjileri iade edilir:
```json
{
  "t": "voided",
  "reason": "opponent_absent" | "both_disconnected" | "draw_limit_reached"
}
```
##### İptal Nedenleri (`reason`):
- `"opponent_absent"`: Eşleşme sağlandıktan sonra bir oyuncu odaya bağlanır, diğeri belirlenen süre içinde (Normal: 10 sn, Hızlı: 3 sn) hiç bağlanmazsa.
- `"both_disconnected"`: Aktif maç sırasında her iki oyuncunun da bağlantısı kopar ve her ikisinin de kopma süresi (Normal: 30 sn, Hızlı: 3 sn) geri dönmeden dolarsa.
- `"draw_limit_reached"`: Toplam tur tavanına (`maxTotalRounds = 5`) ulaşıldığı halde skorlar eşitse (0-0, 1-1, 2-2) maç iptal edilir ve her iki oyuncuya enerjileri iade edilir. (Tavan dolduğunda skor eşit değilse, örn. 1-0 veya 2-1, lider olan taraf normal galip sayılır).

> **İptal Edilmiş Odaya Yeniden Bağlanma:** İstemci önceden `voided` olmuş bir odaya bağlandığında WebSocket el sıkışması kabul edilir (HTTP 101), derhal güncel `{ "t": "voided", "reason": ... }` mesajı gönderilir ve soket 1000 koduyla kapatılır.

---

### 3.1. Kopma Durum Makinesi, Ağ Toleransı ve Beraberlik Tavanı

1. **Bağımsız Kopma Vadesi (`disconnectedUids`):**
   - Her oyuncunun kopma anı ve vadesi (`nowMs + disconnectTimeoutMs`) ayrı saklanır.
   - Cloudflare Durable Object alarmı her zaman bekleyen en yakın dolmamış vadeye kurulur (Tek Alarm Kuralı).

2. **Hükmen Mağlubiyet (Forfeit):**
   - Bir oyuncunun kopma vadesi dolduğunda rakibi **o anda bağlıysa**: vadesi dolan oyuncu hükmen yenik (`endedBy: 'forfeit'`) sayılır; bağlı kalan galip oyuncuya enerji iade edilir.

3. **İki Oyuncu da Kopukken Tur Süresinin Dondurulması (EK ŞART):**
   - Her iki oyuncu da aynı anda odada yokken turn timeout süresi dondurulur (`turnDeadlineMs` temizlenir, nominal kalan süre `frozenTurnRemainingMs` saklanır).
   - Odada hiç oyuncu yokken turnTimeout alarmı asla tur sonucu (1-0, 2-0 vb.) veya maç sonucu üretmez.

4. **Karşılıklı Kopmada İptal (Voided):**
   - Bir oyuncunun vadesi dolduğunda rakibi de kopuksa ve rakibin vadesi henüz dolmadıysa beklenir.
   - İkinci oyuncunun da vadesi dolduğunda ikisi de dönmemişse maç `both_disconnected` sebebiyle `voided` ilan edilir ve her iki oyuncuya enerjileri iade edilir.

5. **Geri Dönüş (Reconnect):**
   - Oyuncu geri döndüğünde yalnızca kendi kopma kaydı silinir.
   - Rakip kopuk ve vadesi **zaten dolmuşsa**: o anda rakip hükmen yenik sayılır ve dönen oyuncu kazanır.
   - Rakip bağlıysa veya vadesi henüz dolmamışsa: dondurulan nominal tur süresi (`Math.max(1000, frozenTurnRemainingMs)`) üzerinden devam eder, alarm vadesine ağ toleransı eklenir.

6. **Ağ Gecikmesi Toleransı (`TURN_GRACE_MS`):**
   - Sunucu tarafında `TURN_GRACE_MS` (varsayılan: 400 ms) ile cevap kabul toleransı uygulanır (`MatchConfig.graceMs`).
   - İstemciye giden `state.deadlineMs` nominal kalır; böylece istemci arayüzündeki geri sayım çubuğu nominal 20 saniyeyi gösterir.
   - Durable Object `schedule.turnDeadlineMs` alarmı `state.deadlineMs + turnGraceMs` zamanına kurulur.
   - Son milisaniyelerde gönderilen cevaplar ağ gecikmesi olsa dahi tolerans dahilinde kabul edilir.

7. **Beraberlik Tavanı (`maxTotalRounds = 5`):**
   - Peş peşe berabere biten turların sonsuza kadar uzamasını önlemek için azami toplam tur sayısı 5 ile sınırlandırılmıştır.
   - 5. turun sonunda skor eşit değilse (örn. 1-0), daha yüksek puana sahip olan taraf kazanır (`endedBy: 'points_reached'`).
   - 5. turun sonunda skor eşitse (örn. 0-0, 1-1, 2-2), maç berabere biter (`endedBy: 'draw_limit_reached'`), oda `voided` (`draw_limit_reached`) durumuna geçer, her iki oyuncuya enerji iade edilir, coin ve lig puanı değişmez. İstemcide bot maçında da aynı tavan geçerlidir ve maç eşleştirmeye yönlendirilir.

#### Güçlendirici Onayı / Yanıtı (`powerup_ack`)
Yalnızca güçlendiriciyi kullanmak isteyen oyuncuya gönderilir:
```json
{
  "t": "powerup_ack",
  "powerupType": "extra_time" | "give_answer",
  "success": true,
  "deadlineMs": 1728518420000,
  "coins": 70,
  "remainingUses": 0
}
```
Başarısızlık durumunda:
```json
{
  "t": "powerup_ack",
  "powerupType": "extra_time" | "give_answer",
  "success": false,
  "code": "not_enough_coins" | "already_used" | "not_your_turn" | "round_not_active" | "not_allowed_in_match_type" | "account_deleted" | "no_answers_left",
  "message": "Açıklayıcı Türkçe hata mesajı"
}
```

#### Rakip Güçlendirici Bildirimi (`opponent_powerup`)
Rakip oyuncu `extra_time` güçlendiricisini kullandığında bilgi amaçlı iletilir:
```json
{
  "t": "opponent_powerup",
  "powerupType": "extra_time",
  "seconds": 5
}
```
*(Not: `give_answer` güçlendiricisi kullanıldığında `opponent_powerup` mesajı GÖNDERİLMEZ; eski istemcilerin bunu "+5 sn ek süre" olarak algılamasını önlemek için cevap doğrudan `state.attempts` listesine eklenir ve sıra rakibe geçer).*
```

---

### 3.2. Kullanıcı Bildirim ve Maç İsteği Protokolü (`/ws/user`)

Uygulama ön plandayken her kullanıcı kendi `UserProfile` Durable Object'ine bir WebSocket bağlantısı (`/ws/user`) açar. Hem kullanıcı profilinden gönderilen "Maç İsteği" hem de maç sonu ekranındaki "Rövanş" özelliği bu tek bildirim ve istek kanalını paylaşır.

#### Bağlantı ve Kimlik Doğrulama
- **URL:** `/ws/user`
- **Başlık (Handshake):** `Authorization: Bearer <firebase-id-token>` (Geliştirme modunda: `?token=dev:<uid>`)
- **Silinmiş Hesap:** Kullanıcı hesabı silinmişse bağlantı isteği HTTP `410 Gone` döner.
- **Çoklu Cihaz:** Aynı kullanıcının birden fazla açık soketi varsa tüm gelen/giden bildirimler tüm soketlere yayınlanır (broadcast).
- **Snapshot Kurtarma:** Soket bağlandığında kullanıcının varsa aktif bekleyen gelen veya giden isteği hemen gönderilir.

#### İstemci -> Sunucu Mesajları

1. **Durum Bildirimi (`presence`):**
```json
{
  "t": "presence",
  "state": "idle" | "busy"
}
```
- Kullanıcı maç ekranındayken veya meşgulken `busy`, maç bittiğinde veya menüdeyken `idle` gönderir.

2. **Maç İsteği Gönderme (`send_match_request`):**
```json
{
  "t": "send_match_request",
  "origin": "rematch" | "profile",
  "toUid": "user_target_123",
  "matchId": "m_previous_match_id"
}
```
- `origin`: `"profile"` (kullanıcı profilinden gönderilen dostluk maçı) veya `"rematch"` (maç sonu ekranından gönderilen rövanş).
- `matchId`: Yalnızca `origin === "rematch"` ise zorunludur; bitmiş maçın doğrulanması için kullanılır.

3. **İsteği Kabul Etme (`accept_match_request`):**
```json
{
  "t": "accept_match_request",
  "id": "req_uuid_123"
}
```

4. **İsteği Reddetme (`decline_match_request`):**
```json
{
  "t": "decline_match_request",
  "id": "req_uuid_123"
}
```

5. **İsteği İptal Etme (`cancel_match_request`):**
```json
{
  "t": "cancel_match_request",
  "id": "req_uuid_123"
}
```

6. **Ping (`ping`):**
```json
{
  "t": "ping"
}
```

#### Sunucu -> İstemci Mesajları

1. **İstek Alındı (`match_request_received` - Alıcıya):**
```json
{
  "t": "match_request_received",
  "id": "req_uuid_123",
  "fromUid": "user_sender_456",
  "fromNickname": "Ahmet",
  "fromFrame": "emerald",
  "fromAvatarId": "m1",
  "type": "friendly" | "ranked",
  "origin": "rematch" | "profile",
  "expiresAtMs": 1728518445000
}
```

2. **İstek Gönderildi Onayı (`match_request_sent` - Gönderene):**
```json
{
  "t": "match_request_sent",
  "id": "req_uuid_123",
  "toUid": "user_target_123",
  "toNickname": "Mehmet",
  "type": "friendly" | "ranked",
  "origin": "rematch" | "profile",
  "expiresAtMs": 1728518445000
}
```

3. **İstek Durumu Güncellemesi (`match_request_status`):**
```json
{
  "t": "match_request_status",
  "id": "req_uuid_123",
  "status": "declined" | "expired" | "cancelled"
}
```

4. **İstek Hatası (`match_request_error`):**
```json
{
  "t": "match_request_error",
  "code": "unavailable" | "offline" | "requests_disabled" | "cooldown_active" | "rate_limited" | "invalid" | "no_energy" | "opponent_no_energy",
  "retryAfterSec": 35
}
```
- `unavailable`: Hedef oyuncu o an meşgul (oyunda veya başka bir gelen isteği bekliyor).
- `offline`: Hedef oyuncu çevrimdışı (açık soketi yok), hesabı silinmiş veya taraflardan biri diğerini engellemiş (gizlilik koruması: engelleme asla ifşa edilmez, çevrimdışı gibi döner).
- `requests_disabled`: Hedef oyuncu maç isteklerini kapatmış (`allow_match_requests == 0`). Gizlilik koruması: bu kontrol alıcının çevrimiçi olup olmamasından ÖNCE yapılır, böylece ayarı kapalı olan oyuncunun online durumu dışarı sızdırılmaz.
- `cooldown_active`: Reddetme veya süre aşımı sonrası 45 saniyelik bekleme süresi dolmamış (`retryAfterSec` döner).
- `rate_limited`: Dakikada en fazla 3 istek kotası aşıldı (`retryAfterSec` döner).
- `invalid`: Kendine istek atma veya geçersiz parametreler.
- `no_energy`: Rankli rövanşta kullanıcının enerjisi yetersiz.
- `opponent_no_energy`: Rankli rövanşta rakibin enerjisi yetersiz.

**Sunucu Doğrulama Sırası (Strict 6 Adım):**
1. Kendine istek -> `invalid`
2. Engelleme (karşılıklı) veya silinmiş hesap -> `offline` (engelleme asla sızdırılmaz)
3. Alıcının maç istekleri kapalı (`allow_match_requests == 0`) -> `requests_disabled` (online kontrolünden önce değerlendirilir; online varlığı sızdırılmaz)
4. Alıcı çevrimdışı (açık soketi yok) -> `offline`
5. Alıcı meşgul (`busy` veya bekleyen gelen istek) -> `unavailable`
6. Gönderenin kendi cooldown (`cooldown_active`), rate limit (`rate_limited`) veya bekleyen giden istek (`unavailable`) kontrolleri.

5. **Eşleşme Tamamlandı (`matched`):**
```json
{
  "t": "matched",
  "matchId": "m_new_match_uuid",
  "opponentName": "Mehmet",
  "opponentFrame": "classic",
  "opponentAvatarId": "m1",
  "opponentUid": "user_target_123",
  "isFriendly": true
}
```
- İstek kabul edildiğinde (veya eşzamanlı karşılıklı istekte) yeni maç kurulur ve her iki tarafa iletilir. İki oyuncu da `/ws/match/:matchId` odasına bağlanır.

6. **Pong (`pong`):**
```json
{
  "t": "pong"
}
```

7. **Arkadaşlık İsteği Geldi (`friend_request_received` — best-effort):**
```json
{
  "t": "friend_request_received",
  "id": "req_1",
  "fromUid": "u1",
  "nickname": "Ahmet",
  "avatarId": "m1",
  "photoUrl": null,
  "frame": "classic",
  "createdAtMs": 1730000000000
}
```
- Yeni arkadaşlık isteği alıcının DO'suna kalıcı olarak yazıldıktan sonra yalnızca açık `/ws/user` soketlerine iletilir; çevrimdışıysa sessizce atlanır.

8. **Arkadaşlık İsteği Kabul Edildi (`friend_request_accepted` — best-effort):**
```json
{
  "t": "friend_request_accepted",
  "uid": "u2",
  "nickname": "Zeynep",
  "avatarId": "f1",
  "photoUrl": null,
  "frame": "classic"
}
```
- Normal kabulde isteği gönderene, karşılıklı otomatik kabulde her iki tarafa iletilir. Reddetme, engelleme ve arkadaş silme işlemlerinde olay gönderilmez (gizlilik).

9. **Oda Daveti (`room_invite_send` -> `room_invite_sent` / `room_invite_received` / `room_invite_error`):**
- İstemci -> Sunucu:
  ```json
  { "t": "room_invite_send", "toUid": "u2", "roomCode": "K7M9P2" }
  ```
- Sunucu -> Gönderen (`room_invite_sent`):
  ```json
  { "t": "room_invite_sent", "inviteId": "inv_1", "toUid": "u2" }
  ```
- Sunucu -> Alıcı (`room_invite_received`):
  ```json
  {
    "t": "room_invite_received",
    "inviteId": "inv_1",
    "fromUid": "u1",
    "nickname": "Ahmet",
    "avatarId": "m1",
    "photoUrl": null,
    "frame": "classic",
    "roomCode": "K7M9P2",
    "expiresAtMs": 1730000300000
  }
  ```
- Sunucu -> Gönderen (`room_invite_error`):
  ```json
  { "t": "room_invite_error", "toUid": "u2", "code": "not_friends" }
  ```
  - Hata kodları: `"not_friends"`, `"friend_offline"`, `"friend_busy"`, `"room_not_active"`, `"invite_rate_limited"`, `"invite_unavailable"` (engel, silinmiş hesap veya misafir için bilgi sızdırmayan nötr kod).
- **Oda Daveti Kuralları:**
  - Yalnızca karşılıklı arkadaşlar gönderebilir; `allowMatchRequests` ayarına **bağlı değildir**.
  - Alıcı `/ws/user` üzerinde çevrimiçi (ön planda) ve `presence !== 'busy'` olmalıdır. FCM push bildirimi yoktur; çevrimdışı alıcıya `friend_offline` döner.
  - Davetler **ephemeral** (yalnızca bellek içi) tutulur; kalıcı SQLite yazımı yapılmaz ve DO yeniden başlarsa kaybolur.
  - Gönderen dakikada en fazla **5** davet gönderebilir; aynı alıcıya aynı oda için tekrar gönderim idempotent olarak mevcut `inviteId` ile `room_invite_sent` döner (tekrar push yapmaz).
  - Alıcı daveti kabul etmek için mevcut `/ws/matchmaking` `join_room` mesajıyla odaya katılır; ayrı kabul mesajı yoktur.
  - `expiresAtMs`, Matchmaker'daki aktif odanın `expiresAt` değerine eşittir (en fazla 5 dk).

#### HTTP Ayar Uç Noktası: `PUT /me/settings`
Kullanıcının maç isteklerini açıp kapatmasını sağlar (varsayılan: açık / true):
```http
PUT /me/settings
Authorization: Bearer <token>
Content-Type: application/json

{
  "allowMatchRequests": false
}
```
**Yanıt (200 OK):**
```json
{
  "ok": true,
  "allowMatchRequests": false
}
```

#### Kurallar ve Mimari İlkeler
- **İstek Ömrü (TTL):** 45 saniyedir (`expiresAtMs = now + 45000`). Gönderen uygulamada ekran değiştirse dahi istek arka planda canlı kalır.
- **Bekleme Süresi (Cooldown):** Bir istek reddedildiğinde veya 45 sn dolduğunda, gönderenin aynı kişiye tekrar istek gönderebilmesi için 45 sn beklemesi gerekir (`cooldown_active`). İptal edilen isteklerde cooldown uygulanmaz.
- **Hız Sınırı (Rate Limit):** Kullanıcı dakikada en fazla 3 istek gönderebilir (`rate_limited`).
- **Eşzamanlı İstek Sınırı:** Bir kullanıcının aynı anda en fazla 1 bekleyen giden ve 1 bekleyen gelen isteği olabilir.
- **Karşılıklı Eşzamanlı İstek (Cross-Request):** İki oyuncu aynı anda birbirine istek gönderirse sunucu bunu fark eder ve beklemeden otomatik kabul sayıp maçı kurar.
- **Gizlilik Kuralı:** Alıcının çevrimdışı olması, meşgul olması, ayarı kapatmış olması, engelli olması veya silinmiş olması gönderene hiçbir şekilde ayırt ettirilmez; yeknesak `unavailable` iletilir.
- **Tür Mirası:** Profilden gönderilen tüm istekler DOSTLUK (`friendly`) maçıdır. Maç sonu rövanş istekleri bitmiş maçın türünü (`ranked` veya `friendly`) aynen korur.
- **Alarm Multiplexing:** Cloudflare Workers tek alarm kısıtına uygun olarak tombstone silme alarmı ile istek zaman aşımı alarmları en yakın zamana göre (`scheduleNextAlarm`) birlikte yönetilir.
- **Hesap Silme:** `deleteProfile` çağrıldığında kullanıcının tüm açık WebSocket'leri `4001, "account_deleted"` koduyla sonlandırılır.

---

## 4. Deneme Görünürlük ve Gizlilik Kuralları (Attempt Visibility)

- **Tekrarlanan Cevaplar (`repeated` / `alreadySaid`):**
  - Kendisinin veya rakibin daha önce verdiği bir cevabı tekrar yazan oyuncuya `{ "t": "feedback", "kind": "alreadySaid" }` iletilir.
  - Aktif tur sırasında (`roundActive: true`) tekrarlanan cevaplar `state.attempts` listesine eklenmez; böylece chat akışına balon olarak girmez.
  - Tur bittikten sonra (`roundEnded`) ve maç detayında (`final.rounds`) ham deneme kaydı korunur.

- **Yakın Deneme Gizlilik Kuralları (Near-Miss Secrecy):**
  - **Aktif Tur Sırasında (`roundActive`):**
    - Henüz söylenmemiş bir cevaba yakın olan tüm yanlış denemeler (`isClose === true`), tur bitene kadar **yalnızca sahibine** gösterilir.
    - İpucu verilmişse (`hintShown === true`): Balon olarak gizlenir, sadece sahibine "Çok yakın!" ipucu kutusu görünür.
    - İpucu hakkı bittiği için ipucu verilmemişse (`hintShown === false`): Sahibine normal kırmızı yanlış balon görünür, rakibe **hiç gösterilmez** (rakibin ipucu / kopya alması engellenir).
  - **Tur Bittikten Sonra ve Maç Detayında:**
    - Tüm denemeler her iki oyuncuya da açıkça görünür.

---

## 5. Bağlantı Kopması, Yeniden Bağlanma ve Terk

1. **Aynı UID ile Yeni Bağlantı Açılması:**
   - Eski WebSocket bağlantısı kod `4000` (`"replaced"`) ile kapatılır; maç durumu korunur.
2. **Beklenmeyen Bağlantı Kopması:**
   - Oyuncu koptuğunda, bağlı kalan rakibe `opponentConnected: false` bilgisi iletilir.
   - Kopma zamanlayıcısı başlar (Normal: 30 saniye, Hızlı mod: 3 saniye).
3. **Süre İçinde Geri Dönüş:**
   - Oyuncu süre dolmadan `/ws/match/:matchId` adresine yeniden bağlandığında sayaç iptal edilir.
   - Rakibe `opponentConnected: true` bilgisi iletilir.
4. **Süre Aşımı ve Hükmen Mağlubiyet:**
   - Belirlenen sürede geri dönmeyen oyuncu maçı terk etmiş sayılır (`endedBy: "forfeit"`).
   - Bağlı kalan rakip maçı kazanır.
5. **Hiç Bağlanmama Durumu:**
   - Eşleşme sağlandıktan sonra bir oyuncu odaya bağlanır, diğeri belirlenen süre içinde (Normal: 10 saniye, Hızlı: 3 saniye) hiç bağlanmazsa maç `voided` olarak iptal edilir.

---

## 6. Zamanlayıcı Süreleri (Timers)

| Zamanlayıcı | Normal Süre | Hızlı Test Modu (`FAST_TIMERS=true`) | Açıklama |
|---|---|---|---|
| Hamle Süresi (`answerSeconds`) | 20 sn | 3 sn | Oyuncunun doğru cevap vermek için sahip olduğu süre |
| Tur Geçiş Süresi (`roundTransitionMs`) | 2000 ms | 500 ms | Tur sonu ile yeni turun başlaması arasındaki bekleme |
| Bağlantı Kopma Toleransı (`disconnectTimeoutMs`) | 30 sn | 3 sn | Kopan oyuncunun geri dönmesi için tanınan süre |
| İlk Bağlantı Bekleme (`connectTimeoutMs`) | 10 sn (Arkadaş: 15 sn) | 3 sn (Arkadaş: 4.5 sn) | Eşleşme sonrası oyuncuların odaya ilk bağlantısını bekleme. Arkadaş düellolarında 3.5 sn'lik eşleşme tanıtım ekranı ve WhatsApp geçiş payı nedeniyle 15 sn uygulanır. |
| Oda Temizlik Süresi (`cleanupMs`) | 10 dk | 5 sn | Maç bittikten sonra DO SQLite verilerinin silinmesi |

---

## 7. Geliştirme Bayrakları (`.dev.vars`)

| Bayrak | Değerler | Varsayılan | Amaç |
|---|---|---|---|
| `ALLOW_DEV_AUTH` | `"true"` / `"false"` | `"false"` | Geliştirme ortamında `dev:<uid>` token'larına izin verir. |
| `FAST_TIMERS` | `"true"` / `"false"` | `"false"` | E2E ve otomatik testlerin saniyeler içinde tamamlanması için zamanlayıcıları hızlandırır. |

---

## 8. HTTP REST API Uç Noktaları

Tüm isteklerde `Authorization: Bearer <token>` başlığı zorunludur. Silinmiş hesaplar tüm uçlardan `410 Gone` alır.

### Profil ve Hesap
- `GET /me`: Kullanıcı profilini (`uid`, `nickname`, `coins`, `stats`: `{ played, won, lost, correctAnswers }`, `currentStreak`, `maxStreak`, `achievements`: `[{ id, unlockedAt, count }]`, `createdAt`, `equippedFrame`, `avatarId`, `energy`, `adRewards`, `dailyCalendar`, `isGuest`) döndürür. İstatistikler yalnızca ranked online maçları içerir (bot ve arkadaş düellosu sayılmaz). `winRate` sunucudan dönmez; istemcide `won / played` oranıyla hesaplanır. Mevcut kullanıcılarda doğru cevap sayacı güncelleme anından itibaren birikir.
  - **Ödüllü Reklam Kotası (`adRewards`):** Geriye uyumlu olarak `{ "enabled": true, "energy": { "remaining": 10, "cap": 10 }, "coins": { "remaining": 10, "cap": 10 }, "nextClaimAtMs": null, "energyAmount": 1, "coinsAmount": 15 }` alanını içerir. Miktarlar ve sınırlar sunucu yapılandırmasından (`wrangler.jsonc` vars) gelir.
  - **Başarımlar ve Seri Sayaçları:** Yanıtta kullanıcının bugüne kadar açtığı tüm başarımların listesi (`achievements`), güncel galibiyet serisi (`currentStreak`) ve ulaşılan en yüksek galibiyet serisi (`maxStreak`) yer alır. Her başarım öğesinde `count` alanı bulunur (varsayılan `1`). Seri başarımları (`streak_3`, `streak_5`, `streak_10`) tekrarlanabilirdir: `currentStreak` bir galibiyetle tam olarak `3`, `5` veya `10` olduğunda ilgili başarımın `count` değeri `+1` artar (ör. `4`’e çıkınca artmaz; seri sıfırlanıp yeniden `3`’e ulaşınca artar). İlk açılışta `unlockedAt` ve `match_id` kaydedilir ve maç sonu `unlockedAchievements` listesinde bildirim tetiklenir; tekrarlarda `unlockedAt` değişmez ve `unlockedAchievements` listesine eklenmez (bildirim yok). Eski kullanıcılar için ilk istekte sessiz backfill yapılır ve geçmiş sayaçlarına denk gelen başarımlar `count: 1` ile profile otomatik olarak işlenir.
  - **Misafir (Anonim) Kullanıcılar:** Token'daki `firebase.sign_in_provider === 'anonymous'` olduğunda sunucu `isGuest: true` işaretler ve kullanıcıya otomatik olarak deterministik `"M-" + 4 haneli rakam` (örn. `M-4821`, 1000..9999 aralığında) takma adı atar. Mevcut tüm misafir hesaplar ilk istekte tembelce bu ada çevrilir. Misafirlik bayrağı tek yönlüdür (`1 -> 0`); Google'a bağlanan hesap bir daha misafir olamaz.
  - **İadeli Çerçeve Geçişi (`frameMigration`):** `clientBuild >= 11` istemciden gelen istekte kullanıcının sahip olduğu emekli çerçeveler varsa otomatik olarak envanterden silinir, bedelleri bakiye (`coins`) alanına eklenir ve kuşanılmışsa çerçeve `'classic'`e çekilir. Bu geçiş ilk kez yapıldığında yanıtta opsiyonel `frameMigration` nesnesi döner:
    ```json
    {
      "frameMigration": {
        "refundedCoins": 400,
        "removedFrames": ["mint", "neon"]
      }
    }
    ```
    Geçiş daha önce yapılmışsa veya emekli çerçeve yoksa bu alan yanıtta yer almaz. İade jetonları `daily_coins` sayacını etkilemez (günlük maç kazanç tavanına dahil edilmez).
- `PUT /me/nickname`: Takma ad belirler veya günceller (`{ "nickname": "..." }`).
  - **Misafir (Anonim) Kilidi:** Misafir kullanıcılar takma ad belirleyemez veya değiştiremez. Misafir token ile yapılan isteklerde kural olarak `403 Forbidden` döner (`{ "error": "guest_nickname_locked", "message": "Misafir hesaplar takma ad değiştiremez. Özel takma ad belirlemek için Google ile giriş yapmalısın." }`).
  - **Geriye Dönük Uyumluluk Katmanı (`X-App-Build < 13`):**
    - Yayındaki eski istemcilerin (v1.0.0+12 ve öncesi) misafir açılışında takma ad sorma ekranında kilitlenip kalmasını önlemek için geçici bir uyum katmanı devrededir (`GUEST_NICKNAME_LOCK_MIN_BUILD = 13`, ortam değişkeniyle üzerine yazılabilir).
    - İstemciden gelen `X-App-Build < 13` (veya başlık yok/0) ise:
      Sunucu gönderilen yeni takma adı yok sayar, profili değiştirmez ve `200 OK` ile mevcut `M-####` sistem adını döner (`{ "ok": true, "nickname": "M-####" }`). Eski istemci bunu başarı kabul ederek ana ekrana ilerler ve yerel önbelleğine doğru `M-####` adını kaydeder.
    - İstemci `X-App-Build >= 13` ise: Doğrudan `403 Forbidden` (`guest_nickname_locked`) döner.
    - **Kaldırılma Planı:** Yapı 13 (v1.0.0+13) mağaza dağıtımı tamamlanıp eski sürümlerin trafiği kritik eşiğin altına indiğinde, bu uyum katmanı sunucudan kaldırılacak ve tüm misafir `PUT /me/nickname` istekleri koşulsuz olarak 403 dönecektir.
  - İlk takma ad belirleme serbesttir ve kotaya sayılmaz (Google hesabına bağlandıktan sonra otomatik atanan sistem adı `M-####` ilk özel adla değiştirilirken 24 saatlik süre kısıtı uygulanmaz, hak düşmez).
  - Sonraki takma ad değişiklikleri için **24 saatlik kayan pencerede en fazla 2 değişiklik hakkı (NICKNAME_MAX_CHANGES = 2, NICKNAME_WINDOW_MS = 24 saat)** uygulanır.
  - Sınır dolmadan gelen isteklerde `429 Too Many Requests` döner (`{ "error": "nickname_cooldown", "message": "Takma adını 24 saat içinde en fazla 2 kez değiştirebilirsin. Bir sonraki değişiklik hakkın: 14 saat sonra.", "remainingSeconds": 50400 }`). Yanıtta ayrıca `Retry-After: <saniye>` başlığı bulunur. Hak bittiğinde sonraki hak zamanı pencere içindeki en eski değişikliğin zamanı + 24 saattir.
  - Sistem tarafından ayrılmış takma adlar (RESERVED: admin, moderator, sistem, destek, support, kelimevs, riestudio, yetkili, official vb. varyasyonları) ve misafir oyuncular için ayrılmış `M-####` kalıbı (M-1234, m-1234, M 1234, m_1234 vb.) seçilemez; seçilirse `400 Bad Request` döner (`{ "error": "reserved_nickname", "message": "Bu takma ad sistem tarafından ayrılmıştır, lütfen başka bir ad seçin." }`).
  - Takma ad 3-16 karakter uzunluğunda olmalı, yalnızca harf, rakam ve alt çizgi içermelidir (`400 invalid_nickname`).
- `DELETE /me`: Hesabı siler (`200 OK`, 24 saatlik tombstone kaydı bırakır). Ayrıca `ReportStore` içinde silinen kullanıcının yazdığı (`reporter_uid = uid`) rapor satırlarındaki serbest metin `details` alanını `NULL` yapar (rapor satırının kendisi ve diğer alanlar korunur; bu temizleme adımı hata toleranslıdır ve hesap silmeyi engellemez).
- `PUT /me/frame`: Avatar çerçevesini kuşandırır (`{ "frameId": "..." }`).
  - Sahip olunmayan çerçeve için `400 item_not_owned` döner.
  - `clientBuild >= 11` istemcilerde emekli bir çerçeve kuşanılmaya çalışılırsa `400 item_retired` döner (`{ "error": "item_retired", "message": "Bu çerçeve emekliye ayrılmıştır ve artık kuşanılamaz" }`).
  - Başarılı kuşanmada liderlik tablosundaki çerçeveyi de günceller.
- `POST /me/avatar`: Kullanıcının gömülü avatar kimliğini günceller (`{ "avatarId": "m1" }`). Misafirler dahil tüm kimliği doğrulanmış kullanıcılar çağırabilir.
  - Geçerli değerler: `m1`, `m2`, `m3`, `m4`, `f1`, `f2`, `f3`, `f4` (varsayılan: `m1`).
  - Whitelist dışı veya string olmayan değerlerde `400 invalid_avatar` (geçersiz JSON gövdesinde `400 bad_request`), silinmiş hesapta `410 account_deleted` döner.
  - Başarılı yanıt (`200 OK`): `{ "ok": true, "avatarId": "m1" }`. Liderlik tablosundaki `avatarId` alanı da güncellenir.

### Ödüllü Reklamlar (Ad Rewards)
- **Not:** Bu aşama istemci beyanı + sunucu günlük sınırı modelidir; AdMob Server-Side Verification (SSV) gerçek AdMob hesabı ile sonraki fazda eklenecektir. Ödül miktarları (`AD_REWARD_ENERGY_AMOUNT`, `AD_REWARD_COINS_AMOUNT`), günlük sınırlar (`AD_REWARD_ENERGY_DAILY_CAP`, `AD_REWARD_COINS_DAILY_CAP`) ve bekleme süresi (`AD_REWARD_MIN_INTERVAL_SECONDS`) sunucu yapılandırmasından gelir.
- `POST /ads/reward`: Firebase Bearer token ile doğrulanır (gövde sınırı `4 KB`).
  - İstek: `{ "type": "energy" | "coins", "claimId": "<8-64 karakter [A-Za-z0-9_-]>" }`
  - Başarılı (`200 OK`): `{ "ok": true, "type": "coins", "granted": true, "coins": 115, "energy": { ... }, "remainingToday": { "energy": 10, "coins": 9 }, "nextClaimAtMs": 1700000060000 }` (aynı `claimId` tekrarında `granted: false, alreadyProcessed: true` ile idempotent döner).
  - Hatalar: `400 invalid_type` / `invalid_claim_id`, `401 unauthorized`, `409 energy_full` (enerji zaten tam ise sınırdan düşülmez), `410 account_deleted`, `413 payload_too_large`, `429 too_soon` (`retryAfterSeconds`, `nextClaimAtMs`), `429 daily_limit_reached` (`remainingToday`), `503 ads_disabled`. Reklam jetonları `daily_coins` maç tavanına ve liderlik tablosuna etki etmez.

### Günlük Giriş Takvimi (7 Günlük, Sıfırlanmayan)
- `GET /me` içindeki `dailyCalendar` alanı:
  `{ "enabled": true, "dayIndex": 0, "canClaimToday": true, "claimedToday": false, "todayReward": { "coins": 20, "energy": 0 }, "rewards": [ ...7 öğe... ], "nextResetAtMs": 1765054800000 }`.
- `POST /calendar/claim`: Kimlik doğrulamalı (`Authorization: Bearer ...`). Bir `Europe/Istanbul` gününde en fazla 1 talep kabul edilir; gün kaçırılması `dayIndex`'i sıfırlamaz veya ilerletmez.
  - Başarılı (`200 OK`): `{ "ok": true, "coins": 20, "energy": 0, "dayIndexAfter": 1, "balance": 120, "energyState": { ... }, "dailyCalendar": { ... } }`.
  - Enerji ödülü (`4.` ve `7.` gün `+1` enerji) `overflowMax` (`8`) sınırına kadar verilir; zaten `8` ise enerji eklenmez (`energy: 0`) ama jeton ödülü yine verilir.
  - Hatalar: `401 unauthorized`, `409 already_claimed` (`dailyCalendar` ile), `410 account_deleted`, `503 calendar_disabled` (`dailyCalendar` ile).

### Mağaza (Store) ve İstemci Sürüm Filtreleme (`X-App-Build`)
- **`X-App-Build` Başlığı:** HTTP isteklerinde gönderilen tamsayı istemci derleme numarasıdır (örn. `X-App-Build: 11`). Başlık eksikse veya sayısal değilse sunucu bunu `0` kabul eder.
- **Katalog ve Sürüm Filtresi:** Çerçevelerin `minClientBuild` ve `retiredFromBuild` değerleri vardır:
  - Prosedürel çerçeveler: `classic` hariç 7 tanesi (`mint`, `sunset`, `ocean`, `gold`, `neon`, `rainbow`, `diamond`) `retiredFromBuild: 11` olarak işaretlenmiştir. `classic` (ücretsiz) kalıcıdır.
  - Yeni görsel PNG çerçeveler: `gear` (100), `emerald` (150), `bronze_engraved` (250), `ice` (250), `nazar` (300), `silver_engraved` (400), `gold_leaf` (600), `sakura` (700), `vine` (900) için `minClientBuild: 11`.
  - `clientBuild < 11`: Eski 8 prosedürel çerçeve listelenir, satın alınabilir ve kuşanılabilir.
  - `clientBuild >= 11`: Emekli çerçeveler `GET /store` listesinden gizlenir; sadece `classic` ve 9 görsel çerçeve (toplam 10) listelenir.
- `GET /store`: Mağaza durumu ve katalog ürünlerini döndürür. İstemci `clientBuild >= 11` ise arka planda iadeli geçişi de tetikler:
  ```json
  {
    "coins": 100,
    "equippedFrame": "classic",
    "items": [
      {
        "id": "classic",
        "name": "Klasik",
        "cost": 0,
        "description": "Sade ve şık orijinal kenarlık",
        "order": 1,
        "isOwned": true,
        "isEquipped": true,
        "kind": "procedural"
      },
      ...
      {
        "id": "emerald",
        "name": "Zümrüt",
        "cost": 150,
        "description": "Zarif zümrüt taşlarıyla işlenmiş çerçeve",
        "order": 12,
        "isOwned": false,
        "isEquipped": false,
        "kind": "visual",
        "tier": "medium"
      },
      {
        "id": "sakura",
        "name": "Kiraz Çiçeği",
        "cost": 700,
        "description": "Bahar esintili zarif kiraz çiçeği çerçevesi",
        "order": 13,
        "isOwned": false,
        "isEquipped": false,
        "kind": "visual",
        "tier": "premium"
      }
    ]
  }
  ```
- `POST /store/purchase`: Jetonla avatar çerçevesi satın alır (`{ "itemId": "sakura" }`).
  - Başarılı: `200 OK` (`{ "success": true, "itemId": "sakura", "coins": ... }`).
  - Yetersiz bakiye: `402 Payment Required` (`{ "error": "not_enough_coins", "coins": ... }`).
  - Zaten sahip olunan ürün: `400 Bad Request` (`{ "error": "already_owned" }`).
  - Yetersiz istemci sürümü (`minClientBuild > clientBuild`): `400 Bad Request` (`{ "error": "unsupported_client_version", "message": "Bu çerçeveyi satın almak için uygulamanızı güncelleyin" }`).
  - Emekli ürün (`clientBuild >= retiredFromBuild`): `400 Bad Request` (`{ "error": "item_retired", "message": "Bu çerçeve emekliye ayrılmıştır ve artık satın alınamaz" }`). Bakiye düşmez.
  - Geçersiz ürün: `400 Bad Request` (`{ "error": "invalid_item" }`).
- `PUT /me/frame`: Avatar çerçevesini kuşandırır (`{ "frameId": "..." }`). Sahip olunmayan çerçeve için `400 item_not_owned` döner. Liderlik tablosundaki çerçeveyi de günceller. Sahiplik varsa sürüm kontrolü uygulanmaz.
- **Eski İstemci Uyumluluğu:** Liderlik tablosu (`GET /leaderboard`) ve maç mesajlarında (`opponentFrame` vb.) hiçbir filtreleme yapılmaz; yeni çerçeve kimlikleri doğrudan iletilir. Eski istemciler bilinmeyen kimliklerle karşılaştığında çökmeden `'classic'` (Klasik) çerçeveye güvenli bir şekilde geri düşer.

### Liderlik Tablosu
- `GET /leaderboard`: Haftalık ilk 100 oyuncuyu ve istek yapanın sırasını döndürür. Her öğede `uid` (oyuncu kimliği), `nickname`, `wins`, `isMe`, `frame` (varsayılan: `"classic"`) ve `avatarId` (varsayılan: `"m1"`) yer alır.
- `POST /admin/leaderboard/seed` (Yalnızca Yerel Geliştirme): Güncel hafta için toplu test oyuncusu ekler (`{ "entries": [...] }`). Canlı ortamda 403 Forbidden ile engellenmiştir.
- `POST /admin/leaderboard/clear` (Yalnızca Yerel Geliştirme): Tablodaki `seed_` ön ekli test oyuncularını temizler. Gerçek kullanıcılara dokunmaz. Canlı ortamda 403 Forbidden ile engellenmiştir.

### Herkese Açık Oyuncu Profili ve Kullanıcı Aksiyonları

Tüm isteklerde `Authorization: Bearer <token>` başlığı zorunludur. `uid` parametresi `^[a-zA-Z0-9_-]{1,128}$` kuralına uymalıdır; geçersiz biçimlerde `400 Bad Request` (`{"error": "invalid_uid"}`) döner.

#### Herkese Açık Profil Sorgulama: `GET /users/:uid/public`
Hedef oyuncunun herkese açık profil bilgilerini döndürür. Salt-okunurdur; var olmayan UID için asla profil oluşturmaz (sıfır yan etki).
- **Başarılı Yanıt (200 OK):**
  ```json
  {
    "uid": "target_user_uid",
    "nickname": "Sevbans",
    "equippedFrame": "classic",
    "avatarId": "m1",
    "stats": {
      "played": 142,
      "won": 88,
      "lost": 54,
      "winRate": 62
    },
    "isBlocked": false,
    "blockId": null,
    "isGuest": false,
    "achievements": [
      { "id": "first_match", "unlockedAt": 1700000000000, "count": 1 },
      { "id": "streak_3", "unlockedAt": 1700000500000, "count": 4 }
    ],
    "friendshipStatus": "none",
    "requestId": "req_optional_when_pending"
  }
  ```
  - `stats`: Yalnızca rekabetçi ranked maçları içerir (arkadaş düellosu sayılmaz). `winRate`, `played === 0` ise `0`, aksi halde `Math.round((won / played) * 100)` olarak sunucu tarafından hesaplanmış tam sayı yüzdedir.
  - `isBlocked`: İstek yapan kullanıcının bu oyuncuyu engelleyip engellemediği.
  - `blockId`: Engellendiyse ilgili engelleme kaydının UUID kimliği, aksi halde `null`.
  - `isGuest`: Kullanıcının misafir olup olmadığı (istemcide rozet gösterimi için).
  - `achievements`: Hedef oyuncunun açtığı başarımlar (`[{ id, unlockedAt, count }]`; hiç yoksa `[]`). Salt-okunurdur; bu uç noktadan backfill/yazma yapılmaz.
  - `friendshipStatus`: İzleyen kullanıcıya göre arkadaşlık durumu: `'none' | 'pending_out' | 'pending_in' | 'friends' | 'unavailable'`. Kendi profili, misafir izleyici, misafir hedef veya engelli durumda `'unavailable'` döner.
  - `requestId`: Yalnızca `friendshipStatus` değeri `'pending_out'` veya `'pending_in'` iken ilgili bekleyen arkadaşlık isteğinin kimliğini içerir (aksi halde alanda yer almaz).
  - Kullanıcı kendi UID'si için bu ucu çağırdığında da `200 OK` döner (`isBlocked: false, blockId: null`).
  - **Hassas Veri Koruması:** `coins`, `energy`, `email`, `token`, `correctAnswers`, `createdAt` gibi iç/özel alanlar ASLA dönülmez.
- **Hata Durumları:**
  - `401 Unauthorized`: Yetkisiz veya geçersiz token.
  - `400 Bad Request`: `{"error": "invalid_uid"}`
  - `404 Not Found`: `{"error": "not_found", "message": "Kullanıcı bulunamadı"}` (UID hiç var olmamışsa veya `bot` / `bot_*` bot kimliğiyse)
  - `410 Gone`: `{"error": "deleted", "message": "Hesap silinmiş"}` (Hesap silinmişse / tombstone)

#### Profil Üzerinden Oyuncu Bildirimi ve Fotoğraf Moderasyonu
- `POST /users/:uid/report`: Profil üzerinden oyuncu bildirimi (`{ "reason": "inappropriate_nickname" | "cheating" | "profile_photo" | "other", "details"?: string }`). `details` alanı opsiyoneldir ve yalnızca `reason === "other"` için temizlenerek (en fazla 300 karakter) saklanır; diğer sebeplerde yok sayılıp `null` kaydedilir. `profile_photo` sebebinde `match_id` anahtarı `photo_<targetUid>` olarak saklanır (diğer sebeplerle çakışmaz) ve farklı kullanıcılardan gelen bildirim sayısı `PHOTO_AUTO_BLOCK_REPORTS` (varsayılan 3) eşiğine ulaştığında hedefin `photoBlocked` bayrağı otomatik `true` olur.
- `POST /admin/users/:uid/photo-block` (Admin Token): Kullanıcının Google profil fotoğrafını yönetici kararıyla gizler veya açar (ayrıntılı sözleşme için aşağıdaki yönetici bölümüne bakın).
- `GET /admin/user-reports` (Admin Token, **tercih edilen**): Şikayet edilen kullanıcı başına tüm sebepleri (`inappropriate_nickname`, `cheating`, `profile_photo`, `other`) birleştirerek listeler.
- `DELETE /admin/user-reports/:uid` (Admin Token, **tercih edilen**): Hedef kullanıcının tüm şikayetlerini veya belirli bir sebebe ait şikayet satırlarını kapatır/siler.
- `GET /admin/photo-reports` (Admin Token, geriye uyumluluk): Yalnızca `profile_photo` şikayeti almış kullanıcıları fotoğraflarıyla birlikte listeler (yeni entegrasyonlarda `GET /admin/user-reports` tercih edilir).
- `DELETE /admin/photo-reports/:uid` (Admin Token, geriye uyumluluk): Hedef kullanıcının `profile_photo` şikayet satırlarını kapatır/siler (yeni entegrasyonlarda `DELETE /admin/user-reports/:uid` tercih edilir).

#### Profil Üzerinden Oyuncu Engelleme: `POST /users/:uid/block`
Hedef oyuncuyu istek yapan kullanıcının engellenenler listesine ekler.
- **İdempotentlik:** Zaten engelliyse mevcut `blockId` ile `200 OK` döner.
- **Başarılı Yanıt (200 OK):**
  ```json
  {
    "ok": true,
    "blockId": "c8b211a5-8c34-4537-8091-a64d1f2a36b1"
  }
  ```
- **Hata Durumları:**
  - `400 Bad Request`: Kendini engelleme (`{"error": "cannot_block_self"}`), geçersiz UID (`{"error": "invalid_uid"}`) veya 100 kişi sınırı dolmuşsa (`{"error": "block_limit_reached"}`).
  - `404 Not Found`: `{"error": "not_found"}`
  - `410 Gone`: `{"error": "deleted"}`

#### Profil Üzerinden Engeli Kaldırma: `DELETE /users/:uid/block`
Hedef oyuncunun engelini kaldırır.
- **İdempotentlik:** Kullanıcı zaten engelli değilse de `200 OK` döner.
- **Başarılı Yanıt (200 OK):**
  ```json
  {
    "ok": true
  }
  ```

#### Profil Üzerinden Oyuncuyu Bildirme: `POST /users/:uid/report`
> **Not:** Bu uç nokta istemci arayüzünde herkese açık profil ekranı (`PublicProfileScreen`) üzerinden aktiftir. (Maç içi `POST /matches/:matchId/report` ucu ise sunucuda korunmakta olup istemci arayüzünde kullanılmamaktadır.)

Hedef oyuncuyu `ReportStore` üzerinden inceleme amacıyla yönetici havuzuna bildirir. Maça bağlı olmadığı için sentetik `matchId` olarak `profile_photo` sebebinde `"photo_<uid>"`, diğer sebeplerde `"profile_<uid>"` kullanılır.
- **İstek Gövdesi:**
  ```json
  {
    "reason": "inappropriate_nickname" | "cheating" | "profile_photo" | "other",
    "details": "İsteğe bağlı açıklama metni (yalnızca reason === \"other\" için)"
  }
  ```
  - `details` (opsiyonel `string`):
    - Yalnızca `reason === "other"` iken işlenir ve saklanır; diğer sebeplerde gönderilse bile yok sayılıp `null` kaydedilir (hata dönmez).
    - Eksik, `null`, boş veya yalnızca boşluk/kontrol karakterlerinden oluşuyorsa `null` kaydedilir (eski istemcilerle tam uyumlu).
    - `reason === "other"` iken `string` dışındaki tipler `400 invalid_details` döner.
    - Temizleme kuralları: `\r\n` ve `\r` -> `\n`; kontrol (`\u0000-\u0008`, `\u000B`, `\u000C`, `\u000E-\u001F`, `\u007F`) ve bidi (`\u202A-\u202E`, `\u2066-\u2069`) karakterleri silinir; `trim` uygulanır; ardışık 3+ satır sonu en fazla 2'ye indirilir.
    - Temizleme sonrası karakter uzunluğu (`Array.from(text).length`) **300** karakteri aşarsa `400 invalid_details` döner.
    - Serbest metin gizlilik gereği sunucu günlüklerine veya hata mesajlarına yazılmaz; raporlar 90 gün sonra otomatik temizlenir ve `DELETE /me` ile hesabı silinen raporlayanın yazdığı `details` alanları `NULL` yapılır.
- **Başarılı Yanıt (200 OK):**
  ```json
  {
    "ok": true
  }
  ```
- **Hata Durumları:**
  - `400 Bad Request`: Geçersiz sebep (`{"error": "invalid_reason"}`), geçersiz açıklama metni (`{"error": "invalid_details"}`), kendini bildirme (`{"error": "cannot_report_self"}`) veya geçersiz UID (`{"error": "invalid_uid"}`).
  - `404 Not Found`: `{"error": "not_found"}`
  - `409 Conflict`: Aynı hedef profil için mükerrer bildirim (`{"error": "already_reported"}`).
  - `410 Gone`: `{"error": "deleted"}` (hedef silinmiş) veya `{"error": "account_deleted"}` (istek sahibi silinmiş).
  - `429 Too Many Requests`: 24 saatlik günlük bildirim kotası (10) aşıldığında (`{"error": "daily_limit_exceeded"}`).

### Bot Maçı Güçlendirici Harcama (`POST /powerups/spend`)
Bot maçları istemci cihazında yerel (`MatchController`) çalıştığından ve sunucuda canlı bir maç odası (`MatchRoom`) bulunmadığından, bot maçlarında kullanılan jokerlerin ("Ek süre" ve "Cevap Ver") jeton bedeli bu HTTP endpoint'i üzerinden doğrudan `UserProfile` Durable Object'inden düşülür.

- **Uç Nokta:** `POST /powerups/spend`
- **Kimlik Doğrulama:** `Authorization: Bearer <token>` başlığı zorunludur. Geçersiz veya eksikse `401 Unauthorized` döner (`{ "ok": false, "error": "unauthorized" }`).
- **İstek Başlıkları:**
  - `Authorization: Bearer <token>`
  - `Content-Type: application/json`
  - `X-App-Build: <build>` (opsiyonel istemci derleme numarası)
- **İstek Gövdesi:**
  ```json
  {
    "matchId": "bot:a1b2c3d4-e5f6-7890-abcd-ef1234567890",
    "powerup": "extra_time"
  }
  ```
  - `matchId`: Zorunlu dize. `^bot:[A-Za-z0-9_-]{8,64}$` düzenli ifadesiyle eşleşmelidir. `'bot:'` öneki **ZORUNLUDUR**. Online oda kimlikleri veya öneksiz kimlikler `400 Bad Request` ile reddedilir (bu kısıtlama, istemcinin online bir maçın powerup kaydını önceden yakarak rakibi engellemesini önler).
  - `powerup`: Zorunlu dize. `'extra_time'` veya `'give_answer'` olmalıdır.
  - Gövdede gönderilen fazladan alanlar (özellikle `amount`) sunucu tarafından **YOK SAYILIR**.
- **Fiyatlandırma (Sunucu Belirler):**
  - `extra_time`: 30 jeton (`EXTRA_TIME_COST` ortam değişkeniyle ezilebilir).
  - `give_answer`: 50 jeton (`GIVE_ANSWER_COST` ortam değişkeniyle ezilebilir).
- **İdempotentlik (Mükerrer Harcama Koruması):**
  - Sunucu veritabanında `powerup_purchases` tablosunda `(match_id, powerup)` birincil anahtardır (`PRIMARY KEY`).
  - Aynı `matchId` ve `powerup` kombinasyonu için tekrar istek gönderildiğinde jeton **İKİNCİ KEZ DÜŞMEZ**; sunucu `200 OK` ve `alreadySpent: true` ile güncel bakiyeyi döner. Ağ kesintilerinde aynı `matchId` ile yeniden deneme tamamen güvenlidir.
  - Aynı `matchId` ile farklı bir `powerup` (örn. önce `extra_time`, sonra `give_answer`) gönderildiğinde her biri bağımsız olarak düşülür.
- **Yanıtlar ve Durum Kodları:**
  - `200 OK`: Harcama başarılı veya zaten harcanmış.
    ```json
    { "ok": true, "coins": 70, "alreadySpent": false }
    ```
    *(Mükerrer çağrıda: `{ "ok": true, "coins": 70, "alreadySpent": true }`)*
  - `400 Bad Request`: Geçersiz JSON gövdesi, eksik gövde, geçersiz `matchId` (örn. `bot:` öneki eksik, 8-64 karakter sınırları dışında, geçersiz karakterler) veya bilinmeyen `powerup`.
    ```json
    { "ok": false, "error": "bad_request", "message": "Geçersiz matchId: 'bot:' öneki zorunludur" }
    ```
  - `401 Unauthorized`: Kimliksiz veya geçersiz belirteçli istek.
    ```json
    { "ok": false, "error": "unauthorized" }
    ```
  - `402 Payment Required`: Jeton bakiyesi yetersiz. Bakiye değişmez.
    ```json
    { "ok": false, "error": "not_enough_coins", "coins": 15 }
    ```
  - `410 Gone`: Kullanıcı hesabı silinmiş (tombstone).
    ```json
    { "ok": false, "error": "account_deleted" }
    ```
- **İade (Refund):** Bu endpoint iade işlemi yapmaz; bot maçlarında iade endpoint'i bulunmaz.

### Solo Maç Sonucu Bildirme (`POST /matches/solo` veya `POST /matches/solo/result`)
İstemci tarafında yerel olarak tamamlanan solo maçların sonucunu sunucuya ileterek istatistik, seri, başarım ve jeton ödülü kazanılmasını sağlar.

- **Uç Noktalar:** `POST /matches/solo` (ve alias: `POST /matches/solo/result`)
- **Kimlik Doğrulama:** `Authorization: Bearer <token>` başlığı zorunludur. Geçersiz veya eksikse `401 Unauthorized` (`{"ok": false, "error": "unauthorized"}`).
- **İstek Başlıkları:**
  - `Authorization: Bearer <token>`
  - `Content-Type: application/json`
  - `X-App-Build: <build>` (opsiyonel istemci derleme numarası)
- **Gövde Boyutu Sınırı:** En fazla 4 KB (4096 bayt). Aşılırsa `400 Bad Request` (`{"ok": false, "error": "bad_request"}`).
- **İstek Gövdesi:**
  ```json
  {
    "matchId": "bot:a1b2c3d4-e5f6-7890-abcd-ef1234567890",
    "ticketId": "stk_1234567890abcdef...",
    "outcome": "win",
    "myScore": 2,
    "oppScore": 1,
    "correctAnswers": 5,
    "durationSeconds": 35,
    "endedBy": "normal"
  }
  ```
  - `matchId`: `'win'`, `'loss'` veya `'forfeit'` için zorunlu (`^bot:[A-Za-z0-9_-]{8,64}$`); `'void'` için opsiyonel (verilirse biletin `matchId` değeriyle eşleşmelidir).
  - `ticketId`: Zorunlu dize. Sunucu tarafından `no_opponent` mesajıyla verilen tek kullanımlık bilet kimliğidir (`^stk_[A-Za-z0-9_-]{8,64}$` veya `^[A-Za-z0-9_-]{8,64}$`).
  - `outcome`: Zorunlu dize (`'win'`, `'loss'`, `'forfeit'` veya `'void'`).
  - `myScore`: Sayı (tam sayı, `>= 0`; `'void'` için opsiyonel).
  - `oppScore`: Sayı (tam sayı, `>= 0`; `'void'` için opsiyonel).
  - `correctAnswers`: Sayı (tam sayı, `0 <= correctAnswers <= 50`; `'void'` için opsiyonel).
  - `durationSeconds`: Sayı (opsiyonel; istemcinin beyanı doğrulamada kullanılmaz).
  - `endedBy`: `'win'`, `'loss'` veya `'forfeit'` için zorunlu (`'normal'` veya `'forfeit'`); `'void'` için opsiyonel (`'normal'`, `'forfeit'` veya `'draw_limit_reached'`).
- **İptal / Beraberlik (`outcome: 'void'`) İsteği:**
  ```json
  {
    "ticketId": "stk_1234567890abcdef...",
    "outcome": "void"
  }
  ```
- **Doğrulama ve Güvenlik Kuralları (Sunucu Otoritesi):**
  - *Bilet Doğrulaması (Zorunlu):* İstekte geçerli bir `ticketId` bulunmalıdır. Bilet yoksa `ticket_required`, geçersizse `ticket_invalid`, önceden kullanılmışsa `ticket_already_used`, süresi dolmuşsa `ticket_expired` (HTTP 400) döner. Biletsiz geçiş yolu yoktur.
  - *İptal / Beraberlik (`outcome: 'void'`):* Günlük iade sınırı (`SOLO_VOID_DAILY_REFUND_CAP = 5`) aşılmamışsa geçerli bileti atomik olarak `used = 1` yapar, `processed_matches` tablosuna `'solo_voided'` yazar, 1 enerji iade eder (`counted: false, voided: true, refunded: true`) ve profil sayaçlarına, seriye, başarım listesine, jetona ve lider tablosuna **dokunmaz** (aynı biletle tekrar çağrıda `alreadyProcessed: true, refunded: false` döner). Günlük sınır aşıldıysa bilet terk edilmiş bilet (`solo_abandoned`) gibi kapatılır: `played + 1`, `lost + 1`, `current_streak = 0`, jeton `0`, enerji iade edilmez (`counted: true, voided: false, refunded: false`, varsa açılan başarımlar döner). Aynı bilete `void` sonrası `win`/`loss` (veya `win`/`loss` sonrası `void`) gelirse `400 ticket_already_used` döner.
  - *Skor Tutarlılığı (`roundsToWin = 2`):*
    - `outcome = 'win'`: `myScore == 2` ve `oppScore < 2`. `endedBy` yalnızca `'normal'` olabilir.
    - `outcome = 'loss'` ve `endedBy = 'normal'`: `oppScore == 2` ve `myScore < 2`.
    - `outcome = 'forfeit'` (veya eski istemciler için `outcome = 'loss'`) ve `endedBy = 'forfeit'`: `myScore < 2` ve `oppScore < 2`.
  - *Minimum Süre (Sunucu Otoritesi):* Galibiyet durumunda sunucu saatine göre geçen süre `now - ticket.issued_at >= 20` saniye (`MIN_SOLO_WIN_SECONDS = 20`) olmalıdır. İstemci beyanı yok sayılır. Çok hızlı galibiyetlerde istek `400 Bad Request` (`{"ok": false, "error": "match_too_fast"}`) ile reddedilir ve bilet kullanılmamış (`used = 0`) kalır. `'loss'` durumunda geçen süre `MIN_SOLO_LOSS_SECONDS = 20` saniyenin altındaysa maç yine yenilgi sayılır ancak `0` jeton verilir. `'forfeit'` durumunda her zaman `0` jeton verilir, yenilgi sayılır ve enerji iade edilmez.
  - *Enerji:* Enerji maç başında bilet verilirken atomik olarak düşüldüğü için normal sonuç bildiriminde tekrar düşülmez; yalnızca `outcome: 'void'` yolunda günlük kota dahilinde iade edilir.
  - *Jeton Ödülü:* Sunucu hesaplar (galibiyet 30, mağlubiyet 5). `DAILY_MATCH_COIN_CAP` yapılandırması `'unlimited'` (sınırsız) olarak ayarlanmıştır.
  - *Günlük Güvenlik Tavanı:* Bir kullanıcı için günde en fazla 1000 solo maç sonucu işlenir (`SOLO_DAILY_SAFETY_CAP = 1000`). Tavan aşıldığında hata fırlatılmaz, nötr olarak `ok: true, counted: false, coinsAwarded: 0` dönülür.
  - *İdempotentlik:* Aynı `matchId` tekrar gönderildiğinde bilet kullanılmış olsa dahi 400 verilmez; önceki sonuç `alreadyProcessed: true` bayrağı ile döner (`solo_abandoned` ve `solo_voided` hariç; `solo_voided` yalnız tekrar `void` çağrısında idempotent döner).
  - *Lider Tablosu:* Solo maçlar lider tablosuna puan yazmaz (DO çağrısı yapılmaz).
- **Yanıtlar ve Durum Kodları:**
  - `200 OK`: Sonuç işlendi veya zaten işlenmiş.
    ```json
    {
      "ok": true,
      "counted": true,
      "alreadyProcessed": false,
      "coinsAwarded": 30,
      "coins": 130,
      "energy": {
        "current": 4,
        "max": 5,
        "secondsToNext": 600,
        "isUnlimited": false
      },
      "unlockedAchievements": ["first_match", "first_win"]
    }
    ```
    *(`outcome: 'void'` yanıt örneği:)*
    ```json
    {
      "ok": true,
      "counted": false,
      "voided": true,
      "refunded": true,
      "energy": {
        "current": 5,
        "max": 5,
        "secondsToNext": null,
        "isUnlimited": false
      },
      "unlockedAchievements": []
    }
    ```
    *(`outcome: 'void'` günlük sınır aşıldığında — `solo_abandoned` olarak kapatılır:)*
    ```json
    {
      "ok": true,
      "counted": true,
      "voided": false,
      "refunded": false,
      "energy": {
        "current": 4,
        "max": 5,
        "secondsToNext": 1200,
        "isUnlimited": false
      },
      "unlockedAchievements": ["matches_10"]
    }
    ```
    *(Güvenlik tavanı aşıldığında: `{ "ok": true, "counted": false, "coinsAwarded": 0, "coins": 100, "energy": { ... }, "unlockedAchievements": [] }`)*
  - `400 Bad Request`: Gövde boyutu > 4KB, geçersiz JSON veya doğrulama kuralı ihlali (`{"ok": false, "error": "ticket_required" | "ticket_invalid" | "ticket_already_used" | "ticket_expired" | "match_too_fast" | "bad_request" | "invalid_score" | "invalid_answers"}`).
  - `401 Unauthorized`: Kimliksiz veya geçersiz belirteç (`{"ok": false, "error": "unauthorized"}`).
  - `410 Gone`: Silinmiş hesap (`{"ok": false, "error": "account_deleted"}`).

---

### Kimliksiz Cevap İtirazı ve Öneri Akışı

Maç Detayı ekranındaki üç giriş noktasından (doğru cevapta yazım hatası bildirimi, reddedilen cevap için "Bu doğru sayılmalıydı", soru kartında "Bir önerim var") gelen tek kelimelik geri bildirimler kimliksiz toplu sayaç olarak saklanır.

#### Bildirim Gönderme: `POST /objections`
- **Kimlik Doğrulama:** `Authorization: Bearer <token>` (yalnızca günlük limit ve gün içi tekrar kontrolü için kullanılır; `uid` kalıcı itiraz deposuna **yazılmaz**).
- **İstek Gövdesi (YALNIZCA bu 3 alan):**
  ```json
  {
    "questionId": "q_123",
    "word": "İstanbul",
    "type": "typo_in_answer" | "should_accept" | "suggestion"
  }
  ```
  - `matchId`, `roundIndex`, `attemptIndex`, `uid`, zaman damgası gövdede gönderilmez.
  - Doğrulama: `questionId` 1–128 karakter, `type` belirtilen 3 değerden biri, `word` 1–40 karakter ve `normalize(word)` boş olmamalıdır.
- **Günlük Limit ve Gün İçi Tekrar Kontrolü:**
  - `UserProfile` Durable Object'indeki kısa süreli `daily_objections` tablosunda İstanbul gününe (`Europe/Istanbul`) göre tutulur; gün değiştiğinde eski gün kayıtları otomatik silinir.
  - `objection_key` alanı ham kelime veya `questionId` içermez; `(questionId, normalizedWord, type)` üçlüsünün 128-bit (32 hex) **SHA-256** özetidir.
  - Varsayılan günlük limit: `20` (`MAX_OBJECTIONS_PER_DAY` env ile ayarlanabilir). Limit aşımında `429 Too Many Requests` döner.
  - Aynı kullanıcının aynı gün içinde aynı `(questionId, normalizedWord, type)` üçlüsünü tekrar göndermesi kalıcı sayaca ikinci kez yansıtılmaz (`200 OK`, `{ "ok": true, "duplicate": true }`).
- **Kalıcı Depolama (`ReportStore` DO, `objections` tablosu):**
  - Birincil anahtar: `(question_id, normalized_word, type)`
  - Sütunlar: `count`, `display_word` (en sık görülen ham yazım), `first_at_ms`, `last_at_ms`
  - `uid`, `matchId`, tur ve deneme bilgisi kalıcı depoda **bulunmaz**.
  - Budama: Varsayılan 90 gün TTL (`OBJECTIONS_TTL_DAYS`) ve 10.000 kayıt üst sınırı (`OBJECTIONS_MAX_RECORDS`).
- **Yanıtlar:**
  - `200 OK`: `{ "ok": true, "duplicate": false | true }`
  - `400 Bad Request`: `{ "error": "invalid_json" | "invalid_body" | "invalid_question_id" | "invalid_type" | "invalid_word", "message": "..." }`
  - `401 Unauthorized`: `{ "error": "unauthorized" }`
  - `410 Gone`: `{ "error": "account_deleted" }`
  - `429 Too Many Requests`: `{ "error": "daily_limit_exceeded", "message": "..." }`

#### Yönetici Okuma: `GET /admin/objections`
- **Kimlik Doğrulama:** `Authorization: Bearer <ADMIN_TOKEN>` (`GET /admin/reports` ile aynı yönetici doğrulaması).
- **Sorgu Parametreleri (opsiyonel):**
  - `limit`: Maksimum soru grubu sayısı (varsayılan `50`, en fazla `200`)
  - `questionId`: Belirli bir soruyu filtreler
  - `type`: `typo_in_answer` | `should_accept` | `suggestion`
- **Başarılı Yanıt (`200 OK`):**
  ```json
  {
    "questions": [
      {
        "questionId": "q_123",
        "totalCount": 7,
        "byType": {
          "typo_in_answer": 2,
          "should_accept": 4,
          "suggestion": 1
        },
        "items": [
          {
            "word": "İstanbul",
            "normalizedWord": "istanbul",
            "type": "should_accept",
            "count": 4,
            "firstAtMs": 1733700000000,
            "lastAtMs": 1733705000000
          }
        ]
      }
    ],
    "totalQuestions": 1,
    "totalRecords": 1
  }
  ```
  Gruplar `totalCount` azalan sırada, grup içi öğeler `count` azalan sırada döner.

#### Yönetici Kayıt Silme: `DELETE /admin/objections`
- **Kimlik Doğrulama:** `Authorization: Bearer <ADMIN_TOKEN>` (`GET /admin/objections` ile aynı yönetici doğrulaması).
- **CORS:** `Access-Control-Allow-Methods` içinde `DELETE` ve `OPTIONS` preflight (`204`) desteklenir.
- **Parametreler (JSON gövde veya query string; üçü de zorunlu):**
  ```json
  {
    "questionId": "q_123",
    "normalizedWord": "istanbul",
    "type": "typo_in_answer" | "should_accept" | "suggestion"
  }
  ```
- **Silme Kapsamı:** `ReportStore` içindeki `objections` satırı ile `objection_display_variants` tablosundaki ilgili tüm satırlar tek bir işlemde (transaction) silinir.
- **Yanıtlar:**
  - `200 OK`: `{ "ok": true, "deleted": 1 }` (kayıt yoksa idempotent olarak `200 OK` ve `{ "ok": true, "deleted": 0 }` döner)
  - `400 Bad Request`: `{ "error": "invalid_json" | "invalid_body" | "invalid_question_id" | "invalid_type" | "invalid_word", "message": "..." }`
  - `401 Unauthorized`: `{ "error": "unauthorized" }`

### Yönetici Birleşik Kullanıcı Şikayeti ve Moderasyon Uç Noktaları

> **Not:** CMS paneli için `GET /admin/user-reports` ve `DELETE /admin/user-reports/:uid` uç noktaları tercih edilen birleşik sözleşmedir. Mevcut `GET /admin/photo-reports` ve `DELETE /admin/photo-reports/:uid` uç noktaları geriye uyumluluk amacıyla korunmaktadır.

#### Yönetici Birleşik Şikayet Listesi: `GET /admin/user-reports`
- **Kimlik Doğrulama:** `Authorization: Bearer <ADMIN_TOKEN>` (`GET /admin/reports` ile aynı yönetici doğrulaması).
- **Sorgu Parametreleri (opsiyonel):**
  - `limit`: Maksimum kayıt sayısı (varsayılan `50`, en az `1`, en fazla `200`).
  - `reason`: `'all'` | `'inappropriate_nickname'` | `'cheating'` | `'profile_photo'` | `'other'` (varsayılan `'all'`). Geçersiz değerde `400 Bad Request`. Belirli bir sebep seçildiğinde yalnızca o sebepte şikayeti olan kullanıcılar listelenir, ancak `byReason`, `reporterCount` ve `totalReports` yine o kullanıcının tüm sebeplerini yansıtır.
  - `blocked`: `'all'` | `'true'` | `'false'` (varsayılan `'all'`, hedefin `photoBlocked` durumuna göre). Geçersiz değerde `400 Bad Request`.
- **Sayım ve Sıralama:**
  - `reporterCount`: Hedef kullanıcı için tüm sebepler genelinde `DISTINCT reporter_uid` sayısı.
  - `totalReports`: Hedef kullanıcı için `reports` tablosundaki toplam satır sayısı (hem profil hem maç şikayetleri dahil).
  - `byReason`: Her sebep için o sebep özelinde `DISTINCT reporter_uid` sayısı (kayıt yoksa `0`).
  - `otherDetails`: Hedef kullanıcı için `reason = 'other'` ve `details` alanı dolu olan en yeni en fazla **10** şikayet açıklaması (`createdAt` azalan sırada; kayıt yoksa `[]`). Her öğe yalnızca `{ "id", "details", "createdAt" }` içerir; şikayetçi (`reporterUid`) bilgisi **dönülmez**.
  - Sıralama: `reporterCount` azalan, ardından `lastReportedAtMs` azalan.
  - Silinmiş (`isDeleted`) veya profili bulunmayan kullanıcılar listeden çıkarılır.
  - `photoUrl` profildeki ham normalize `google_photo_url` değeridir (kullanıcı kapatmış veya gizlenmiş olsa bile yönetici incelemesi için döner; yoksa `null`). E-posta veya `uid` dışı kimlik bilgisi dönülmez.
- **Başarılı Yanıt (`200 OK`):**
  ```json
  {
    "reports": [
      {
        "uid": "user_abc123",
        "nickname": "KelimeUstasi",
        "photoUrl": "https://lh3.googleusercontent.com/a/example=s128-c",
        "useGooglePhoto": true,
        "photoBlocked": false,
        "reporterCount": 4,
        "totalReports": 6,
        "byReason": {
          "inappropriate_nickname": 1,
          "cheating": 2,
          "profile_photo": 3,
          "other": 0
        },
        "lastReportedAtMs": 1733800000000,
        "otherDetails": []
      }
    ],
    "total": 1
  }
  ```
- **Hata Durumları:**
  - `400 Bad Request`: `{ "error": "bad_request", "message": "..." }`
  - `401 Unauthorized`: `{ "error": "unauthorized" }`
  - `503 Service Unavailable`: `{ "error": "service_unavailable" }`

#### Yönetici Kullanıcı Şikayetlerini Kapatma: `DELETE /admin/user-reports/:uid`
- **Kimlik Doğrulama:** `Authorization: Bearer <ADMIN_TOKEN>`.
- **Sorgu Parametreleri (opsiyonel):**
  - `reason`: `'inappropriate_nickname'` | `'cheating'` | `'profile_photo'` | `'other'`. Verilmezse hedefin **tüm** şikayet satırları silinir; verilirse yalnızca o sebebe ait satırlar silinir. Geçersiz değerde `400 Bad Request`.
- **Davranış:** Hedef kullanıcının `photoBlocked` durumunu **değiştirmez**. Silinen şikayet satırları temizlendiği için aynı şikayetçinin ileride yeniden şikayet göndermesine izin verir.
- **Başarılı Yanıt (`200 OK`):**
  ```json
  {
    "ok": true,
    "deleted": 6
  }
  ```
  (Kayıt yoksa `404` yerine `200 OK` ve `{ "ok": true, "deleted": 0 }` döner.)
- **Hata Durumları:**
  - `400 Bad Request`: `{ "error": "invalid_uid" | "bad_request", "message": "..." }`
  - `401 Unauthorized`: `{ "error": "unauthorized" }`
  - `503 Service Unavailable`: `{ "error": "service_unavailable" }`

#### Yönetici Ham Şikayet Satırları Listesi: `GET /admin/reports`
- **Kimlik Doğrulama:** `Authorization: Bearer <ADMIN_TOKEN>`.
- **Sorgu Parametreleri (opsiyonel):**
  - `view`: `'summary'` verilirse kullanıcı bazlı özet (`{ "summary": [...] }`) döner.
  - `limit` (varsayılan `50`, en fazla `100`), `offset` (varsayılan `0`), `reportedUid` (belirli hedef kullanıcıya göre filtreler ve geçerli UID ise `photoBlocked` alanını da ekler).
- **Başarılı Yanıt (`200 OK`):**
  ```json
  {
    "reports": [
      {
        "id": "uuid",
        "reporterUid": "user_reporter",
        "reportedUid": "user_target",
        "matchId": "profile_user_target",
        "reason": "other",
        "reportedNickname": "KelimeUstasi",
        "answers": [],
        "createdAt": 1733800000000,
        "details": "Açıklama metni veya null"
      }
    ],
    "total": 1,
    "photoBlocked": false
  }
  ```
  - Eski kayıtlar, `reason !== "other"` satırları veya açıklaması olmayan / `DELETE /me` ile temizlenmiş satırlarda `details: null` döner.

### Yönetici Fotoğraf Şikayeti ve Moderasyon Uç Noktaları (Eski / Geriye Uyumlu)

#### Yönetici Fotoğraf Şikayetleri Listesi: `GET /admin/photo-reports`
- **Kimlik Doğrulama:** `Authorization: Bearer <ADMIN_TOKEN>` (`GET /admin/reports` ile aynı yönetici doğrulaması).
- **Sorgu Parametreleri (opsiyonel):**
  - `limit`: Maksimum kayıt sayısı (varsayılan `50`, en az `1`, en fazla `200`).
  - `blocked`: `'all'` | `'true'` | `'false'` (varsayılan `'all'`). Geçersiz değerde `400 Bad Request`.
- **Sıralama ve Filtreleme:**
  - `reportCount` (`profile_photo` sebebiyle `DISTINCT reporter_uid` sayısı) azalan, ardından `lastReportedAtMs` azalan sırada döner.
  - Silinmiş (`isDeleted`) veya profili bulunmayan kullanıcılar listeden çıkarılır.
  - `photoUrl` alanı profildeki ham normalize `google_photo_url` değeridir (kullanıcı fotoğrafını kapatmış veya yönetici tarafından gizlenmiş olsa bile yönetici incelemesi için döner; yoksa `null`). E-posta veya `uid` dışı kimlik bilgisi dönülmez.
- **Başarılı Yanıt (`200 OK`):**
  ```json
  {
    "reports": [
      {
        "uid": "user_abc123",
        "nickname": "KelimeUstasi",
        "photoUrl": "https://lh3.googleusercontent.com/a/example=s128-c",
        "useGooglePhoto": true,
        "photoBlocked": false,
        "reportCount": 3,
        "lastReportedAtMs": 1733800000000
      }
    ],
    "total": 1
  }
  ```
- **Hata Durumları:**
  - `400 Bad Request`: `{ "error": "bad_request", "message": "blocked parametresi all, true veya false olmalıdır" }`
  - `401 Unauthorized`: `{ "error": "unauthorized" }`
  - `503 Service Unavailable`: `{ "error": "service_unavailable" }`

#### Yönetici Fotoğraf Şikayetlerini Kapatma: `DELETE /admin/photo-reports/:uid`
- **Kimlik Doğrulama:** `Authorization: Bearer <ADMIN_TOKEN>`.
- **Davranış:** Hedef kullanıcının `reports` tablosundaki `reason = 'profile_photo'` satırlarını siler; kullanıcının `photoBlocked` durumunu **değiştirmez**.
- **Not:** Silinen şikayet satırları temizlendiği için aynı şikayetçinin ileride yeniden `profile_photo` şikayeti göndermesine izin verir.
- **Başarılı Yanıt (`200 OK`):**
  ```json
  {
    "ok": true,
    "deleted": 3
  }
  ```
  (Kayıt yoksa `404` yerine `200 OK` ve `{ "ok": true, "deleted": 0 }` döner.)
- **Hata Durumları:**
  - `400 Bad Request`: `{ "error": "invalid_uid", "message": "Geçersiz kullanıcı kimliği" }`
  - `401 Unauthorized`: `{ "error": "unauthorized" }`
  - `503 Service Unavailable`: `{ "error": "service_unavailable" }`

#### Yönetici Fotoğraf Gizleme / Açma: `POST /admin/users/:uid/photo-block`
- **Kimlik Doğrulama:** `Authorization: Bearer <ADMIN_TOKEN>`.
- **İstek Gövdesi (`application/json`):**
  ```json
  {
    "blocked": true
  }
  ```
- **Başarılı Yanıt (`200 OK`):**
  ```json
  {
    "ok": true,
    "photoBlocked": true
  }
  ```
  (`blocked: true` olduğunda `photo_blocked = 1` yapılır ve liderlik tablosundaki fotoğraf temizlenir; `blocked: false` olduğunda `photo_blocked = 0` yapılır ve etkin fotoğraf varsa liderlik tablosu güncellenir.)
- **Hata Durumları:**
  - `400 Bad Request`: `{ "error": "invalid_uid" | "bad_request", "message": "..." }`
  - `401 Unauthorized`: `{ "error": "unauthorized" }`
  - `404 Not Found`: `{ "error": "not_found", "message": "Kullanıcı bulunamadı" }`
  - `410 Gone`: `{ "error": "account_deleted", "message": "Hesap silinmiş" }`
  - `503 Service Unavailable`: `{ "error": "service_unavailable" }`

### Arkadaşlık Sistemi (Kalıcı Hesaplar)

Arkadaşlık uç noktaları yalnızca doğrulanmış ve kalıcı (misafir olmayan) hesaplar içindir. Misafir hesaplar tüm arkadaşlık uçlarında `403 Forbidden` (`{ "error": "guest_friends_unavailable" }`), silinmiş (tombstone) hesaplar `410 Gone` (`{ "error": "account_deleted" }`) alır.

Kalıcı arkadaş kodları global `FriendDirectory` Durable Object (`idFromName('global')`) içinde `KV-XXXXXX` biçiminde (6 karakter, `FRIEND_CODE_ALPHABET`) tutulur ve ilk `GET /friends` çağrısında tembel olarak üretilip `UserProfile.profiles.friend_code` alanına önbelleklenir.

#### Arkadaş Listesi ve İstekler: `GET /friends`
- **Başarılı Yanıt (`200 OK`):**
  ```json
  {
    "friendCode": "KV-K7M9P2",
    "friends": [
      { "uid": "u2", "nickname": "Zeynep", "avatarId": "f1", "photoUrl": null, "frame": "classic", "wins": 14 }
    ],
    "incomingRequests": [
      { "id": "req_1", "fromUid": "u3", "nickname": "Ali", "avatarId": "m1", "photoUrl": null, "frame": "mint", "createdAtMs": 1730000000000 }
    ],
    "outgoingRequests": [
      { "id": "req_2", "toUid": "u4", "nickname": "Ece", "createdAtMs": 1730000000000 }
    ]
  }
  ```
  - `updated_at` değeri 1 saatten eski en fazla 10 arkadaş için karşı DO'dan özet bilgisi paralel ve hata toleranslı olarak tazelenir; karşı taraf artık arkadaş değilse veya hesap silinmişse yerel kayıt otomatik temizlenir.
  - `created_at` değeri 1 saatten eski en fazla 10 bekleyen giden arkadaşlık isteği için karşı DO'ya salt okunur kontrol sorulur; alıcıda karşılığı kalmamış (reddedilmiş/silinmiş) kayıtlar gönderene reddetme bilgisi vermeden sessizce temizlenir (RPC hatasında korunur; alıcının 24 saatlik cooldown'ı geçerli kalır).
  - Bekleyen istekler 30 gün sonunda TTL ile temizlenir.

#### Arkadaşlık İsteği Gönderme: `POST /friends/requests`
- **İstek Gövdesi:** `{ "toUid": "..." }` veya `{ "friendCode": "KV-K7M9P2" }` (tam olarak biri). `friendCode` girdisinde boşluk/tire atılır, büyük harfe çevrilir, `KV` öneki isteğe bağlıdır.
- **Başarılı Yanıtlar:**
  - `201 Created`: `{ "id": "req_1", "status": "pending" }`
  - `200 OK` (karşılıklı bekleyen istek varsa otomatik kabul): `{ "status": "accepted", "friend": { "uid", "nickname", "avatarId", "photoUrl", "frame", "wins" } }`
- **Hata Kodları:**
  - `400`: `bad_request`, `invalid_request`, `invalid_uid`, `invalid_friend_code`, `cannot_add_self`, `friend_request_unavailable` (iki yönlü engel veya silinmiş/bulunamayan hedef için bilgi sızdırmayan nötr hata)
  - `403`: `guest_friends_unavailable`
  - `404`: `friend_code_not_found`
  - `409`: `already_friends`, `request_pending`, `friend_limit_reached` (üst sınır 100), `incoming_request_limit_reached` (hedefte bekleyen gelen 50)
  - `429`: `request_cooldown` (red sonrası 24 saat, `retryAfterSeconds`), `friend_request_rate_limited` (günlük 20 istek, `retryAfterSeconds`), `outgoing_request_limit_reached` (bekleyen giden 50), `friend_code_rate_limited` (kod denemesi 10/saat, `retryAfterSeconds`)

#### Arkadaşlık İsteğini Kabul Etme: `POST /friends/requests/:id/accept`
- **Başarılı Yanıt (`200 OK`):** `{ "ok": true, "friend": { "uid", "nickname", "avatarId", "photoUrl", "frame", "wins" } }`
- **Hata Kodları:** `400 friend_request_unavailable`, `403 guest_friends_unavailable`, `404 request_not_found`, `409 friend_limit_reached`, `503 service_unavailable` (karşı DO hatasında yerel durum değişmez, yeniden denenebilir).

#### Arkadaşlık İsteğini Reddetme: `POST /friends/requests/:id/decline`
- **Başarılı Yanıt (`200 OK`):** `{ "ok": true }`
- Reddeden DO'da gönderen için 24 saatlik `cooldown` kaydedilir; gönderen tarafa `'declined'` durumu bildirilmez.

#### Giden İsteği İptal Etme: `DELETE /friends/requests/:id`
- **Başarılı Yanıt (`200 OK`):** `{ "ok": true }` (cooldown başlamaz).

#### Arkadaşlıktan Çıkarma: `DELETE /friends/:uid`
- **Başarılı Yanıt (`200 OK`):** `{ "ok": true }` (yerelde silinir, karşı tarafa best-effort RPC atılır).







