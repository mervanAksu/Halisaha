# Changelog

Format: [Keep a Changelog](https://keepachangelog.com/tr/1.1.0/). Sürümleme: SemVer.

## [Unreleased]
### Added (2026-12-19, tesis fotoğrafları)
- **Fotoğraf etiketleri:** her tesis fotoğrafına ne gösterdiği seçilir (Dış görünüm, Saha, Soyunma odası, Duş, Kafeterya, Otopark, Diğer). Oyuncu galeride etiketi görür. `venues.photo_labels` (migration 20261219090000), test 80.
- **Mobil işletmeci paneli → Sahalarım → Tesis fotoğrafları:** galeriden seçme veya fotoğraf çekme, etiketleme, kapak yapma, sıralama, silme. Yüklemeden önce boyut küçültülür (en fazla 1600 px), tür dosyanın içeriğinden doğrulanır (JPG/PNG/WebP, ≤ 5 MB, ≤ 10 fotoğraf). Web panelinde etiket seçimi ve sıralama eklendi.
- **Demo görselleri:** her demo tesis olanaklarına göre dış görünüm, saha, soyunma odası, duş ve kafeterya görselleri gösteriyor. Görseller çizim (stok fotoğraf değil, lisans sorunu yok), `tool/demo_art/draw_venue_photos.py` ile üretilir, toplam ~80 KB WebP. Demoda işletmecinin eklediği fotoğraflar oyuncu tarafında hemen görünür.

### Added (2026-12-13, mobil İşletme sekmesi)
- Mobil işletmeci paneline **İşletme** sekmesi: paket kartı (Pro/Ücretsiz), **Sabit rezervasyonlar** (liste, yeni seri formu, seriyi durdur), **Müşteriler ve kara liste**, **Doluluk ve ciro raporu** (son 7 / 30 gün, önümüzdeki 14 gün). Web panelindeki Pro ekranlarıyla aynı RPC'leri kullanır. Pro olmayan işletmede araçlar kilitli görünür ve paketi anlatır.
- Demo: Mavi Çim 90 günlük Pro'da; 30 günlük gerçekçi geçmiş, iki sabit seri, gelmeme alışkanlığı olan iki müşteri. Tanıtım sayfasında işletmeci demosuna doğrudan link (`?mode=owner`).
- Rezervasyon listesinde sabit rezervasyonlar "Sabit" etiketiyle görünür; alt sekme "Rezervasyon" yerine "Maçlar" (beş sekme dar ekrana sığsın diye).

### Fixed (2026-12-13)
- **Mobil uygulama rezervasyonları `select('*')` ile okuyordu**; komisyon kolonu istemciye kapalı olduğu için (F-06) gerçek veritabanında bu istek "permission denied" ile reddediliyordu: oyuncunun Maçlarım ekranı ve mobil işletmeci paneli canlıda açılmazdı. Açık kolon listesi (`bookingColumns`) ve test eklendi.

### Added (2026-12-13, ADR-13 / ADR-14 — Van pilotu)
- **İşletme Pro paketi** (aylık abonelik için): Ücretsiz paket (listelenme, online rezervasyon, takvim, telefon rezervasyonu, saat kapatma, geldi/gelmedi) değişmedi. Pro'da: **sabit rezervasyonlar** (her hafta aynı saatteki takım, 26 haftaya kadar; dolu haftalar atlanır), **müşteri listesi** (maç, geldi, gelmedi, iptal), **kara liste** (o sahada online rezervasyon kapanır), **doluluk ve tahmini ciro raporu**. Panelde Paketim, Sabit Rezervasyonlar, Müşteriler, Raporlar ekranları.
- Admin: tesise "90 gün Pro", tarihe kadar Pro veya Ücretsiz (denetim kaydına yazılır); **İşletmeci Ekle** ekranı (e-postayla işletmeci yetkisi, SQL gerekmez).
- İşletmeci tanıtım sayfası `site/isletme/` (GitHub Pages `/isletme/`), pilot kılavuzu `docs/PILOT_VAN.md`.
- Üretim Supabase secrets'ı varsa gerçek oyuncu uygulamasının web sürümü `/Halisaha/app/` adresine yayınlanır (kaporasız pilot için mağazasız erişim).

### Changed
- **Kaporasız tesis PayTR anahtarı olmadan yayına alınabiliyor** (önceden imkânsızdı ve kaporasız pilotu engelliyordu). Kapora için anahtar hâlâ zorunlu: anahtarsız yayındaki tesiste kapora girilemez (F-03 korunur).
- Uygulamadaki yasal linkler `site/legal/` dosyalarına gidiyor ve `LEGAL_BASE_URL` verilmezse GitHub Pages adresine düşüyor (önceden `privacy`, `terms` gibi var olmayan sayfalara gidiyordu ve sürüm derlemesinde boştu). Release build destek iletişim bilgilerini repo Variables'tan alıyor.
- Panelde kapora alanı açıklaması kaporasız moda göre güncellendi.

### Security (2026-12-13)
- Yeni RPC'ler allow-list'te, deny-by-default; owner yetkileri MFA kuralına bağlı. Saldırı paketi 152 senaryo (A108–A113 yeni), açık 0. Test 70 eklendi.
- Mobil uygulama henüz captcha göndermediği için pilotta Supabase captcha kapalı kalmalı (BASELINE S-05 notu).

### Security (2026-11-22, S-18)
- İşletmeci MFA'sı artık sunucuda zorunlu: doğrulanmış TOTP faktörü olan owner, aal1 oturumla hiçbir owner hakkına ulaşamaz (`owner_mfa_satisfied()`, migration 20261122100000, test 60, saldırılar A107–A107j; toplam 131 engellendi, 0 açık).
- Mobil işletmeci girişine iki adımlı doğrulama (TOTP) adımı eklendi.

### Changed (2026-11-22, ADR-12)
- **Açılışta rol seçimi:** "Maç yapacağım" / "Sahamı yöneteceğim". Oyuncu telefon OTP ile, işletmeci web paneliyle aynı e-posta + şifreyle girer; her mod yalnızca kendi ekranlarını görür. Seçim cihazda saklanır.
- İşletmeci olmayan hesap için "Bu hesap bir işletmeci hesabı değil" ekranı ve başvuru iletişimi. İşletmeci Hesap menüsü: web paneli, oyuncu uygulamasına geçiş, çıkış.
- Profilim'deki demo "İşletmeci modu" anahtarı kaldırıldı; yerine en altta "İşletmeci girişi". Yönlendirme kuralları test edilebilir saf bir fonksiyona taşındı.

### Added (2026-11-22, ADR-11)
- **Konum filtresi:** ana sayfada önce il, sonra o ilin bir veya birden çok ilçesi seçilerek sahalar listeleniyor. Yalnızca sahası olan il/ilçeler ve saha sayıları gösteriliyor; seçim cihazda hatırlanıyor.
- 81 il / 973 ilçe referans tablosu (`tr_provinces`, `tr_districts`); tesislerin il/ilçesi bu listeye yabancı anahtarla bağlı. Yeni RPC `list_venue_locations`; `list_venues` artık `p_city` + `p_districts[]` alıyor.
- İşletme paneli tesis formunda bağlı İl → İlçe açılır listeleri; panel listelerinde "İlçe, İl".
- Demoya İzmir/Bornova ve Aydın/Efeler'de birer örnek saha. Saldırı paketi 121 senaryo (A103–A106 yeni).

### Changed (2026-11-21, ADR-10)
- Yeni tasarım dili **"Skorbord"**: mürekkep siyahı + kâğıt zemin, tek neon vurgu (voltaj `#D4FF3A`), başlık ve sayılarda Barlow Condensed. Seçili saat voltaj dolguyla, ortadaki "Keşfet" butonu voltaj topla gösteriliyor. Koyu mod aynı dilde.
- Yeni uygulama ikonu (eğik "R" + voltaj noktası), açılış ekranı ve Play tanıtım görseli. Web paneli ve yasal sayfalar aynı renklere geçti; panelde "Halısaha" adı "RÖVANŞ" oldu.
- Kontrast testleri yeni tokenlara güncellendi.

### Added (2026-11-21)
- Marka **Rövanş** (`com.rovans.app`): özgün ikon, açılış ekranı, Play tanıtım görseli; açık "Temiz Çim" + koyu "Gece Maçı" teması, erişilebilirlik kontrast testleri.
- Uygulama içi **işletmeci paneli** (Bugün takvimi, telefon rezervasyonu / saat kapatma, rezervasyonlar, sahalar, çalışma saatleri) + web demosunda denenebilir işletmeci modu.
- Android/iOS iskeleti, imza kancası, kod karartmalı sürüm derlemesi (APK/AAB → GitHub Releases, iOS imzasız derleme), mağaza ekran görüntüsü üretimi, yasal ve destek sayfaları, `store/LISTING.md`, `docs/RELEASE.md`.
- Panelde MFA (TOTP), IBAN doğrulama, denetim kaydı ekranı; isteğe bağlı Turnstile captcha.
- Güvenlik CI'ı: CodeQL, gitleaks, bağımlılık denetimi, Dependabot, 114 saldırılık kırmızı takım paketi.

### Security (2026-11-21, kırmızı takım)
- 10 kanıtlanmış (F-01…F-10) ve 17+5 statik (S-01…S-17, M-01…M-05) bulgu kapatıldı; ayrıntı `security/FINDINGS.md`. Öne çıkanlar: başarısız→başarılı ödeme bildirimi yutulmuyor, iptal süresi rezervasyona sabit, PayTR anahtarı olmayan saha yayına alınamıyor, PayTR test modu açıkça seçilmeli, panel Next.js RCE yaması, admin için MFA zorunlu.

### Security
- **Kritik:** Supabase'in varsayılan fonksiyon yetkileri, iç fonksiyonları (`confirm_payment`, `prepare_account_deletion`, `mark_refunded` …) anon ve authenticated rollerine açıyordu. Müşteri ödeme yapmadan rezervasyonunu onaylatabilirdi. Tüm fonksiyonlar deny-by-default yapıldı, allow-list ve test (30a) eklendi. Test ortamı artık Supabase varsayılanlarını taklit ediyor.
- Geç gelen ödeme başlamış maçı onaylamıyor, iade ediliyor. İade işi çift iadeye karşı atomik talep ediyor, tutar tahsilatla sınırlı.
- Tutma istismarına karşı kullanıcı başına kilit, saatlik kota ve aktif rezervasyon sınırı eklendi (kaporasız sahalar dahil). Ödeme denemesi rezervasyon başına en fazla 5.
- KVKK: işletmeler müşteri profil satırlarını göremiyor. Yalnızca ad ve telefon `owner_customer_contacts` ile alınıyor. Silinen kullanıcı kimliği `cancelled_by` alanından da temizleniyor.
- Fotoğraf bucket'ı yalnızca 5 MB'a kadar JPEG, PNG ve WebP kabul ediyor. Panelde oturum kapatma POST ile yapılıyor.

### Fixed
- CI: GitHub Actions'ta dört iş de yeşil (SQL testleri, Flutter analyze ve 39 test, panel typecheck ve lint, gizli bilgi taraması). Panelde `@supabase/ssr` 0.12'ye yükseltildi (supabase-js 2.119 tipleriyle uyum).
- Müsaitlik ekranı 15 dakika içinde başlayan slotları artık 'geçmiş' gösteriyor (hold kuralıyla tutarlı).
- Mobil ödeme sonucu, gecikmiş ödemede yanlışlıkla 'başarısız' demiyor; başarısız ödemede 2 dk beklemiyor.
- Gece yarısını aşan sahalarda 00:00–06:00 arası slotlar mobilde ('Dün gece') ve panelde ('Bugün') erişilebilir.
- İşletme başlamış maçı iptal edip iade tetikleyemiyor.
- `venues` tablosundaki komisyon oranı ve PayTR alt üye işyeri anahtarı anonim okumaya kapatıldı (kolon bazlı yetki + `admin_list_venues` RPC).

### Added
- Demo modu (`--dart-define=DEMO_MODE=true`): backend olmadan örnek sahalar ve sahte ödemeyle çalışan uygulama. GitHub Pages web önizlemesi (`.github/workflows/web-preview.yml`).
- Flutter müşteri uygulaması: OTP girişi, saha listesi/detay, slot seçimi, kapora ödemesi (PayTR WebView), maçlarım, favoriler, destek, profil, hesap silme.
- İşletme/admin web paneli: takvim, manuel rezervasyon ve saat kapatma, tesis/saha yönetimi, ödeme bilgileri, saha onayı, iade listesi.
- Çok ajanlı geliştirme altyapısı: MASTER_PROMPT, CLAUDE.md, AGENTS.md, 7 alt ajan, 5 skill.
- Ürün dokümanları: PRD, veri modeli, API sözleşmesi, tasarım dili, ADR kayıtları.
- Supabase şeması: sahalar, saha alanları, çalışma saatleri (gece yarısını aşabilir), rezervasyonlar, ödemeler, favoriler.
- Çift rezervasyonu DB seviyesinde engelleyen exclusion constraint; 10 dk ödeme tutma; kullanıcı başına 2 tutma sınırı.
- RLS politikaları ve RPC'ler: müsaitlik, tutma, iptal (iade penceresi), işletme manuel rezervasyon/kapatma, admin onayı.
- Supabase CLI gerektirmeyen SQL test koşucusu ve 17 senaryoluk rezervasyon/ödeme/hesap silme testi.
- PayTR Edge Function'ları: ödeme başlatma (iFrame token), hash doğrulamalı idempotent callback, iade işi.
- Uygulama içi hesap silme (gelecek rezervasyonlar iptal, mali kayıt anonimleştirilir).
