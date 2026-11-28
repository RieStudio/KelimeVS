# Kelimeta – Tasarım Rehberi (DESIGN.md)

> Taslak 0.1 · Tarih: 6 Ekim 2026
> Bu dosya `GDD.md` ile birlikte kodlamadan önce okunur. Arayüz kodu bu dosyayla çelişmemelidir.
> Görsel referans: `docs/design/` klasöründeki ekran görüntüleri (6 ekran). Rehber ile görüntü çelişirse görüntü kazanır.
> İşaretler: **[KARAR]** onaylı · **[VARSAYIM]** onay bekliyor

---

## 1. Tasarım dili

- **Hava:** Eğlenceli, renkli, çizgi film hissi. Kalın koyu kenarlıklar, yuvarlak köşeler, altta sert gölge ("basılabilir" butonlar).
- **Renk yönü:** Beyaz ve yeşil. Sıcak vurgu olarak tek bir sarı (jeton). Kırmızı sadece olumsuz durumlar için.
- **Maskot yok.** Kimlik tamamen tipografi ve ikonlarla kurulur.
- **Logo:** `KelimeVS`. "Kelime" `ink` renginde (#14532D, Fredoka 700); "VS" ise canlı yeşil (`primary`, #15803D) dolgulu, beyaz (`card`) metinli ve sol alt köşesinde "Kelime"ye doğru bakan konuşma çentiğine (WhatsApp tarzı kuyruk) sahip bir konuşma balonu içindedir (Fredoka 700). Balonun alt kenarı "Kelime" taban çizgisiyle (baseline) hizalanır. Kenarlık ve gölgesi yoktur. Logo eğik ya da döndürülmüş olmaz.
- **Ekran Yönelimi:** [KARAR] Oyun yalnızca dikey (portrait) modda çalışır; yatay (landscape) yönelim desteklenmez.

## 2. Renk jetonları

Kodda renkler **tek bir tema dosyasında** tanımlanır. Widget'larda sabit renk kodu yazılmaz.

| Jeton | Değer | Kullanım |
|---|---|---|
| `ink` | `#14532D` | Ana yazı, kenarlık, gölge, ikon |
| `primary` | `#15803D` | Ana buton, vurgulu metin, "Kazandın" etiketi |
| `bright` | `#4ADE80` | Avatar zemini, kendi cevap balonu, süre dolgusu |
| `mint` | `#BBF7D0` | Açık kenarlık, süre çubuğu zemini, soru kartı rozeti |
| `surface` | `#F0FDF4` | Ekran arka planı |
| `card` | `#FFFFFF` | Kart, buton, giriş alanı zemini |
| `muted` | `#166534` | İkincil yazı (tarih, etiket başlığı) |
| `coin` | `#FACC15` | Jeton simgesi, rakip avatar zemini |
| `danger` | `#DC2626` | "Kaybettin" etiketi, olumsuz durum |
| `dangerDark` | `#7F1D1D` | Kırmızı etiketin kenarlığı, hata metni |
| `dangerText` | `#B91C1C` | Kırmızı metin / bağlantı |
| `dangerSoft` | `#FECACA` | Kaybedilen maç kartı kenarlığı, uyarı kutusu kenarlığı |
| `dangerSurface` | `#FEF2F2` | Uyarı kutusu zemini |

**Kurallar**
- **Kırmızı yalnızca kayıp ve olumsuz durumlar için kullanılır** (kaybedilen tur/maç, kabul edilmeyen cevap, hata uyarısı). Başka hiçbir yerde dekoratif kırmızı yok.
- Sonuç, hiçbir zaman sadece renkle anlatılmaz. Her zaman metin de vardır ("Kazandın", "Kaybettin").
- Beyaz zemin üzerinde `bright` ile yazı yazılmaz. `bright` zemin üzerinde yazı rengi `ink` olur. `primary` ve `danger` zeminlerde yazı beyazdır.
- Yeni renk eklemeden önce bu tabloya eklenir.

## 3. Tipografi

| Rol | Font | Ağırlık |
|---|---|---|
| Başlık, rakam, buton, logo | **Fredoka** | 600–700 |
| Gövde, etiket, cevap balonu, giriş | **Nunito** | 700–800 |

**[KARAR]** Türkçe karakterleri (ç ğ ı İ ö ş ü) destekleyen Latin-ext alt kümeli sürümler kullanılır. Fontlar uygulamayla birlikte `assets/fonts/` içinde paketlenir (çevrimdışı ve ilk açılışta gecikmesiz). Paketleme yerine `google_fonts` kullanılacaksa çalışma zamanı indirmesi test edilir.
- **Fredoka Türkçe Glif Genişletmesi (SIL OFL 1.1):** Orijinal Fredoka fontunda (v2.001) bulunmayan Türkçe Latin Extended-A glifleri (`Ş`, `ş`, `Ğ`, `ğ`, `İ`), Android HarfBuzz/Impeller üzerinde çengel ayrışma ve kayma sorununu önlemek için fontun mevcut bileşenleriyle (`s` + `uni0327`, `g` + `uni0306`, `I` + `uni0307`) `app/tool/patch_fredoka_turkish.py` ile precomposed composite glif olarak font dosyalarına işlenmiştir. Orijinal dosyalar `app/assets/fonts/original/` altında saklanmaktadır. Lisans metni `app/assets/fonts/OFL.txt` içinde belgelenmiştir.

| Stil | Font | Boyut | Ağırlık |
|---|---|---|---|
| Logo | Fredoka | 64 | 700 |
| Büyük sonuç ("Kazandın!") | Fredoka | 46 | 700 |
| Tur sonucu başlığı | Fredoka | 34 | 700 |
| Skor (büyük) | Fredoka | 52 / 42 / 34 | 700 |
| Ekran başlığı | Fredoka | 22 | 600 |
| Ana buton | Fredoka | 22–28 | 600 |
| İkincil buton | Fredoka | 18–20 | 600 |
| Soru metni | Fredoka | 18 | 600 |
| Kart başlığı | Fredoka | 17 | 600 |
| Cevap balonu | Nunito | 15 | 800 |
| Giriş alanı | Nunito | 16 | 700 |
| Oyuncu adı | Nunito | 15–16 | 800 |
| İkincil metin / tarih | Nunito | 12 | 700 |
| Bölüm etiketi (BÜYÜK HARF) | Nunito | 12 | 800, harf aralığı 0.08em |

- Uzun soru ve cevap metni **alt satıra sarar**; kesilmez, küçülmez. Soru kartı ve balonlar içeriğe göre uzar.
- Büyük harfe çevirme (örn. bölüm etiketi) Türkçe kurallarına uyar (`i` → `İ`).

### Metin Maskeleme ve Gösterim Güvenliği (TextFilter)

- **Görsel Katman Maskelemesi:** Maç ekranında (`MatchScreen`), maç detayında (`MatchDetailScreen`) ve itiraz kutusunda (`_buildObjectionBox`) serbest metin cevapları (yanlış denemeler dahil) gösterilmeden önce `textFilterProvider` üzerinden geçirilir.
- **Biçim:** Kelimenin ilk Unicode karakteri (Türkçe ve büyük/küçük harf özellikleri korunarak) + kelimenin geri kalan uzunluğu kadar yıldız (`k****`). Tek karakterli ise `*`.
- **Sayısal Girdiler:** İçinde harf bulunmayan sayısal değerler (`31`, `13`, `1993`, `3.1`) ve trivia cevapları asla maskelenmez.
- **İtiraz İletişimi:** İtiraz kutusu metninde soru maskeli kelimeyle gösterilir ("o***** doğru kabul edilmeli mi?"), ancak kullanıcı "İtiraz Et" butonuna bastığında sunucuya ve itiraz deposuna ham metin iletilir; böylece inceleme yapan editör/sunucu hangi cevaba itiraz edildiğini eksiksiz görür.

## 4. Ölçüler

**Boşluk:** 4 / 6 / 8 / 10 / 12 / 14 / 16 / 20 / 24. Ekran yan boşluğu **20**, üst boşluk **24** (güvenli alan eklenir). Bloklar arası boşluk 16, liste kartları arası 10, cevap balonları arası 8.

**Köşe yuvarlaklığı:** ikon buton 14 · küçük etiket 12 · cevap balonu 14 · soru kartı 18 · giriş alanı 18 · ana/ikincil buton 20–22 · liste kartı 20 · büyük kart 22–24 · avatar tam yuvarlak.

**Kenarlık:** Önemli etkileşimli öğeler (ana buton hariç) ve avatarlar `ink` renkli **2–3 px**. Dinlenme hâlindeki liste kartları `mint` renkli **2 px**.

**Gölge:** Sadece "sert, bulanıklıksız" gölge. Ana buton `0 5px 0 ink`, ikincil buton / giriş gönder butonu `0 4px 0 ink`, soru kartı `0 3px 0 ink`. Yumuşak (blur'lu) gölge **kullanılmaz**.

**Dokunma alanı:** En az **48×48 dp** (mockup'ta bazı öğeler 44 görünür, Flutter'da dokunma alanı 48'e tamamlanır).

**Referans genişlik:** 390 dp. Düzen esnek yazılır; sabit genişlik yalnızca aşağıda belirtilen yerlerde (sonuç etiketi 88, skor 56, avatar boyutları).

## 5. İkonlar

Çizgi (outline) ikonlar. Çizgi kalınlığı **2.2–2.4**, uçlar yuvarlak, rengi `ink` (koyu zemin üstünde beyaz). Mockup'taki özel çizimler `flutter_svg` ile kullanılır (24×24 görünüm kutusu):

| İkon | Yol (path) |
|---|---|
| Ana sayfa | `M3 11l9-8 9 8M5 10v10h14V10` |
| Sıralama | `M5 20V12M12 20V4M19 20V9` |
| Mağaza | `M5 8h14l-1 12H6zM9 8a3 3 0 016 0` |
| Profil | `M12 12a4 4 0 100-8 4 4 0 000 8M4 21a8 8 0 0116 0` |
| Ayarlar | `M4 7h16M4 17h16M9 4v6M15 14v6` |
| Kapat | `M6 6l12 12M18 6L6 18` |
| Geri | `M15 6l-6 6 6 6` |
| Sağ ok (gönder) | `M5 12h14M13 6l6 6-6 6` |
| Sağ ok (liste) | `M9 6l6 6-6 6` |
| Onay | `M5 12l5 5 9-10` |
| Tekrar (yenile) | `M20 12a8 8 0 11-2.3-5.7M20 4v5h-5` |
| Eşit (beraberlik) | `M5 9h14M5 15h14` |
| Kupa | gövde `M8 4h8v5a4 4 0 01-8 0z` (dolgu `coin`) + `M8 6H5v2a3 3 0 003 3M16 6h3v2a3 3 0 01-3 3M12 13v4M9 20h6M10 17h4` |
| Daha fazla (üç nokta) | dikey 3 daire: `cy=5, 12, 19`, `r=1.8`, dolgu `$strokeHex` |

## 6. Bileşenler

**Ana buton (`PrimaryButton`)** – Zemin `primary`, yazı beyaz, Fredoka 22 (ana ekranda "Hızlı Maç" 28 ve altında 13 px alt yazı), yükseklik 60 (ana ekran 76), köşe 20–22, gölge `0 5px 0 ink`. Basılınca gölge kaybolup buton 4–5 px aşağı iner (basılma hissi, 80–100 ms). Basma efektinde `AppPressable` çekirdeği (işaretçi olayları `Listener`, en az 110 ms `minPressedDuration`, gecikmesiz `actionDelay = Duration.zero`) kullanılır; böylece kaydırılabilir bir ata içinde dahi hızlı dokunuşta efekt tam görünür, eylem anında çalışır.

**İkincil buton (`SecondaryButton`)** – Zemin `card`, yazı `ink`, kenarlık 3 `ink`, yükseklik 54–60, gölge `0 4px 0 ink`. Kompakt aksiyon butonlarında (örn. profil ekranındaki "Engelle" düğmesi) dar ekranlarda (320 dp) ve büyük metin ölçeklerinde (`textScaler: 1.5`) yazıların taşmasını ve satır atlamasını önlemek için `FittedBox(fit: BoxFit.scaleDown)` ve `maxLines: 1` kullanılır. Buton genişliği 100 dp altındaysa iç yatay boşluk 6 dp (`space6`), aksi halde 16 dp (`space16`) uygulanır; buton yüksekliği (38 dp) ve hizalanma her koşulda korunur. Basma efektinde `AppPressable` çekirdeği kullanılır (`actionDelay = Duration.zero`, `minPressedDuration = 110 ms`).
- **Tehlike Çerçeveli Varyant (`SecondaryButton.danger`):** Zemin `card` (beyaz, kırmızı dolgu yok), yazı `dangerText`, kenarlık 3 `danger`, sert gölge `0 4px 0 dangerDark`. Aynı buton ölçüleri (54–60 dp yükseklik, min 48×48 dokunma alanı, 18 dp köşe yuvarlaklığı) ve basılma animasyonunu korur. MatchEndView ("Rövanş bekleniyor" altındaki İptal) ve PublicProfileScreen ("İstek Bekleniyor" altındaki İptal) için ortak tehlike stili olarak kullanılır.

**Ortak Basma Efekti Sarmalayıcısı (`AppPressable`)** – Standart olmayan özel buton ve tıklanabilir kartlar için `PrimaryButton` ve `SecondaryButton` ile aynı neo-brutalist basma hissini (90 ms, `Curves.easeOut`, dikey aşağı kayma ve sert gölgenin kalkması) sağlayan ortak sarmalayıcı. Hem özel bileşenler hem de `PrimaryButton` ve `SecondaryButton` bu çekirdeği paylaşır. Minimum 48×48 dokunma alanını garanti eder. Hızlı dokunuşlarda (bas-çek) basma animasyonunun kaybolmasını önlemek için işaretçi olayları (`Listener`) kullanılır, basılı görünüm en az 110 ms (`minPressedDuration`) ekranda tutulur. `PrimaryButton` ve `SecondaryButton`'da eylem gecikmesiz (`actionDelay: Duration.zero`) tetiklenirken, sayfa geçişli özel kartlarda rota değişiminin efekti kesmemesi için 70 ms (`defaultActionDelay`) sonrasında çalıştırılabilir. Kaydırma/sürükleme sırasında parmak çıktığında (`onTapCancel`) buton derhal eski haline döner. Devre dışı veya yetersiz kaynak durumlarında (`enablePressAnimation: false`) görsel basma efekti kilitlenirken tıklama eylemi korunabilir (uyarı SnackBar'ı verilmesi için).
- **Arkadaşla Düello Kartları (`FriendDuelBottomSheet`):** "Oda Kur" ve "Koda Katıl" seçenek kartları `AppPressable` ile 3 px dikey kayma ve `0 3px 0 ink` sert gölgenin kalkması efektine sahiptir; alt sayfanın sürüklenerek kapatılmasıyla çakışmaz.
- **Mağaza Enerji Satın Alma Butonları (`EnergyTabView`):** "+1 Enerji" ve "Tam Doldur" jeton butonları `AppPressable` ile 2 px dikey kayma ve `0 2px 0 ink` sert gölgenin kalkması efektine sahiptir. Enerji dolu veya jeton yetersizken basma efekti kilitlenir ancak tıklanınca bilgilendirme SnackBar'ı gösterilir.

**İkon buton** – 44×44 (dokunma 48), `card` zemin, 2 px `ink` kenarlık, köşe 14.

**Avatar** – Tam yuvarlak, 3 px (liste için 2 px) `ink` kenarlık, ortada oyuncu adının baş harfi (Fredoka 700). Kendi avatarı: `primary` zemin + beyaz harf (maç içi) ya da `bright` (ana ekran); rakip: `coin` zemin; bilinmeyen rakip: beyaz zemin + kesik çizgili kenarlık + "?".

**Oyuncu kartı (maç ekranı)** – Zemin `card`, 3 px `ink` kenarlık, köşe 20. Avatar 36, ad, skor (Fredoka 34). **Sırası olan oyuncunun kartı süre göstergesidir:** kartın içinde `bright` bir dolgu soldan sağa kalan süre oranında uzanır (20 sn → %100, 0 sn → %0) ve sağdan sola azalır; ad altında "11 sn" yazar. Sırası olmayan oyuncu kartında dolgu ve süre yazısı yoktur. Kart yalnızca bir `LinearProgress` benzeri katmandır, ayrı bir sayaç öğesi yoktur.
- **[VARSAYIM]** Kalan süre 5 saniyeye indiğinde dolgu `danger` tonuna (açık kırmızı) geçer. Renk geçişi 200 ms.
- Erişilebilirlik: dolgu bir `progressbar` olarak etiketlenir ("Kalan süre").

**Soru kartı** – `card` zemin, 3 px `ink` kenarlık, köşe 18, gölge `0 3px 0 ink`, ortalı Fredoka 18/600. İçerik tek satır olmak zorunda değildir; çok satıra uzar.

**Cevap balonu** – Nunito 15/800, dolgu: kendi cevabın `bright`, rakip cevabı `card`; 2 px `ink` kenarlık, köşe 14, iç boşluk 7×14, en geniş %78. Kendi cevabın sağa, rakibinki sola hizalanır. Balonlar WhatsApp tarzı konuşma çentiğine (kuyruk: 6 px genişlik, 11 px yükseklik) sahiptir: kendi cevabında sağ üst köşede dışa doğru, rakip cevabında sol üst köşede dışa doğru uzanır. Dolgu, kenarlık ve varsa seçim gölgesi (`BubblePainter`) ile tek bir kesintisiz yol (`Path`) olarak çizilir (kenarlık kopukluğu veya çift çizgi olmaz). Gruplama kuralı: çentik, art arda gelen aynı göndericinin yalnızca **ilk** balonunda gösterilir; aynı kişinin devam eden balonları çentiksiz normal yuvarlak köşeli (R=14) kalır. Çentiksiz balonlar dış boşluk (margin) payı sayesinde ilk balonun gövdesi ve metniyle dikeyde piksel piksel aynı hizada durur (zikzak/kayma olmaz). Liste kaydırmasında gereksiz yeniden çizimleri önlemek için `RepaintBoundary` ile sarılıdır. Kabul edilen doğru cevaplar hangi alias / alternatif yazımla girilmiş olursa olsun balonda soru içeriğindeki ana cevap (CMS/JSON `answer.display` yazımı) olarak gösterilir. Güçlendirici ile otomatik gönderilen doğru cevaplarda (`viaPowerup == true`) her iki oyuncunun ekranında da metnin hemen yanında 12×12 boyutunda `powerup_auto_answer.svg` rozeti satır içi (`WidgetSpan`) olarak gösterilir; balon genişliğini veya hizasını bozmaz. Kabul edilmeyen yanlış cevaplar kullanıcının yazdığı metinle her iki oyuncuya da gösterilir; balonun kenarlığı `danger`, yazısı `dangerText`, zemini `card` olur. Tekrarlanan cevaplar (kendisinin veya rakibin daha önce verdiği) aktif turda chat akışına balon olarak girmez; yalnızca yazan oyuncuya giriş alanı üzerinde kısa uyarı ("Bu cevap söylendi") ve sallantı gösterilir. Kendi reddedilen cevabın sağda, rakibinki solda durur. Metin en fazla 40 karakter; çok uzun kelimelerde (10+ harf) dar ekranlarda taşmayı önlemek için görünmez kesme noktası (`\u200B`) ile güvenli alt satıra sarma sağlanır. Yok sayılan (hız/sayı sınırına takılan) denemeler listede görünmez. Henüz söylenmemiş bir cevaba "çok yakın" olan denemeler tur bitene kadar rakibe gösterilmez (kopya önleme). İpucu verilen yakın deneme sahibine de balon olarak gösterilmez, yalnızca "Çok yakın!" ipucu çıkar. İpucu hakkı bitmişse sahibi onu normal yanlış deneme gibi (kırmızı balon) görür. Tur bittikten sonra ve maç detayında bütün denemeler herkese görünür.

**Jokerler Butonu ve Çeyrek Radial Menüsü (Ek Süre & Cevap Ver)** – Sıralamalı çevrimiçi maçlarda ve bot maçlarında (`(isOnlineRanked || isBotMatch)`), üst çubuğun sağ üst köşesinde 40×40 dp boyutunda yuvarlatılmış kare bir "Jokerler" butonu yer alır (`AppDimens.iconButtonSize`, köşe 14 `borderRadiusIconBtn`, 2 px `ink` kenarlık, `card` zemin, `0 2px 0 ink` sert gölge). İkon 26 dp `assets/icons/powerup_menu.svg` (renkli soru işareti, ekstra boyama yok) olarak ayarlanmıştır. Semantics etiketi "Jokerler"dir. Her iki joker kullanıldığında buton %50 opaklıkla soluk görünür ama menü yine açılabilir; joker kullanılırken (`isUsingPowerup`) buton içinde küçük spinner döner. Dostluk maçlarında buton tamamen gizlenir.
- **Sağ Üst Köşeyle Sınırlı Kademeli Arka Plan Bulanıklığı ve Karartma:** Menü açıldığında bulanıklık ve karartma **tüm ekrana DEĞİL**, yalnızca ana joker butonunun merkezini ($(C_x, C_y) \approx (318, \text{topPadding} + 30)$ dp) merkez alan 4 eşmerkezli dairesel halka (`kPowerupBlurRadii` = [136, 128, 120, 112] dp, her halka `ClipOval` + `BackdropFilter(sigma: 2.0)`) ile kademeli olarak uygulanır. Halka sigma'ları sabit kalır ve üst üste binerek merkezde $\sqrt{4 \times 2.0^2} = 4.0$ sigma toplam bulanıklık oluştururken, dış kenara doğru (112 $\to$ 120 $\to$ 128 $\to$ 136 dp) kademeli ve yumuşak bir geçiş bandı sağlar; sert bir sınır çizgisi oluşmaz. Durum çubuğunun altındaki yatay kesik çizgiyi önlemek için ana `Stack` doğrudan `Scaffold.body` içine alınmış ve oyun içeriği `SafeArea` içine sarılmıştır; böylece en dış halka durum çubuğu alanına ($Y \le 0$) kesintisiz taşabilir. İki radial buton (merkeze en uzak köşe mesafesi ~110.6 dp) en iç halkanın ($R = 112$ dp) dahi tamamen içinde kalır; en dış halka ($R = 136$ dp) butonlardan en az 25 dp daha geniştir ($R \ge \text{köşe} + 20$ dp kuralı). Bölge dışındaki sol oyuncu kartı, soru kartı, cevap listesi ve cevap giriş kutusu tamamen net ve karartmasız kalır. Karartma katmanı ise `RadialGradient` ($R = 136$ dp, duraklar: 0.0, 0.55, 0.85, 1.0; alfalar: 0.24, 0.16, 0.05, 0.0) ile dış kenarda tam şeffaflığa yumuşakça sönümlenir. Menü kapalıyken widget ağacında **sıfır** `BackdropFilter` bulunur (performans koruması). Açılış/kapanış 160 ms `Curves.easeOutCubic` animasyon ile `Opacity` üzerinden işletilir.
- **Dışarı Dokunma Bariyeri:** Bulanıklık sağ üst köşeyle sınırlı olmasına rağmen, dışarı dokunma bariyeri **tüm ekranda** şeffaf bir `Positioned.fill` olarak kalır (`IgnorePointer` ile korunan dairesel bölgenin boşluklarına veya ekranın herhangi bir yerine dokunulduğunda menü kapanır). Ana joker butonu ve radial menü butonları bulanıklığın ÜSTÜNDE net ve canlı kalır.
- **Çeyrek Radial Menü:** Butona dokunulduğunda ana butonun merkezinden ($C_x = \text{width} - 36$, $C_y = 28$) başlayan sol-aşağı çeyrek yay üzerinde (yarıçap $R = 74$ dp, 160 ms `Curves.easeOutCubic` ölçek ve opaklık animasyonu ile) iki yuvarlak 52×52 dp buton açılır. Ana buton menü açılırken ~14° sağa hafif yana yatar (Curves.easeOutCubic ile), zemin `coin` sarısına dönüşür ve buton sert gölgesi kalkarak ~2 dp aşağı kayar ("basılmış" hissi verir; menü kapanınca eski haline döner). Butonlar üzerinde ad/fiyat metin etiketleri bulunmaz; yalnızca simgeler yer alır:
  - **Süre Butonu:** Doğrudan aşağı ($90^\circ$, $dx = 0$, $dy = +74$), 52×52 dp yuvarlak buton, içinde 28×28 dp `powerup_time.svg` (renkli SVG, renk filtresi yok).
  - **Cevap Ver Butonu:** Sol-aşağı ($142^\circ$, $dx = -58.3$, $dy = +45.6$), 52×52 dp yuvarlak buton, içinde 28×28 dp `powerup_auto_answer.svg` (renkli SVG, renk filtresi yok).
  - **Geometri ve Boşluk Güvencesi:** İki buton merkezi arası mesafe $\approx 64.9$ dp olup kaza dokunuşunu önler ($\ge 64$ dp kuralı). 360×640 dp en dar ekranda bile "Tur N" kapsülüyle çakışmaz (yatayda 12.1 dp, dikeyde 4.1 dp net dikey/yatay güvenlik boşluğu kalır) ve ekran sınırları içinde kalır. Oyuncu kartlarının üzerini minimum düzeyde örter (dikey uzanım maksimum $Y = 128$ dp'de biter).
- **Buton Durumları:**
  1. *Kullanılabilir:* Beyaz/krem `card` zemin (renkli ikonların net ayırt edilmesi için), 2 px `ink` kenarlık, `0 2px 0 ink` sert gölge. Dokunulunca işlem başlar ve menü hemen kapanır.
  2. *Kullanıldı:* `remainingUses <= 0` iken soluk gri `surface` zemin, %30 opak `ink` kenarlık, sert gölge kalkar ve buton 2 dp aşağı kayarak "basılmış" görünür; butonun kendi SVG ikonu (Süre: `powerup_time.svg`, Cevap Ver: `powerup_auto_answer.svg`) siyah-beyaz (gri tonlamalı, `ColorFilter.matrix`) olarak çizilir (check ikonu gösterilmez); dokunulamaz, menü açık kalır.
  3. *Yetersiz Jeton:* `card` zemin, aynı renkli ikon ama %50 opaklık; dokunulunca "Yetersiz jeton (N gerekli)" SnackBar bildirimi açılır ve menü açık kalır.
  4. *Sıra Bende Değil:* `card` zemin, aynı renkli ikon ama %50 opaklık; dokunulunca sıra uyarısı SnackBar bildirimi açılır ve menü açık kalır.
  5. *Yükleniyor:* 18×18 küçük `CircularProgressIndicator` döner, %70 opaklık; kilitlidir.
- **Uzun Basış İpucu (Tooltip):** Butonlarda metin etiketi yer almadığından, fiyat ve isim bilgisi için butonlara uzun basıldığında (`TooltipTriggerMode.longPress`, `ExcludeFocus` korumalı) "Süre · 30 jeton" ve "Cevap Ver · 50 jeton" ipucu belirir. Cevap giriş kutusunun odağını ve klavyeyi asla etkilemez.
- **Menü Kapanma Kuralları:**
  - Butona tekrar dokunulduğunda kapanır.
  - Menü dışına (bulanıklık katmanına) dokunulduğunda kapanır.
  - Kullanılabilir jokere dokunulduğunda işlem başlar başlamaz menü kapanır (sayaç ve cevap balonu hemen görülür).
  - Pasif jokere dokunulduğunda uyarı SnackBar'ı gösterilir ve menü AÇIK kalır.
  - Tur değiştiğinde (`turnPlayerId`, `totalRoundsPlayed`, `phase`) veya maç bittiğinde menü otomatik kapanır.
- **Odak ve Klavye Yalıtımı:** Buton, bulanıklık bariyeri ve radial menü `ExcludeFocus` ile sarılıdır; popup route, dialog veya PopupMenuButton kesinlikle kullanılmaz. Menünün açılıp kapanması giriş alanının (`AnswerInputBar`) odağını ve açık durumdaki klavyeyi asla kapatmaz veya bozmaz. Klavye açıkken (viewInsets) 360×640 dp ekranda dahi menü ekrandan taşmaz.
- **Erişilebilirlik (Semantics):** Her buton en az 48×48 dp dokunma hedefine sahiptir ve `Semantics(button: true, label: "...", excludeSemantics: true)` ile sarılıdır (örn. "Süre jokeri, 30 jeton", "Cevap Ver jokeri, 50 jeton", "Cevap Ver jokeri, Kullanıldı").

**Giriş alanı** – Yükseklik 54, 3 px `ink` kenarlık, köşe 18, Nunito 16/700, ipucu: "Cevabını yaz…". Yanında 54×54 gönder butonu (`primary`, beyaz ok, gölge `0 4px 0 ink`). Otomatik düzeltme ve klavye önerileri açık (kullanıcı kararı, 2026-11); klavye "gönder" eylemiyle de gönderilir.

**Sonuç etiketi (`ResultBadge`)** – Genişlik **88 (sabit)**, yazı ortalı, Nunito 12/800, köşe 12, 2 px kenarlık. "Kazandın": `primary` zemin + beyaz yazı + `ink` kenarlık. "Kaybettin": `danger` zemin + beyaz yazı + `dangerDark` kenarlık. Sabit genişlik, listedeki skor sütununun hizalı kalması içindir; etiket metni uzarsa (başka dil) genişlik gözden geçirilir.

**Maç kartı (ana ekran listesi)** – Tüm kart tek dokunma alanı (maç detayını açar). Soldan sağa: avatar 40 · ad (Nunito 16/800, tek satır, dikey ortalı; tarih yazılmaz) · skor (Fredoka 22, sabit 56 genişlik, ortalı) · sonuç etiketi · sağ ok 16. Kenarlık: kazanılan maç `mint`, kaybedilen maç `dangerSoft`. Kartlar arası 10. Arkadaş maçlarında listede ayrı bir rozet/etiket ("Dostluk") gösterilmez; satır normal maç satırı ile aynı yerleşimi korur.

**Alt gezinme** – Beyaz, üstte 2 px `mint` çizgi, yükseklik 76 (+ güvenli alan). 4 öğe: Ana Sayfa, Sıralama, Mağaza, Profil. Etkin öğe `mint` zeminli yuvarlak dikdörtgen (köşe 16), ikon + Nunito 12/800 etiket.

**Uyarı kutusu (itiraz)** – `dangerSurface` zemin, 2 px `dangerSoft` kenarlık, köşe 16. Solda `dangerDark` metin, sağda kenarlıksız, altı çizili `dangerText` eylem bağlantısı (dokunma yüksekliği 48). Cevap balonuna benzememesi için eylem **asla** kenarlıklı/dolgulu buton olmaz.

**Bağlantı uyarısı (`ConnectionBanner`)** – Maç ekranında, kendi bağlantın koptuğunda üst çubuğun hemen altında tam genişlikte ince şerit: `dangerSurface` zemin, altında 2 px `dangerSoft` çizgi, ortalı `dangerText` yazı (Nunito 13/800): "Bağlantı koptu, yeniden bağlanılıyor…", yükseklik 32. İçeriği aşağı itmez, üstüne biner. Yeniden bağlanınca şerit 200 ms'de kaybolur ve `bright` zeminli, `ink` yazılı kısa bir "Bağlandı" hapı 1.5 sn gösterilir. **[VARSAYIM]**

**Rakip bağlantı notu** – Rakibin bağlantısı koptuğunda, kendi bağlantı uyarısıyla (`ConnectionBanner`) **aynı yerde ve aynı biçimde** şerit çıkar: üst çubuğun hemen altında tam genişlikte, `dangerSurface` zemin, 2 px `dangerSoft` alt çizgi, ortalı `dangerText` Nunito 13/800 yazı: "Rakibin bağlantısı koptu", yükseklik 32, içeriği itmez. Oyuncu kartının içine not yazılmaz. Rakip dönünce şerit 200 ms'de kaybolur ("Bağlandı" hapı gösterilmez). Kendi bağlantın da kopuksa yalnızca kendi şeridin görünür, ikisi üst üste binmez. **[VARSAYIM]**

**Bölüm etiketi** – BÜYÜK HARF, Nunito 12/800, `muted`, harf aralığı 0.08em.

**Kaydırılan liste** – Kaydırma çubuğu **gösterilmez** (mobil varsayılanı; masaüstü/web derlemesinde gizlenir). Kaydırılabilir olduğunu belli etmek için listenin son görünen kartı **yarım** görünecek biçimde ekran düzenlenir.

### 6b) Global Ağ ve Çevrimdışı (Offline) Durum Yönetimi
1. **Açılışta İnternet Yoksa:** Uygulama normal menüleriyle açılmaz; tam ekran `OfflineSplashScreen` gösterilir. Wi-Fi kapalı ikonu, `noInternetTitle` ("İnternet Bağlantısı Yok"), `noInternetMessage` ve `PrimaryButton` ile `retryConnection` ("Tekrar Dene"). Bağlantı geldiğinde ekran kendiliğinden kapanır; Firebase anonim giriş ve profil senkron adımları otomatik olarak baştan çalıştırılır. "Çevrimdışı Alıştırma Yap" seçeneği bulunmaz (KelimeVS online odaklı bir oyundur).
2. **Menülerde Bağlantı Koparsa:** `MaterialApp.builder` katmanında `GlobalOfflineBanner` şeridi (`dangerSurface` zemin, `dangerSoft` 2 px alt kenarlık, `dangerText` yazı ve mini "Tekrar Dene" butonu) içeriğin üstüne binmez; `Column` içinde içeriği aşağı iter ve üst çubuktaki buton dokunuşlarını kapatmaz (`SafeArea(bottom: false)`). Sinyal dalgalanmalarını (flapping) önlemek için kopma anında 2 sn debounce uygulanır; 2 sn'den kısa süren kopmalarda şerit gösterilmez. Bağlantı gelince şerit kendiliğinden kapanır; profil, mağaza ve sıralama yükleme çarkına düşmeden arka planda güncellenir.
3. **Maç İzolasyonu ve Arka Plan (Lifecycle) Yönetimi:** Aktif maç ve lobi ekranlarında (`MatchScreen`, `MatchmakingScreen`, `FriendHostScreen`, `FriendJoinScreen`, `FriendMatchRevealScreen`) global şerit bastırılır (`isOfflineBannerSuppressed`). Online maçta ve arkadaş düellosunda sunucu yetkili olduğundan maç arka planda devam eder, istemci 25 sn pencereyle yeniden bağlanma ve `sync` işletir. **Bot maçında (MatchController):** Uygulama arka plana geçtiğinde (`paused`, `inactive`, `hidden`), tek kişilik deneyimi korumak ve haksız süre kaybını önlemek için aktif tur süresi, bot düşünme gecikmesi ve tur geçiş zamanlayıcıları dondurulur; uygulama öne geldiğinde (`resumed`) süre kaldığı yerden sessizce devam eder (ek bir duraklatma diyaloğu açılmaz, klavye/ekran durumu korunur, maç bittiğinde veya kullanıcı çıktığında lifecycle dinleyicisi otomatik olarak kaldırılır).
4. **Ağ Gerektiren Eylemler:** Ağ bağlantısı yokken Hızlı Maç, Arkadaşınla Oyna (Oda Kur/Katıl), Mağaza satın alma/kuşanma, Enerji paketi alma, Hesap silme ve Engelleme gibi eylemler başlatılmaz; kullanıcıya kayan SnackBar ile `noInternetActionError` ("Bu işlem için internet bağlantısı gerekiyor.") gösterilir. Hızlı Maç internetsizken gizlice bot maçına düşürmez (yalnızca online eşleşme zaman aşımı/circuit breaker durumunda bot fallback çalışır).
5. **Sunucu Sağlık Kontrolü (`GET /health`):** Cihaz Wi-Fi/hücresel ağa bağlıyken internet çıkışı olup olmadığını (captive portal vb.) doğrulamak için sunucunun `/health` uç noktasına hafif bir probe atılır. Sürekli polling yapılmaz; yalnızca ağ geçişlerinde, kullanıcı tekrar dene butonuna bastığında ve uygulama ön plana geldiğinde (`resumed`) 5 sn throttle ile kontrol edilir. Bağlantı veya zaman aşımı hatası haricinde HTTP yanıtı (404 dahil) gelirse cihaz çevrimiçi kabul edilir.

### 6c) Global Maç İsteği Katmanı ve Bildirim Bileşenleri (GlobalMatchRequestOverlay)
`MaterialApp.builder` içinde `Navigator`'ın üstünde bir `Stack` olarak yer alır. Flutter'ın overlay metinlerine uyguladığı varsayılan sarı çift alt çizgileri (`yellow double underline`) engellemek amacıyla üst katman şeffaf bir Material (`Material(type: MaterialType.transparency)`) ve `DefaultTextStyle(decoration: TextDecoration.none)` ile sarmalanmıştır. Boş alanlarda altındaki sayfalara dokunmayı engellemez (`RenderProxyBox` geçirgenliği; üst katmanda yalnızca kart, çip ve tostların kendisi dokunuşu yakalar).
1. **Gelen İstek Bildirim Bandı (`IncomingMatchRequestBanner`):**
   - **Giriş Animasyonu ve Konum:** Ekranın üstünden (SafeArea altına) 250 ms `easeOutCubic` eğrisiyle kayarak iner (`MediaQuery.disableAnimations` açıkken animasyonsuz doğrudan belirir).
   - **Tasarım Dili:** Neo-brutalist kart stili (`card` beyaz zemin, 2 px `ink` kenarlık, `0 3px 0 ink` sert gölge, 16 px yuvarlatılmış köşe, `space12` iç boşluk).
   - **Görsel İçerik:** Sol tarafta rakibin avatarı ve kuşandığı çerçeve (`PlayerAvatar.opponent`, `VisualFrameRegistry` desteği). Ortada Fredoka 16/700 başlık ("<Ad> seninle rövanş istiyor" [origin: rematch] veya "<Ad> seninle maç yapmak istiyor" [origin: profile]) ve altında Nunito 13/700 ikincil açıklama ("Dostluk maçı" [friendly] veya "Dereceli maç · 1 enerji" [ranked]). Asla bot rozeti, etiketi veya ibaresi yer almaz.
   - **Geri Sayım Çubuğu:** Kartın hemen altında 45 saniyeden geriye doğru kesintisiz azalan 4 dp pürüzsüz geri sayım çubuğu (`SmoothProgressBar`: mint zemin, primary dolgu).
   - **Eylemler:** Sağ tarafta (dar ekranlarda altta) iki neo-brutalist buton: "Kabul Et" (`PrimaryButton`: yeşil dolgu, basılınca beyaz spinner, işlem sırasında kilitli) ve "Reddet" (`SecondaryButton`: beyaz zemin, 2 px ink kenarlık).
2. **Giden İstek Kompakt Çipi (`OutgoingMatchRequestChip`):**
   - **Tasarım Dili:** Üstte güvenli alanda ortalanmış kompakt hap çip (40 dp yükseklik, `card` zemin, 2 px `ink` kenarlık, `0 2px 0 ink` sert gölge, tam yuvarlak köşe).
   - **Görsel İçerik:** Fredoka/Nunito 13/700 metin: `"<Ad> yanıtı bekleniyor · NN sn"`. Sağında tehlike çerçeveli küçük "İptal" butonu (`card` beyaz zemin, kırmızı dolgu yok, yazı `dangerText`, ince 1.5 px `danger` kenarlık, 8 dp köşe yuvarlaklığı; 40 dp çip yüksekliğiyle tam uyumlu ve çipin 2 px dış ink kenarlığıyla çakışmayacak şekilde boyutlandırılmış, dokunma alanı 36×36 dp).
   - **İstiflenme:** Hem gelen hem giden istek aynı anda varsa, giden istek çipi gelen bandın 8 dp altında dikey olarak istiflenir.
3. **Geri Bildirim Tostları (`MatchRequestToastWidget`):**
   - **Karakter:** SnackBar yerine ekranın üstünden inen 3.2 saniye ömürlü tek seferlik neo-brutalist tost kutucuğu.
   - **Stiller:** Tehlike / Olumsuz (`card` beyaz zemin, kırmızı dolgu yok, 2 px `danger` kenarlık, `dangerText` metin, `0 2px 0 ink` sert gölge, hata ikonu; beyaz zemin üzerinde 6.45:1 kontrast ile WCAG AA >= 4.5:1 gereksinimini sağlar) ve Nötr (`card` zemin, 2 px `ink` kenarlık, `ink` metin, `0 2px 0 ink` sert gölge, bilgi ikonu).
   - **Mesajlar:** Reddedildiğinde *"İstek reddedildi"*, süre dolduğunda *"İstek yanıtsız kaldı"*, engelli/çevrimdışı/meşgulde *"Oyuncu şu an müsait değil"*, cooldown devredeyken *"Tekrar istek göndermek için {n} sn bekle"*, spam sınırında *"Çok fazla istek gönderdin, biraz bekle"*, bağlantı yokken *"Bağlantı kuruluyor, tekrar dene"*, enerjisiz kabulde `EnergyDepletedBottomSheet` açılır.
4. **Bastırma ve Erişilebilirlik Kuralları:**
   - **Meşguliyet Bastırması (`PresenceController.busy`):** Oyuncu aktif maçtayken (`in_match`), eşleşme ekranındayken (`friend_reveal`), kuyruktayken (`matchmaking`) veya oda ekranlarındayken gelen ve giden istek görsel bileşenleri otomatik olarak gizlenir/bastırılır.
   - **Onboarding Koruması:** Kullanıcı henüz takma ad seçmemişken (`!profile.hasNickname`) istek bileşenleri gösterilmez.
   - **Erişilebilirlik:** `Semantics(liveRegion: true)` ile yeni istek geldiğinde ekran okuyucuya anons edilir.

### 6d) Reklam Alanları ve Ödüllü Reklam Butonları
1. **Paylaşımlı Adaptive Banner (`AdBannerSlot`):**
   - **Konum:** Yalnızca `MainShell` içindeki `Scaffold.bottomNavigationBar` sütununda `AppBottomNavBar`'ın hemen üstünde yer alır (`AdConfig.bannerTabIndices = {0, 1, 2, 3}`; Ana Sayfa, Sıralama, Mağaza, Profil).
   - **Güvenli Ayrım:** Yanlışlıkla tıklamayı önlemek için banner ile alt gezinme çubuğu arasında `10 px` (`AppDimens.space10`) dikey boşluk bulunur.
   - **Daraltma:** Reklamlar kapalıysa (`!AdConfig.isAdsEnabled`), cihaz çevrimdışıysa, UMP izni yoksa veya reklam yüklenmediyse `SizedBox.shrink()` döner; yüklendiğinde `200 ms` `AnimatedSize` ile açılır.
   - **Maç ve Ayarlar Koruması:** Eşleşme, aktif maç, maç sonu, dostluk maçı ve Ayarlar ekranları `MainShell` üstüne yeni rota olarak açıldığından banner bu ekranlarda yer almaz.
2. **Ödüllü Reklam Butonu (`RewardedAdActionButton`):**
   - **Yerleşim:** Yalnızca `AdConfig.isAdsEnabled && profile.adRewards.enabled` iken ayrı bir kart/kutu olmadan tek, yatayda ortalı kompakt buton (`RewardedAdActionButton`) olarak gösterilir: `EnergyDepletedBottomSheet` (`"Reklam İzle +1 Enerji"`), Mağaza > Enerji sekmesi (`EnergyTabView`, sekmenin en üstünde enerji kartının hemen üstünde ve yalnızca `current < max` iken; enerji doluysa buton gizlenir, boşluk bırakılmaz ve her iki sekmenin üst boşluğu `24 dp` ile tutarlı kalır) ve Mağaza > Jeton sekmesi (`CoinsTabView`, jeton paketleri kartının üstünde `"Reklam İzle +15 Jeton"`). Miktar ve günlük sınır değerleri `profile.adRewards` alanından okunur.
   - **Bekleme Süresi (Tek Kaynak):** `AdRewardControllerState.cooldownEndLocalMs` mutlak yerel bitiş zamanı olarak tutulur; sekme değişimi, widget yeniden oluşturma veya arka plana gidip gelme geri sayımı sıfırlamaz, Jeton ve Enerji sekmeleri aynı kalan saniyeyi gösterir.
   - **Tasarım ve Durumlar:** Oyunun sarısı (`AppColors.coin`) dolgu, 2 px `ink` kenarlık, `0 3px 0 ink` sert gölge; kompakt boyut (`42 dp` yükseklik, `radiusButton + 4 = 24 dp` köşe, `12 dp` yatay dolgu, `14 pt` yazı, `26 dp` `assets/icons/ad_watch.svg` ikonu, sayaç rozeti yok).
     - *Hazır:* Etkin sarı buton.
     - *Yükleniyor:* Spinner + `"Reklam yükleniyor..."` (pasif).
     - *Hak bitti:* Hafif soluk sarı buton, dokunulabilir; dokunulunca standart `SnackBar` mesajı gösterilir (jeton: `"Bugünkü ücretsiz jeton hakkın doldu. Yarın tekrar gel!"`, enerji: `"Bugünkü ücretsiz enerji hakkın doldu. Yarın tekrar gel!"`).
     - *Bekleme süresi:* `"Bekle: NN sn"` canlı geri sayım (pasif).
     - *Çevrimdışı:* Pasif.
     - *Hazır değil:* Dokunulunca kısa bilgi snackbar'ı ve ön yükleme tetiklenir.

## 7. Ekranlar

Tüm ekranlar zemin `surface`, yan boşluk 20, üst 24.

**0) Başlangıç Açılış Ekranı (Splash Gate) & Native Splash** – Soğuk başlangıçta Android native splash (`launch_background.xml` ve Android 12+ için `values-v31/styles.xml` içinde `windowSplashScreenBackground`, zemin rengi `#000000` / `@color/splash_background`) devreye girer; Flutter ayağa kalktığında `SplashGate` ile kesintisiz siyah zemin üzerinde devam eder (açılışta renk titremesi olmaz).
- *İçerik:* Siyah zemin (`SplashConfig.backgroundColor`, `#000000`) üzerinde ortalanmış beyaz RieStudio logosu (`riestudio_logo_white.png`, ekran genişliğinin ~%45'i, en fazla 200 dp). Splash süresince sistem çubukları `SystemUiOverlayStyle.light` (açık renkli ikonlar) olarak ayarlanır, splash bitince uygulamanın normal stiline dönülür.
- *Süre ve Geçiş:* En az 1200 ms (`SplashConfig.minSplashDuration`), ilk kare ve yüklemeler hazır olduğunda fazladan beklemeden 250 ms fade-out (`SplashConfig.fadeDuration`) ile ana akışa geçilir; geçişte beyaz/renk parlaması oluşmaz.
- *Tekil Gösterim:* Sadece soğuk başlangıçta 1 kez gösterilir (`SplashConfig.hasShownSplash`), arka plandan öne dönüşlerde veya sayfa geçişlerinde tekrarlanmaz.

**1) Ana ekran** – Üstte solda: avatar (44, dokununca alt bardaki Profil sekmesine geçiş yapar, `bottomNavIndexProvider: 3`; alt bar görünür kalır ve geri butonu çıkmaz) + oyuncu adı (uzun takma adlarda tek satırda kalıp üç nokta ile kesilir). Sağda sırayla: birleşik ekonomi rozeti (`CoinPill`: tek yuvarlatılmış beyaz kapsül içinde `coin` daireli "G" ve Fredoka 18/600 jeton sayısı; enerji sistemi açıkken ince dikey `mint` ayırıcı ve `coin` daireli yıldırım simgesi + Fredoka 16/700 enerji sayısı; 2 px `ink` kenarlık; enerjiye dokununca mağazanın "Enerji" sekmesi açılır, jeton kısmı tıklanınca Mağaza > Jeton sekmesine geçer; enerji kapalıyken yalnızca jeton bölümü görünür) ve ayarlar ikon butonu (sağ grup kullanıcı adının uzunluğundan bağımsız olarak her zaman sağ kenara yaslıdır). Logo (üstten ~36 dp boşlukla ortalı), altında "Hızlı düşün, doğru yaz!" (Nunito 17/700, `muted`). Butonlar: "Hızlı Maç" (ana, alt yazı: "Rastgele bir rakiple eşleş") ve "Arkadaşınla Oyna" (ikincil, tam genişlik). **Antrenman modu yok.** Altında "SON MAÇLARIM" etiketi ve son 10 maçın kartlı, kaydırılabilir listesi (kartlar ve liste alt navigasyon çubuğu ile en az 16 dp mesafe bırakacak şekilde sonlanır). **Sıralama mutlaka en yeni maç en üstte, yukarıdan aşağıya eskiye doğrudur** (maçın bitiş zamanına göre azalan); kartlarda tarih gösterilmez. **Son Maçlarım Boş Durumu:** Yerel maç geçmişi boşken eğer sunucuda kayıtlı maç varsa (`stats.played > 0`), "Maç geçmişi çıkış yapınca veya hesap değiştirince sıfırlanır. Yeni oynadığın maçlar burada görünecek."; henüz maç yoksa (`stats.played == 0`) veya istatistikler yüklenmemişse/hatalıysa "Henüz maç oynamadın. İlk maçını oyna!" gösterilir (boş durum kartı da alt bara değmez, en az 16 dp boşluk korunur). **Altta alt gezinme çubuğu vardır** (Ana Sayfa, Sıralama, Mağaza, Profil; ana ekranda "Ana Sayfa" etkin). Üstteki avatar ve ayarlar kısayolları korunmuştur; Sıralama ekranına alt gezinme çubuğundaki "Sıralama" sekmesinden erişilir.
- **Arkadaşla Düello Alt Sayfası (FriendDuelBottomSheet):** "Arkadaşınla Oyna" butonuna dokunulduğunda alttan açılır. Zemin rengi beyaz kart rengidir (`AppColors.card`, 24 dp üst köşe yuvarlaklığı, `Colors.transparent` modal zemini). Başlığın sağında kapatma (X) butonu bulunmaz; pencere üst tutamaçtan aşağı kaydırma, pencere dışına dokunma veya sistem geri tuşu ile kapanır (`isDismissible: true`, `enableDrag: true`). Başlık ("Arkadaşla Düello") sola hizalıdır. İki seçim kartı içerir: "Oda Kur" (`friend_create_room.svg`) ve "Koda Katıl" (`friend_join_code.svg`). İkonlar çerçevesiz, ~56 dp boyutunda ve doğrudan kartın sol tarafındadır; renklendirme filtresi uygulanmaz (orijinal çok renkli SVG). Sağ tarafta başlık, açıklama ve sağ ok (`chevron_right`) yer alır.
- **Arkadaşla Düello Akışı ve Eşleşme Ekranı (FriendMatchRevealScreen):**
  - "Oda Kur" seçilince `FriendHostScreen` açılır: Sol üstte standart çerçeveli geri ikon butonu (`AppIconButton`, `AppIcons.back`, odayı iptal edip çıkar), ortalı "Arkadaşla Düello" başlığı, 6 haneli davet kodu, 5 dk geri sayım, okunaklı SnackBar ile panoya kopyalama (`AppColors.ink` zemin, `AppColors.card` yazı, WCAG AA uyumlu 9.38:1 kontrast, alttaki "Odayı Kapat" butonunu örtmeyen `floating` margin), WhatsApp/Telegram paylaşımı, ortada dengeli bekleme göstergesi ve animasyonlu üç nokta, altta "Odayı Kapat" ikincil butonu yer alır (ipucu kartı kaldırılmıştır).
  - "Koda Katıl" seçilince `FriendJoinScreen` açılır: Sol üstte standart çerçeveli geri ikon butonu (`AppIconButton`, `AppIcons.back`), ortalı "Koda Katıl" başlığı, 6 haneli kod giriş alanı (izinli 28 karakter filtresi), panodan yapıştırma butonu.
  - Rakip katıldığında hem Host hem Join istemcisine sunucudan `matched` mesajı gelir. Her iki taraf da doğrudan maç ekranına geçmek yerine yeni `FriendMatchRevealScreen` ekranına yönlendirilir.
  - `FriendMatchRevealScreen`: Üstte "Düello başlıyor!" başlığı (Fredoka 30/700); ortada iki oyuncunun çerçeveli avatarı ve adları (solda "Sen" ve kullanıcının kuşanılmış çerçeveli avatarı, ortada Fredoka 26 "VS", sağda rakibin çerçeveli avatarı ve takma adı); altta 3.5 sn'de dolan metinsiz ince ilerleme çubuğu (`AppProgressBar.filling`). Geri tuşu ve çıkış tamamen kilitlidir (`PopScope(canPop: false)`).
  - 3.5 sn dolunca `pushReplacement` ile `MatchScreen`'e geçilir ve `startOnlineMatch` tam bu geçiş anında tetiklenerek maç odası WebSocket'ine bağlanılır. Sunucu tur sayacını ancak iki taraf da odaya bağlandığında başlattığı için ilk tur süresinden kayıp yaşanmaz.
  - **Rövanş (Rematch) Entegrasyonu [ADIM 3/4]:** `FriendMatchRevealScreen`, rövanş kabulü sonrasında hem arkadaş maçı (`isFriendly: true`) hem de rankli hızlı maç (`isFriendly: false`) rövanşlarında ortak eşleşme ekranı olarak kullanılır (`openRematchReveal` yardımcısı ile `pushReplacement` yapılarak açılır). `isFriendly: false` olduğunda `startOnlineMatch` rankli modda başlar ve rankli rövanşta sunucudan gelen güncel bakiye doğrultusunda enerji senkronizasyonu işletilir.

**2) Eşleşme bekleme** – Sol üstte kapat. Ortada: kendi avatarın (92) · "VS" · kesik çizgili "?" avatarı. "Rakip aranıyor…" (Fredoka 30/700), altında "Birazdan başlıyoruz". Üç noktalı yükleme göstergesi (nokta renkleri `primary`/`bright`/`mint`, sırayla yanıp söner). Altta `MatchTipCard` ipucu kartı (oyunun doğrulanmış kurallarına dayalı 26 maddelik dinamik havuzdan `MatchTipSelector` ile art arda tekrar etmeyecek biçimde seçilir) ve "Vazgeç" butonu.

**3) Maç ekranı** – Üstte kapat ikonu + "Tur 2" hapı (paydasız: maç 2 ya da 3 tur sürebildiği için "/ 3" yazılmaz). İki oyuncu kartı (bkz. oyuncu kartı; sırası olan kart süre çubuğudur). Soru kartı. Cevap geçmişi (balonlar aşağıdan yukarı birikir, en yeni en altta). Doğru olmayan denemeler de aynı listede kırmızı balonla görünür. En altta giriş alanı + gönder.

**4) Tur sonu** – Üstte "Tur N" hapı (paydasız). Ortada 104 px yuvarlak ikon, başlık, neden ve skor kartı (Fredoka 52). Altta "Tur N+1 birazdan başlıyor" ve kısa geri sayım çubuğu (**[VARSAYIM]** yaklaşık 3 sn, otomatik geçiş). Üç varyant:
- **Kazandın:** daire `bright` zemin, 4 px `ink` kenarlık ve gölge, içinde onay. Başlık "Turu kazandın!" (`ink`). Neden: "Rakibin süresi doldu".
- **Kaybettin:** daire `dangerSoft` zemin, 4 px `dangerDark` kenarlık ve gölge, içinde `dangerText` çarpı. Başlık "Turu kaybettin" (`dangerText`). Neden: "Süren doldu".
- **Beraberlik:** daire `mint` zemin, `ink` kenarlık, içinde eşit işareti. Başlık "Tur berabere" (`ink`). Neden: "Tüm cevaplar söylendi". Alt yazı "Yeni tur birazdan başlıyor" (berabere tur sayıya dahil olmadığı için tur numarası değişmez).
- Tur sonu nedeni yalnızca iki türdür: süre dolması ya da cevapların tükenmesi (beraberlik). Ara turlarda (maçı bitirmeyen turlarda) bu ekran 3 sn boyunca geri sayım çubuğuyla gösterilir. **Maçı bitiren turda ise bu ara tur-sonu ekranı gösterilmez;** tahta üzerinde ~500 ms'lik kısa ve doğal bir duraklamanın ardından doğrudan maç sonucu ekranına yumuşak geçiş (350 ms easeOut) yapılır. Rakip terk ettiyse ya da oyuncu maçtan çıktıysa ara ekran zaten atlanır.

**5) Maç sonucu** – Sol üstte kapat (ana ekrana). Ortada tur sonuyla aynı boyutta (104 px) ikon dairesi, başlık, skor ("Sen 2 – 1 Rakip"), jeton ödülü kartı. Altta Rövanş Eylem Alanı (ana buton yuvası) ve her zaman "Maç Detayı" (ikincil). Varyantlar:
- **Kazandın:** daire `bright` zemin, içinde kupa (gövdesi `coin`). Başlık "Kazandın!" (46, `ink`).
- **Kaybettin:** daire `dangerSoft` zemin, 4 px `dangerDark` kenarlık ve gölge, içinde `dangerText` "tekrar" oku. Başlık "Kaybettin" (46, `dangerText`).
- **Bitiş Sebebi / Terk Notu:** Başlığın altında 14 pt kalın alt satır olarak gösterilir:
  - Süre aşımıyla bitişte: "Rakibin süresi doldu" (`muted`) veya "Süren doldu" (`dangerText`).
  - Tur sınırına (5 tur) ulaşılarak skor üstünlüğüyle bitişte: "Tur sınırına ulaşıldı" (`muted`).
  - Terk ve kopma durumlarında: "Rakip maçtan ayrıldı" (`muted`), "Maçı terk ettin" (`dangerText`), "Bağlantın koptu" (`dangerText`), "Rakibin bağlantısı koptu" (`muted`).
- Jeton ödülü kartı normal çevrimiçi maçlarda kazanılan jeton miktarını gösterir: kazanılan jeton 0 ise "0 jeton", pozitif ise "+N jeton" (örn. `+30 jeton`) yazılır. Arkadaş maçlarında jeton ödülü verilmediği için bu kart gösterilmez. Maç sonu ekranında rakip kartı veya engelle butonu yer almaz; ekran düzeni üst bar, sonuç ikonu, başlık, skor, jeton kartı ve altta aksiyon butonlarıyla dengeli dağılır. Oyuncu engelleme işlemi Maç Detayı ekranından veya sıralama tablosundan açılan oyuncunun herkese açık profil ekranından (`PublicProfileScreen`) gerçekleştirilir.
- **Rövanş Eylem Alanı ve Arayüz Durumları (Maç İsteği Kanalı - FAZ 4/4):**
  - Eski oda soketi rövanş akışı kaldırılmış; rövanş `/ws/user` kanalına (`origin: "rematch"`) taşınmıştır.
  - Maç sonu durum modelini (`MatchEndRematchState`) hem insan hem bot rakipler ortaklaşa paylaşır.
  - **idle:** `PrimaryButton` "Rövanş". Dokununca online ise `/ws/user` üzerinden `sendRematchRequest` çağrılır, bot maçı ise istemci bot denetleyicisini (`BotRematchController`) başlatır.
  - **pendingSent:** Üstte "Rövanş bekleniyor · NN sn" (`muted`, 14 pt, kalın); altta tehlike çerçeveli "İptal" `SecondaryButton.danger` (`match_end_rematch_cancel_button`: `card` zemin, `danger` kenarlık, `dangerText` metin). İptal edilince istek geri çekilir ve alan yalnızca "Ana Sayfa" durumuna geçer.
  - **pendingReceived:** Üstte "<Rakip adı> rövanş istiyor!" (`muted`, 14 pt, kalın); altta yan yana iki buton: "Reddet" (`SecondaryButton`) ve "Kabul Et (NN)" (`PrimaryButton`). Reddet -> `decline()`, Kabul -> `accept()`.
  - **starting:** Pasif (dokunulamaz) `PrimaryButton` "Rövanş başlıyor...".
  - **declined / expired / unavailableReason / error / unavailable:** Ana buton yuvasında `PrimaryButton` "Ana Sayfa" (kök navigasyon pop mekanizmasını kullanır).
    - Butonun hemen üstünde 8 dp boşlukla ortalı durum bilgi satırı yer alır:
      - `declined`: "Rövanş reddedildi" (KIRMIZI: `AppColors.dangerText`).
      - `expired`: "Süre doldu" (`muted`).
      - `unavailableReason`: "Rakip şu an müsait değil" (`muted`).
      - `error`: hata koduna göre "Enerjin yetersiz" (`no_energy`, `dangerText`), "Rakibin enerjisi yetersiz" (`opponent_no_energy`, `dangerText`), "Rakip şu an müsait değil" (`unavailable`, `cooldown_active`, `rate_limited`, `invalid`, `muted`).
      - `unavailable`: Üstte bilgi satırı GÖRÜNMEZ, yalnızca "Ana Sayfa" butonu yer alır.
  - **"Rakip ayrıldı" Durumunun Kaldırılması:** Yeni modelde rakip maç sonu ekranından çıksa bile istek 45 sn boyunca sunucu ve istemci üzerinde geçerliliğini koruduğu için "Rakip ayrıldı" ifadesi ve durumu tamamen kaldırılmıştır.
  - **Maç Başına Tek İstek Kuralı:** Terminal durumlarda (ret, süre dolumu, müsait değil, iptal) rövanş butonu tekrar aktif olmaz; kullanıcı yalnızca "Ana Sayfa" butonunu görür.
  - **Satır İçi Kayıt ve Bastırma (`inlineHandledRematchOpponentUidProvider`):** `MatchEndView` açıkken, bu ekrandaki rakip UID'si kayıt altına alınır. `GlobalMatchRequestOverlay` bu UID'ye ait rövanş isteklerinde üstten açılan bildirim bandını, bekleme çipini ve tostları bastırır. Kullanıcı ekrandan ayrıldığında (`dispose`), kayıt kesinlikle sıfırlanır ve hâlâ aktif olan istek ana sayfada global bildirim olarak gösterilir.
  - **Çift Navigasyon Koruması:** Eşleşme tamamlandığında (`matched`), navigasyon yalnızca global dinleyici (`GlobalMatchRequestOverlay`) tarafından kök navigatör üzerinden yürütülür; `MatchEndView` kendi içinde rota açmaz.
  - **Ranked Enerji Ön Kontrolü:** Maç rankli ise (`isFriendly: false`) ve profil enerjisi < 1 ise Rövanş veya Kabul Et butonuna basıldığında sunucuya istek atılmaz, doğrudan `EnergyDepletedBottomSheet` açılır. Arkadaş ve bot maçlarında enerji kontrolü bypass edilir.
  - **Bot Maçı Rövanş Simülasyonu:** Sunucuya hiçbir ağ isteği göndermez. Normal bitişte `idle` ile başlar; kullanıcı Rövanş'a basınca ~%85 olasılıkla 5–10 sn rastgele bekleme sonrası bot reddeder ("Rövanş reddedildi", `dangerText`), ~%15 olasılıkla bot sessiz kalarak 45 sn dolunca süre aşımına uğrar ("Süre doldu"). Terk / kopma bitişlerinde rövanş sunulmaz (`unavailable` -> "Ana Sayfa"). Kullanıcı iptal ederse sayaç durdurulur ve "Ana Sayfa" gösterilir.
  - **Ayarlar ("Maç İstekleri"):** Ayarlar ekranında "Maç İstekleri" bölümü altında "Maç isteklerine izin ver" Switch satırı (`settings_allow_match_requests_switch`). Değer `profileProvider.allowMatchRequests` üzerinden yönetilir; kapatıldığında oyuncu başkalarına istek gönderebilir fakat kendisine gelen istekler engellenir.
  - **Duyarlı Tasarım (Responsive Layout):** `LayoutBuilder + SingleChildScrollView + ConstrainedBox + IntrinsicHeight` mimarisiyle 320–360 dp genişliklerde ve %150 yazı ölçeğinde (textScaler 1.5) hiçbir RenderFlex taşması yaşanmaz.

**6) Maç detayı** – Ana ekrandaki maç kartına ya da maç sonucu ekranındaki "Maç Detayı" butonuna dokununca açılır. Üstte geri ikon butonu + "Maç Detayı". Özet kartı: solda kendi avatarın ("Sen"), ortada skor (Fredoka 42) ve altında sonuç etiketi, sağda rakibin avatarı ve adı. Arkadaş maçlarında (`isFriendly: true`), sonuç etiketinin hemen altında ikincil metin stiliyle (12, `muted`) "Arkadaş maçı" notu yer alır. Terk ya da kopma durumunda etiketin altında küçük not (12, `muted`): "Rakip maçtan ayrıldı" / "Maçı terk ettin" / "Bağlantın koptu" / "Rakibin bağlantısı koptu". Bağlantı kopması yüzünden kesinleşmemiş kayıtlarda (sunucudan kesin sonuç alınamamışsa) bu notun altına ikinci bir satır eklenir: "Skor, bağlantı kopmadan önceki duruma göredir." (12, `muted`).
- **Rakip Profili Etkileşimi:** Özet kartındaki rakip bölümü (avatar + takma ad), gerçek bir online maç kaydıysa (`botlaOynandi: false`) ve `opponentUid` doluysa herkese açık profile geçiş alanı sağlar (`Semantics` butonu: "<rakip> profilini aç", dokunma alanı >44 dp). Takma adın hemen sağında soluk renkli bir sağ ok (`AppIcons.arrowList`, 11 px) yer alır. Dokunulduğunda `openPublicProfile(context, opponentUid)` çağrılır. `opponentUid` null olan eski kayıtlarda, bot maçlarında (`botlaOynandi: true`) veya kullanıcının kendi UID'sinde alan dokunulamaz kalır ve ok/ipucu çizilmez. Ana ekrandaki `MatchCard` liste kartının tümü maç detayına yönlendirdiği için hareket çakışmasını ve dar ekranda kalabalığı önlemek adına profil dokunması Maç Detayı ekranındaki bu kartta konumlandırılmıştır.
- Altta tur kartları (kaydırılabilir, çubuk gizli): üstte etiket satırı "TUR N · SONUÇ" (bölüm etiketi stili; sonuç metni: KAZANDIN `primary`, KAYBETTİN `dangerText`, BERABERE ve YARIM KALDI `muted`), altında soru metni (kartın tüm genişliğini kullanır), sağda ok. Turlarda ayrı sonuç rozeti yoktur; rozet yalnızca üstteki özet kartındadır. Karta dokununca açılır/kapanır (200 ms), açık kartta ok aşağı döner. Ekran açıldığında tüm turlar kapalı gelir.
- Açık turda denemeler kronolojik sırayla balon olarak görünür (kendi sağda, rakip solda; doğru: `bright` / `card`, ana cevap yazımıyla; kabul edilmeyen: kırmızı balon, kullanıcının girdiği metinle). Denemesi olmayan turda "Bu turda deneme yok" (12, `muted`).
- Tur sonuçları: KAZANDIN / KAYBETTİN; berabere biten tur BERABERE; maçı terk etme yüzünden yarım kalan tur YARIM KALDI (terk edilen tur KAYBETTİN sayılmaz). Gerçek bir gönderimi olmayan (boş metinli) kayıtlar listede hiç gösterilmez.
- **İtiraz:** Kendi kabul edilmeyen ("yanlış" ve "çok yakın") cevap balonuna dokunmak onu seçer; varsayılan seçili olan turdaki **son** kabul edilmeyen denemendir. Seçili balonun altında uyarı kutusu çıkar (`dangerSurface`, `dangerSoft` kenarlık): "\"X\" kabul edilmedi. Sence doğru muydu?" ve altı çizili "İtiraz et" eylemi. Gönderildikten sonra eylem "İtiraz gönderildi" (`muted`, dokunulamaz) olur. Daha önce söylenmiş cevap seçilirse kutu yalnızca "Bu cevap daha önce söylenmişti" der, eylem yoktur. Rakibin cevapları için itiraz yoktur.

Henüz çizilmemiş ekranlar (giriş, sıralama, mağaza, profil, ayarlar) ilgili fazlarda bu rehberdeki bileşenlerle tasarlanır.

**6b) İlk açılış / Onboarding (Takma Ad Belirleme)** – Yeni kurulumda veya hesaptan çıkış sonrasında açılır. Misafir (anonim) kullanıcılar sunucudan otomatik "M-####" takma adıyla döndüğü için bu ekranı görmez, doğrudan ana ekrana geçer. Bu ekran yalnızca sunucuda henüz takma adı bulunmayan yeni Google kullanıcıları için gösterilir. Logo ortalı, altında "Hoş Geldin!" ve "KelimeVS’de seni nasıl çağıralım?". Tek satır giriş alanı (kart zemin, 3 px `ink` kenarlık, köşe 18), anlık doğrulama, hata/kural ipucu ve 16 karakter sayacı. Butonlar: "Devam" (`PrimaryButton`, yalnızca geçerli ad girildiğinde aktif), altında "Google ile Devam Et" (`SecondaryButton`) ve açıklama metni ("Önceki hesabın varsa Google ile devam et.", Nunito 12/700 `muted`). Dönen kullanıcılar doğrudan mevcut hesaplarına giriş yapabilir; sunucudan profil ve takma ad durumu kesinleşene kadar (`authState.isLoading` ve profil yüklenme aralığında) standart yükleme göstergesi görünür, takma ad ekranı geçici olarak dahi olsa asla açılmaz; sunucuda profili olan kullanıcılar takma ad ekranına hiç düşmeden doğrudan ana ekrana geçer. Hesabı olmayan bir Google hesabıyla giriş yapılırsa takma ad ekranında kalıcı inline bilgi kutusu gösterilir (`card` zemin, `mint` 2 px kenarlık, `borderRadiusAlertBox` 16, bilgi ikonu, "Bu Google hesabında henüz KelimeVS hesabı yok. Bir takma ad seç, hesabın bu Google hesabına bağlı olarak oluşturulsun." ve Google e-postası); takma ad kaydedilince ana ekrana geçilir. Giriş sırasında her iki buton kilitlenir ve çift tıklama/geri gitme engellenir.

**7) Profil** – Alt gezinme çubuğundan veya ana ekrandaki avatara dokunulduğunda alt barın Profil sekmesine geçilerek açılır (kök navigasyon içinde yer aldığı için sol üstte geri butonu çıkmaz). Üst çubukta "Profil" başlığı ortalıdır; sağ üstte `AppIconButton` stilinde üç nokta (daha fazla) ikon butonu yer alır. Sekme değişiminde profil verisinin bayat kalmaması için sunucuyla senkronizasyon tetiklenir. Ortada büyük harf avatarı (takma adın ilk harfi), altında takma ad (Fredoka 22/600).
- **Takma Ad Düzenleme Durumu:** Google hesabı bağlı olan kullanıcılarda takma adın altında "Adı Değiştir" ikincil butonu yer alır. Misafir hesaplarda takma ad değiştirilemez; buton yerine bir bilgi kartı gösterilir ("Misafir hesabın otomatik bir ad kullanır. Google ile giriş yaparak kendi adını seçebilirsin." ve "Google ile Bağla" butonu). Google'a bağlanan hesap otomatik adını korur, ancak ilk özel ad seçimi kota harcamadan serbestçe yapılabilir. Sonraki değişiklikler 24 saatlik kayan pencerede en fazla 2 kez yapılabilir (hak bittiğinde sonraki hak zamanı ilk değişikliğin üzerinden 24 saat geçince açılır).
- **Oyuncu İstatistikleri:** "Adı Değiştir" butonunun hemen altında 3'lü kart satırı (`card` zemin, `mint` 2 px kenarlık, `borderRadiusListCard` 16 px, dikey 12 dp dolgu):
  1. **Oynanan Maç:** `${stats.played}` (Fredoka 24/700 `ink`, Nunito 12/700 `muted`).
  2. **Doğru Cevap:** `${stats.correctAnswers}` (Fredoka 24/700 `ink`, Nunito 12/700 `muted`).
  3. **Kazanma:** `%${round(won/played * 100)}` (played == 0 ise "—").
  Yalnızca ranked online maçlar sayılır (bot ve arkadaş düellosu sayılmaz). Kartlar 360 dp ve 320 dp (1.5 textScaler dahil) altında taşma yapmadan ölçeklenir; etiketler gerekirse 2 satıra sarılır, kart yükseklikleri eşit kalır (`IntrinsicHeight`). İstatistik önbelleği `uid` bazlıdır; hesap silme/çıkışta temizlenir. *(Not: mevcut kullanıcılarda doğru cevap sayacı güncelleme anından itibaren birikir).*
- **Başarım Rozetleri Satırı ve Detay Sayfası (`AchievementBadgesRow` & `AchievementDetailSheet`):** Kendi profilinde ve herkese açık profilde istatistik kartlarının hemen altında yer alan paylaşılan yatay rozet satırıdır. Yalnızca açılmış başarımlar sabit prestij sırasıyla (`wins_100` → `first_match`) listelenir; hiç başarım yoksa bölüm tamamen gizlenir. Rozetlerin etrafında kart/kutu veya kenarlık bulunmaz; yalnızca renk filtresiz SVG ikon (`AppPressable` ile basıldığında `scale: 0.92`, en az `48 dp` dokunma alanı) gösterilir. Ekran genişliğine göre tek satırda 4 eşit rozet (`~68–76 dp`, `10 px` aralık; dar `320 dp` ekranlarda küçülerek yine 4'ü sığar) yer alır; 4 veya daha az rozette sağ solma yoktur, 5. rozet ve sonrası için yatay kaydırma ve sağ kenarda `ShaderMask` ile hafif solma uygulanır. Tekrarlanan seri başarımlarında (`count >= 2`) sağ alt köşede ikonla orantılı (`~%30`), `coin` sarısı dolgu ve `1.5 px` `ink` kenarlıklı `"x8"` benzeri sayaç yuvarlağı gösterilir. Rozete dokunulduğunda `PurchaseBottomSheet` düzeninde detay alt sayfası açılır: `84 dp` ikon, başarım başlığı, açıklama, varsa `"xN kez kazanıldı"` etiketi ve `"İlk açılış: 25 Kasım 2026"` tarihi.
- **Hesap Kartı ve Seçenekler Menüsü:** İstatistiklerin altında bağlı değilse "Google ile Bağla" ikincil butonu; bağlıysa Google e-postası ve onay rozetini içeren bağlı hesap kartı yer alır. Altında "Engellenenler" butonu bulunur (bkz. 7c). "Çıkış Yap" ve "Hesabı Sil" eylemleri, sayfa düzenini sadeleştirmek için sağ üstteki üç nokta ikon butonuna bağlı açılır menüye taşınmıştır (`card` zemin, 2 px `mint` kenarlık, `borderRadiusListCard`). Menüde anonim hesapta yalnızca "Hesabı Sil" (`dangerText`), Google'a bağlı hesapta ise aralarında 1 px `mint` ayırıcıyla hem "Çıkış Yap" (`ink`) hem "Hesabı Sil" yer alır. Öğelere dokunulduğunda menü kapanır ve ilgili onay penceresi açılır. Çıkış ve hesap silme onay diyalogları veri kaybı uyarısı içerir.

**7b) Herkese Açık Profil (PublicProfileScreen)** – Sıralama ekranından veya maç geçmişinden başka bir oyuncunun profiline bakıldığında tam ekran sayfa olarak açılır (`openPublicProfile(context, uid)`). Alt gezinme çubuğu bu ekranda gizlenir. Kendi profil ekranıyla tamamen aynı görsel dili ve bileşenleri kullanır:
- **Güvenlik / Kendi Profil Kontrolü:** Ekran açılırken `isCurrentUserProvider(uid)` kontrol edilir; eğer görüntülenmek istenen UID oturum açmış kullanıcının kendi UID'si ise ekran hiç çizilmeden anında `Navigator.pop()` ile kapanır.
- **Üst Çubuk:** "Profil" başlığı ortalı (Fredoka 22/600), sol üstte standart geri butonu (`AppIconButton`).
- **Avatar ve Başlık:** Rakip avatarı `PlayerAvatar.opponent(size: 88, frame: equippedFrame, includeFramePadding: true)` ile çizilir (coin sarısı zemin üzerinde ink harfi ve kuşanılmış çerçeve). Altında takma ad (Fredoka 26/700 `ink`). Oyuncu misafir hesapsa (`isGuest: true`) takma adın altında küçük "Misafir" rozeti (`card` zemin, `mint` kenarlık, Nunito 11/800 `muted`) yer alır.
- **İstatistik Kartları:** Kendi profil ekranından paylaşılan `StatCard` bileşeni kullanılarak yan yana 3 kart gösterilir:
  1. **Oynanan Maç:** `${stats.played}`
  2. **Galibiyet:** `${stats.won}`
  3. **Kazanma:** `${stats.winRateDisplay}` (örn. `%65` veya maç yoksa `—`)
  *(Mağlubiyet kartı, e-posta, bağlı hesap bilgileri, jeton/bakiye ve ad değiştirme alanları herkese açık profilde yer almaz).*
- **Başarım Rozetleri:** İstatistik kartlarının hemen altında, aksiyon alanının üstünde paylaşılan `AchievementBadgesRow` yer alır (yalnızca açılmış başarımlar prestij sırasıyla, hiç yoksa bölüm ve ekstra boşluk gizlenir; engellenmiş oyuncuda da istatistiklerle aynı görünürlüktedir).
- **Butonlar ve Eylemler:**
  - *Engellenmemiş durum (`!isBlocked`):*
    - **Maç İsteği Gönder Butonu (`PrimaryButton`):** Kullanıcı başkasının profilindeyken (`!isSelf`) istatistik kartlarının hemen altında tam genişlikli buton olarak yer alır:
      - Normal durum: "Maç İsteği Gönder" (`AppStrings.matchRequestSendAction`). Dokunulduğunda soket bağlıysa anında istek iletilir; bağlı değilse "Bağlantı kuruluyor..." tostu gösterilir.
      - Bu oyuncuya bekleyen istek varken: Pasifleşir ("İstek Bekleniyor", `matchRequestWaitingAction`) ve hemen altında "İptal" (`SecondaryButton`) butonu belirir.
      - Başka bir oyuncuya bekleyen istek varken: Tıklandığında "Zaten bekleyen bir maç isteğin var" SnackBar'ı çıkarılır.
    - **Engelle Butonu (`SecondaryButton`):** Maç isteği butonunun altında `SecondaryButton` ("Engelle") yer alır.
      - "Engelle" eylemine basıldığında onay diyalogu açılır (`AppConfirmDialog`: "Vazgeç" / "Engelle", "Bu oyuncuyu engellemek istediğinden emin misin?"). Onaylanınca `PublicProfileService.blockUser(uid)` çağrılır, başarılı olunca sayfa anında engelli duruma güncellenir ve "Oyuncu engellendi" SnackBar'ı gösterilir.
  - *Engellenmiş durum (`isBlocked`):* İstatistiklerin hemen altında dikkat çekici bir uyarı kartı yer alır: *"ENGELLENDİ · Seninle eşleşmeyecek"* (`dangerSurface` zemin, `dangerSoft` kenarlık, `dangerDark` etiket metni). "Maç İsteği Gönder" butonu gösterilmez. Altında doğrudan `SecondaryButton` ("Engeli Kaldır") butonu bulunur.
    - "Engeli Kaldır" eylemi onay sormadan doğrudan `PublicProfileService.unblockUser(uid)` çağrısı yapar; başarılı olunca sayfa engellenmemiş duruma döner ve "Engel kaldırıldı" SnackBar'ı çıkar.
- **Hata ve Durum Yönetimi:**
  - *Yükleniyor:* Ortada standart dairesel yükleme göstergesi.
  - *Silinmiş Hesap veya Bulunamadı (`notFound` / `deleted`):* Ortada soluk avatar (opacity 0.35), altında "Bu oyuncu hesabını silmiş" başlığı (Fredoka 22/600), "Bu hesaba artık ulaşılamıyor." açıklaması ve "Geri Dön" butonu (`PrimaryButton`).
  - *Ağ Hatası / Zaman Aşımı:* Hata açıklaması ve "Tekrar Dene" butonu (`publicProfileProvider(uid)`'yi invalidate eder).

**7c) Engellenenler Ekranı (BlockedUsersScreen)** – Profil ekranındaki "Engellenenler" butonuna dokunulduğunda tam ekran sayfa olarak açılır. Sol üstte geri butonu (`AppIconButton`), yanında "Engellenenler" başlığı (Fredoka 22/600).
- **Boş Durum:** Engellenen kullanıcı listesi boşken ortada `EmptyStateCard` içinde dekoratif (88×88 dp, renkli SVG `blocked_empty.svg`, yeşil kalkan ve onay işareti, renk filtresiz, `ExcludeSemantics` korumalı), 16 dp boşluk altında "Henüz engellenen oyuncu yok" başlığı (Fredoka 18/600) ve 8 dp boşluk altında "Oyuncunun profilinden uygunsuz oyuncuları engelleyebilirsin." açıklama metni (`bodyText`) yer alır.
- **Liste Durumu:** Engellenen oyuncular kart listesi olarak sıralanır (`_BlockedUserTile`: yuvarlak harf avatarı, takma ad, engellenme tarihi ve sağda "Kaldır" `SecondaryButton`). "Kaldır" tıklandığında engel kaldırılır ve SnackBar ile geri bildirim verilir.

**8) Liderlik tablosu** – Alt gezinmedeki "Sıralama" sekmesinde açılır. Sekmede açıldığında geri butonu bulunmaz (yalnızca harici bir push rotasından açılırsa geri butonu görünür). Üstte "Haftalık Sıralama" başlığı. Altında "Bu hafta" ve kalan süreyi gösteren hap şeklinde şerit (kart zemini, `mint` kenarlık). Liste: ilk 100 oyuncu; satırda sıra, harf avatarı (36), takma ad ve galibiyet sayısı. İlk üç sıra için sade madalya/kupa vurgusu (1. `coin` sarısı). Kendi satırın `surface` zemin ve `mint` kenarlıkla vurgulanır. İlk 100 dışındaysan listenin altında sabit "Senin sıran" çubuğu (kart zemini, sert gölge). Boş durum: "Bu hafta henüz maç yok". Hata durumunda "Tekrar Dene" butonu. Yalnızca haftalık galibiyetler listelenir (GDD bölüm 5.4).
- **Herkese Açık Profil Etkileşimi:** Sıralama kartlarına veya maç detayındaki rakip alanına dokunulduğunda, oyuncunun herkese açık profil ekranı (`PublicProfileScreen`) açılır (`GET /users/:uid/public`). Bu ekranda 88 px avatar + çerçeve, takma ad, 3 istatistik kartı (Oynanan Maç, Galibiyet, Kazanma Oranı), misafir rozeti ve "Engelle / Engeli Kaldır" aksiyonları yer alır. E-posta, bakiye gibi özel alanlar sunucudan asla dönülmez.
  - *Sıralama Satırları ve Ok (Chevron):* Geçerli bir `uid` değerine sahip rakiplerin satırının sağ ucuna soluk bir sağ ok (`AppIcons.arrowList`, 14 px) eklenir. Satıra dokunulduğunda `openPublicProfile(context, uid)` çağrılır (`Semantics` butonu: "<takma_ad> profilini aç"). `uid` değeri `null` veya boş olan satırlarda ok çizilmez, dokunma eylemi pasif kalır.
  - *Kendi Satırın ve Senin Sıran Çubuğu:* Kullanıcının kendi satırındaki veya listenin altındaki sabit "Senin sıran" yapışkan çubuğundaki dokunma eylemi `PublicProfileScreen` açmaz; doğrudan kullanıcının kendi Profil ekranına/sekmesine yönlendirir (alt gezinmede `bottomNavIndexProvider` -> 3, harici rota durumunda `ProfileScreen` push).
  - *Kaydırma Konumu ve Önbellek:* Sekme geçişlerinde ve profil dönüşlerinde `IndexedStack` sayesinde sıralama listesi kaydırma konumu bozulmaz ve gereksiz yeniden yükleme yapılmaz. İstemci Veri Katmanı: `publicProfileProvider` 60 sn süre bazlı önbellek tutar; engelleme veya engeli kaldırma işlemi hem hedef kullanıcının profil önbelleğini hem de `blockedUsersProvider`'ı eş zamanlı invalidate eder. Yerel maç geçmişinde `opponentUid` alanı saklanır; bot maçlarında ve eski yerel kayıtlarda null okunur.

**9) Mağaza** – Alt gezinmedeki "Mağaza" sekmesinde açılır. Üstte "Mağaza" başlığı (Fredoka 28/700) ve sağda ana ekrandakiyle aynı jeton hapı (bakiye satın alma sonrası anında güncellenir). Başlığın altında kategori sekmeleri vardır (bkz. 9a); aşağıdaki çerçeve ızgarası **"Çerçeve" sekmesindedir**. Sekmenin içinde "AVATAR ÇERÇEVELERİ" etiketi (`muted`, etiket stili) ve ürün ızgarası: 2 sütun, aralık 12, yan boşluk 20. Her ürün bir **çerçeve kartıdır** (`card` zemin, 2 px `ink` kenarlık, köşe 20): üstte oyuncunun **kendi avatarı** (72, harfiyle) çerçeve takılı halde önizlenir, altında çerçeve adı (Nunito 15/800) ve en altta duruma göre bir alan:
- **Sahip değil, jeton yeter:** fiyat hapı (`coin` simgesi + sayı, Fredoka 16/600). Dokununca satın alma sayfası açılır.
- **Sahip değil, jeton yetmez:** fiyat hapı soluk. Dokununca "Yetersiz jeton" ipucu (SnackBar), sayfa açılmaz.
- **Sahip, kuşanılmamış:** "Kuşan" ikincil butonu (küçük, yükseklik 40).
- **Kuşanılmış:** "Kuşanıldı" etiketi (`primary` yazı, tik ikonu) ve kartın kenarlığı `primary` olur.

**Satın alma sayfası (alttan açılan sayfa):** büyük avatar önizlemesi (104), çerçeve adı, fiyat hapı, "Satın Al" (ana buton) ve "Vazgeç" (ikincil). Başarılı olunca sayfa kapanır, SnackBar ("Çerçeve satın alındı"), kart "Kuşan" durumuna geçer; otomatik kuşanma yoktur. Satın alma sunucuda yapılır, ağ hatasında anlaşılır Türkçe mesaj gösterilir ve jeton düşmez.

**Çerçeve kataloğu [VARSAYIM]:** katalog ve fiyatlar sunucuda tutulur (istemciye mesajla gelir), kodda sabit değildir. Kalıcı temel çerçeve: Klasik (ücretsiz, varsayılan: mevcut 2-3 px `ink` kenarlık). Eski 7 prosedürel çerçeve (`mint`, `sunset`, `ocean`, `gold`, `neon`, `rainbow`, `diamond`) build 11 ile emekliye ayrılmış ve istemciden temizlenmiştir; mevcut kullanıcılara tam jeton iadesi yapılır. Görsel (PNG) çerçeveler (minClientBuild 11): Dişli 100, Zümrüt 150, Bronz Oyma 250, Buz 250, Nazar Boncuğu 300, Gümüş Oyma 400, Altın Yaprak 600, Kiraz Çiçeği 700, Sarmaşık 900. Her çerçeve avatar etrafında yalnızca renk/doku değiştirir; boyut ve okunabilirlik aynı kalır (içerideki harf her zaman `ink`/beyaz kuralına uyar). Çerçeveler yalnızca kozmetiktir, oyun dengesini etkilemez.

**Görsel (PNG) Çerçeve Sistemi ve Boyutlandırma:**
- Katalog eşlemesi: Sarmaşık (`vine`, `innerRatio: 0.678`), Gümüş Oyma (`silver_engraved`, `innerRatio: 0.821`), Bronz Oyma (`bronze_engraved`, `innerRatio: 0.821`), Altın Yaprak (`gold_leaf`, `innerRatio: 0.809`), Zümrüt (`emerald`, `innerRatio: 0.809`), Kiraz Çiçeği (`sakura`, `innerRatio: 0.693`), Buz (`ice`, `innerRatio: 0.725`), Dişli (`gear`, `innerRatio: 0.797`), Nazar Boncuğu (`nazar`, `innerRatio: 0.8`).
- Düzen prensibi: Dış kapsayıcı `SizedBox(D)` olarak kalır (avatarın kapladığı orijinal düzen alanı korunur). Çerçeve `Stack(clipBehavior: Clip.none)` içinde `Positioned(left: (size - dims.frameSize)/2, top: (size - dims.frameSize)/2, width: dims.frameSize, height: dims.frameSize)` ile tam ortalanır ve Stack kısıtlamasına takılmadan çizilir; `IgnorePointer` ve `filterQuality: medium`, `gaplessPlayback: true` kullanılır. Bileşen galerisinde hizalamayı görsel denetlemek için 1 px kırmızı kılavuz çemberi switch'i (`debug_frame_red_ring_switch`) bulunur.
- Küçük alan kuralı ($D \le 48\text{ dp}$, örn. 36 dp liderlik, 44 dp ev): Komşu öğelere taşmayı önlemek için `frameSize = min(D / innerRatio, 1.3 * D)`. Eğer sınırlandıysa (`isClamped`), avatar görsel deliğe sığacak şekilde `avatarSize = frameSize * innerRatio` olarak küçültülür.
- Büyük alan kuralı ($D > 48\text{ dp}$, örn. 72 dp mağaza, 88 dp profil, 92 dp arama, 104 dp detay sayfası): `frameSize = D / innerRatio`, `avatarSize = D`.
- Kart ve modal koruması: `StoreFrameCard` ve `PurchaseBottomSheet` içinde çerçeve boyutu kullanılabilir kart genişliğinin %90'ını aşamaz (`LayoutBuilder` ile denetlenir).
- Hata toleransı: Asset yüklenemezse veya hata durumunda `AvatarFramePainter` klasik çerçeveye geri düşer.
- Sürüm başlığı: İstemci tüm HTTP isteklerine `X-App-Build: <buildNumber>` başlığı ekler (`AppBuildInfo` ile açılışta okunur ve eksikse istek anında tembel/lazy loader ile tekil Future üzerinden kurtarılır). Sunucu sürümü yetersiz istemcilere yeni çerçeveleri gizler; satın almada 400 `unsupported_client_version` dönerse kullanıcıya "Bu çerçeveyi almak için uygulamayı güncelleyin" mesajı gösterilir.

**Çerçevenin göründüğü yerler:** kendi avatarın (ana ekran, profil, maç kartı), maçtaki rakibin avatarı, liderlik tablosu satırı, maç detayı. Rakip kendi kuşandığı çerçeveyle görünür. Bot rakiplerde çerçeve, gerçek oyuncu dağılımına benzer şekilde (çoğunlukla Klasik, ara sıra diğerleri) rastgele atanır; böylece bot ayrıt edilemez ([KARAR] bot etiketlenmez).

**9a) Mağaza sekmeleri ve enerji [VARSAYIM]** – Mağaza başlığının altında tüm içerik genişliğini kaplayan tek bir **segmentli kontrol** (`StoreSegmentedControl`) bulunur: **Jeton · Enerji · Çerçeve**. Dış çerçeve: `card` (beyaz) zemin, 2 px `ink` kenarlık, köşe 20 px (`AppDimens.radiusListCard`), kenarları altındaki ürün kartlarının sol-sağ kenarlarıyla tam hizalıdır (20 dp yan boşluk). İçinde eşit genişlikte bölümler yer alır (dokunma alanı en az 48 dp yükseklik). Seçili bölüm: `primary` dolgu, beyaz kalın yazı (Nunito 14/800), iç yuvarlatılmış köşeler (16 px eşmerkezli yarıçap, `AppDimens.radiusNavPill`, 2 px iç boşluk). Seçili olmayan bölümler: şeffaf zemin, `ink` renkli yazı. Bölümler arasında ayırıcı bulunmaz, seçim geçişi 180 ms `easeInOutCubic` animasyonuyla kayarak gerçekleşir. Enerji kapalıyken Enerji bölümü gizlenir ve kontrol 2 eşit genişlikte bölümle (%50-%50) çalışır; 3 bölüm varken 3'ü de eşit genişliktedir (%33.3). Dar ekranda (320 dp) ve büyük yazı ölçeğinde (1.5) metinler `FittedBox(scaleDown)` ile taşmasız sığar. Seçili sekme oturum içinde hatırlanır, mağaza açılışında varsayılan sekme "Çerçeve"dir. Her sekmenin içeriği ayrı kaydırılır, segmentli kontrol sabit kalır.
- **Jeton sekmesi (şimdilik "Yakında"):** Gerçek parayla jeton satışı ayrı bir aşamadır (Play faturalandırma). Bu sekmede tek bir bilgi kartı bulunur: jeton simgesi, "Jeton paketleri çok yakında" başlığı (Fredoka 20/700) ve kısa açıklama. Satın alma düğmesi ya da sahte fiyat gösterilmez.
- **Enerji sekmesi:** Yalnızca sunucudaki enerji sistemi açıkken görünür; kapalıyken sekme hiç gösterilmez. Üstte büyük **enerji kartı**: yıldırım simgeli enerji hücreleri (en fazla 5; dolu hücre `coin` zemin, boş hücre `mint` kenarlık + `card` zemin), altında "3 / 5" (Fredoka 28/700); eksik enerjide canlı "Sonraki enerji: mm:ss" geri sayımı (Nunito 14/700, `muted`), tam enerjide (5/5) ise yalnızca "Tüm enerjin doldu" (Nunito 14/800, `primary`) durum başlığı yer alır (sabit "Her 20 dakikada 1 enerji yenilenir" açıklama satırı hiçbir durumda gösterilmez). Altında jetonla enerji paketi kartları (bkz. 9b). Enerji doluysa paket düğmeleri pasif olur ve "Enerjin dolu" yazar.
- **Çerçeve sekmesi:** Yukarıdaki 9) Mağaza ızgarası.

**9b) Enerji kuralları ve ekranları [VARSAYIM]** – Enerji yalnızca **gerçek rakiple oynanan online hızlı maçı** sınırlar. Bot maçı ve arkadaş düellosu enerji harcamaz (zaten jeton vermezler). Değerler sunucuda ortam değişkenidir, kodda sabit değildir.
- En fazla **5** enerji; her gerçek online maç başladığında (eşleşme olduğunda) **1** enerji düşer. Eşleşme bulunamayıp bota geçilirse enerji düşmez. Maç başlar başlamaz istemcide enerji hapı ve enerji sekmesi güncellenir (sunucu güncel enerjiyi eşleşme mesajıyla bildirir). Enerji **20 dakikada 1** yenilenir (en fazla 5'e kadar, çevrimdışıyken de ilerler).
- Jetonla enerji paketleri: **1 enerji = 20 jeton**, **5 enerji (tam doldur) = 80 jeton**. Paket kartı: yıldırım ikonu, "+1 Enerji" / "Tam Doldur", fiyat hapı (`coin`). Bakiye yetmezse hap soluk ve dokununca "Yetersiz jeton" ipucu.
- **Ana ekran:** Enerji açıkken ayrı bir kutu yerine jeton rozetinin (`CoinPill`) içinde, ince dikey `mint` ayırıcının sağında enerji bölümü (yıldırım ikonu + "3") olarak tek birleşik kapsülde yer alır. Dokununca mağazanın "Enerji" sekmesi (`StoreTab.energy`) açılır. Enerji kapalıyken bu bölüm gösterilmez, rozet yalnızca jetonu içerir. Bu sayede üst barda hem yer tasarrufu sağlanır hem de oyuncunun takma adına daha geniş bir alan kalır.
- **Enerjin bitti sayfası:** Enerji 0 iken "Hızlı Maç"a basılırsa alttan sayfa açılır: başlık "Enerjin bitti" (Fredoka 24/700), dolgusuz şeffaf kart içinde "Sonraki enerji: mm:ss" geri sayımı, ödüllü reklam butonu, "1 Enerji · 20" (ana) ve "Vazgeç" (metin butonu). Jetonla alım yapılırsa sayfa kapanır ve eşleşme aranmaya devam eder.
- **Eşleşme bekleme ekranı:** Enerji açıkken aramaya girerken enerji düşmez, yalnızca maç gerçekten başlayınca düşer (bu yüzden kullanıcıya "enerji harcanacak" uyarısı gösterilmez).
- **Rakip terk ederse veya maç iptal edilirse:** Maçı terk eden (maçtan çıkan ya da bağlantısı kopup 30 saniyelik süre içinde dönmeyen, yani kopma yenilgisi alan) oyuncu enerjisini kaybeder; maçta kalan oyuncuya **1 enerji iade edilir**. Eşleşme sonrası rakip hiç bağlanmazsa (`opponent_absent`) ya da maç sırasında her iki oyuncunun da bağlantısı kopup süreleri dolarsa (`both_disconnected`) maç iptal (`voided`) edilir ve **harcama yapmış her iki oyuncuya da enerjileri iade edilir**. Normal süre aşımı (cevap vermeme) terk sayılmaz, o durumda iade yoktur. Oyuncu kendi bağlantısını kaybedip süre içinde dönerse enerjisi düşmüş kalır, maç normal devam eder.
- **Özellik anahtarı:** Enerji sistemi sunucuda `ENERGY_ENABLED` anahtarıyla açılıp kapanır. Varsayılan **kapalı**. Kapalıyken enerji hapı, Enerji sekmesi ve "Enerjin bitti" akışı görünmez, tüm maçlar sınırsızdır.

**9c) Reklam Alanları ve Ödüllü Reklam Butonları (AdMob)** – `AdConfig.isAdsEnabled` kapalıyken veya `profile.adRewards.enabled` `false` iken hiçbir reklam alanı çizilmez.
- **Paylaşımlı Adaptive Banner (`AdBannerSlot`):** `MainShell` `bottomNavigationBar` içinde `AppBottomNavBar` hemen üstünde yer alır (`AdConfig.bannerTabIndices`: Ana Sayfa, Sıralama, Mağaza, Profil). Yanlışlıkla tıklamayı önlemek için banner ile gezinme çubuğu arasında `10 px` (`AppDimens.space10`) dikey boşluk bulunur. Çevrimdışıysa, yüklenmediyse veya kapalıysa `SizedBox.shrink()` ile gizlenir. Ayarlar ekranı, eşleşme bekleme, dostluk maçı davet ve maç sonu ekranlarında banner bulunmaz.
- **Maç İçi Sabit Banner (`MatchScreen`):** Yalnızca oyun (soru-cevap) ekranında `AnswerInputBar` hemen üstünde, `12 px` (`AdConfig.inMatchBannerBottomGap`) güvenlik boşluğuyla sabit `AdSize.banner` (`320x50`) boyutunda yer alır. `MainShell` banner önbelleğinden tamamen bağımsız ayrı bir `BannerAd` olarak eşleşme/hazırlık (`MatchmakingScreen` / `FriendRevealScreen`) sırasında ön yüklenir. Maç başlarken hazırsa ve ekran yüksekliği `AdConfig.inMatchBannerMinScreenHeight` (`760 dp`) eşiğinin üzerindeyse maç boyunca gösterilir; hazır değilse veya ekran düşük yükseklikliyse maç boyunca hiç yer açılmaz (sonradan yüklense de düzen kaymaz). Maç bitince (`dispose`) serbest bırakılır.
- **Ödüllü Reklam Butonları (`RewardedAdActionButton`):** `EnergyDepletedBottomSheet` (+1 Enerji), Mağaza > Enerji sekmesi (`EnergyTabView`, +1 Enerji — yalnızca `current < max` iken sekmenin en üstünde, enerji kartının hemen üstünde gösterilir; enerji doluysa buton gizlenir, `409 energy_full` dönüşünde hata göstermeden gizlenir) ve `CoinsTabView` (+15 Jeton, jeton paketleri kartının üstünde) içinde ayrı kart/kutu olmadan tek, yatayda ortalı kompakt sarı (`AppColors.coin`) buton olarak yer alır; `ad_watch.svg` ikonu kullanılır, sayaç rozeti gösterilmez. Cooldown süresi `AdRewardController` içindeki tek mutlak `cooldownEndLocalMs` kaynağından okunur; sekmeler arası geçişte sıfırlanmaz. Limit dolduğunda soluk görünümle dokunulabilir kalır ve dokununca kısa bilgilendirme `SnackBar` mesajı gösterir.
  - **Durumlar:** *Hazır* (`mint` dolgu, `ink` kenarlık, etkin), *Yükleniyor* (döner gösterge + "Reklam yükleniyor..."), *Hak bitti* (pasif, "Yarın tekrar"), *Bekleme süresi* (pasif, canlı "Bekle: XX sn" geri sayımı), *Çevrimdışı* (pasif), *Hazır değil* (dokununca kısa bilgi snackbar'ı ve ön yükleme tetiklemesi).

**10) Ayarlar Ekranı** – Ana ekrandaki ayarlar ikon butonuyla tam ekran rota (`SettingsScreen`) olarak açılır. Geri tuşuyla ana ekrana dönülür. Zemin `surface`, kartlar `card` zemin + 2 px `mint` kenarlık + `borderRadiusListCard` (16 px).
- **Yasal ve Bilgilendirme:**
  - *Gizlilik Politikası:* Tıklandığında tarayıcıda harici bağlantı olarak açılır (`AppConfig.privacyPolicyUrl`). Ağ yoksa `ensureNetworkConnected` SnackBar gösterir; bağlantı açılamazsa kullanıcıya hata uyarısı verilir.
  - *Üçüncü Taraf Lisansları:* Flutter'ın `showLicensePage` fonksiyonunu açar. Fredoka ve Nunito fontlarının SIL OFL 1.1 lisansları `LicenseRegistry` üzerinden sayfaya dahil edilmiştir.
- **Destek:**
  - *İletişim ve Destek:* E-posta istemcisini (`AppConfig.supportEmail`) açar. Ağ kontrolü uygulanır.
- **Geliştirici Grubu:** Yalnızca `kDebugMode` derlemelerinde görünür; "Bileşen Galerisi" (`ComponentGallery`) sayfasına yönlendirir. Release sürümlerde bu satır widget ağacına hiç dahil edilmez.
- **Alt Bilgi:** En altta ortalı sürüm ve derleme numarası ("KelimeVS v{version} ({build})", Nunito 12/700 `muted`). Hemen altında "© 2026 RieStudio" telif satırı yer alır; açık zemin üzerinde "RieStudio" metni yerine 15 dp yüksekliğinde `Image.asset` (`riestudio_logo_black_trimmed.png`, geniş saydam boşlukları kırpılmış okunabilir siyah logo) dikey ortalı gösterilir (`semanticLabel: "RieStudio"`, dosya bulunamazsa metin fallback).
- **Platform Notları:** Android 11+ paket görünürlüğü için `AndroidManifest.xml` içinde `https` ve `mailto` için `<queries>` tanımlıdır. (iOS tarafında `Info.plist` içinde `LSApplicationQueriesSchemes` listesine `https` ve `mailto` eklenmelidir).

## 8. Hareket (animasyon)

- Süreler kısa: dokunma geri bildirimi 80–100 ms, geçişler 200–250 ms, sonuç ekranı girişi 300–400 ms.
- Süre dolgusu sunucu zamanına göre **ilerler** (telefon saati değil); küçük sapmalar yumuşakça düzeltilir.
- Doğru cevap: balon aşağıdan yukarı kayarak girer (200 ms). Yanlış cevap: giriş alanı hafifçe sallanır (250 ms) ve kenarlık kısa süre `danger` olur. Yanlış ya da tekrar eden cevap turu kaybettirmez: süre akmaya devam eder, giriş alanı temizlenir ve odak korunur (klavye kapanmaz). "Çok yakın!" ipucu kısa bir geri bildirim olarak giriş alanının üstünde gösterilir (tasarımı maç ekranı adımında yapılacak).
- Hareket azaltma ayarı açıksa animasyonlar sadeleşir (kaydırma/sallanma yok, sadece geçiş).
- Ses ve titreşim: **[AÇIK]** henüz karar yok.

## 9. Metin ve dil

- Arayüz dili Türkçe. Tüm metinler tek bir dosyada toplanır (sonradan çeviri/yerelleştirme kolaylığı için); widget içinde sabit metin bırakılmaz.
- Ton: kısa, samimi, "sen" hitabı. Ünlem sadece kutlamada ("Kazandın!").

## 10. Erişilebilirlik

- Metin kontrastı en az 4.5:1 (büyük metin 3:1). Mevcut palet bunu sağlar; yeni renk eklenirse kontrol edilir.
- Sonuç, ikon ve renkle birlikte metinle de verilir.
- İkon butonlara anlamlı etiket (örn. "Maçtan çık", "Gönder").
- Sistem yazı boyutu büyütülünce düzen taşmamalı; sabit yükseklikli metin kutusu yok (sabit yükseklik sadece butonlarda).

## 11. Antigravity'ye kodlatma kuralları

1. **Her seferinde tek ekran.** Önce tema dosyası (renkler, yazı stilleri, ölçüler), sonra ortak bileşenler, sonra ekranlar.
2. Renk, boyut ve yazı stilleri yalnızca tema dosyasından gelir. Elle renk kodu yazma.
3. Her ekran bittiğinde `docs/design/` içindeki ilgili ekran görüntüsüyle yan yana karşılaştırılır; fark varsa düzeltilir.
4. Rehberde olmayan bileşen, renk veya özellik **eklenmez**. Gerekirse önce bu dosyaya eklenmesi istenir.
5. Süre, sıra ve cevap doğrulaması arayüzde yapılmaz; arayüz sunucudan gelen durumu çizer (`GDD.md` bölüm 3–5).
6. Yeni paket eklenirken iOS desteği kontrol edilir.
7. Her adım Git'e kısa, İngilizce, Conventional Commits biçiminde kaydedilir (örn. `feat(app): add match screen layout`).

## 12. Açık noktalar

1. Ses, titreşim ve oyun içi efektler
2. Koyu tema (v1'de yok, sonradan gerekirse jetonlar karşılıklarıyla eklenir)
3. Kayıp varyantları (tur sonu, maç sonucu) ve eşleşme sonrası geçiş ekranı
4. Giriş ve ayarlar ekranları (sıralama, profil ve mağaza tasarlandı)
5. Kalan süre uyarısı eşiği (5 sn) ve renk geçişi
