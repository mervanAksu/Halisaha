# Van Pilotu — Kılavuz

Kararlar: ADR-9 (kaporasız mod), ADR-13 (Pro paketi), ADR-14 (Van pilotu). Bu dosya ekibin pilotu nasıl yürüteceğini anlatır.

## Ekip ve iş bölümü
| Kim | Ne yapar |
|---|---|
| Saha ekibi (2 kişi, Van) | İşletmeleri ziyaret eder, tanıtım sayfasını gösterir, işletmecinin e-postasını alır, ilk kurulumda yanında olur, haftalık geri bildirim toplar |
| Geliştirici | Hesap açar, tesisi onaylar, Pro'yu açar, geri bildirime göre düzeltme yapar, sayıları izler |

Tanıtım sayfası (telefondan gösterilir): `https://mervanaksu.github.io/Halisaha/isletme/`
Canlı demo (telefondan, giriş için herhangi bir e-posta/şifre): işletmeci paneli `https://mervanaksu.github.io/Halisaha/?mode=owner` → alttaki **İşletme** sekmesi (Pro: sabit rezervasyon, müşteriler/kara liste, rapor); oyuncu uygulaması `…/Halisaha/?mode=player`. Demo veriler örnektir, sayfa yenilenince sıfırlanır.
Kaynak: `site/isletme/index.html`. Yayından önce `[AD SOYAD]`, `[TELEFON]`, `[WHATSAPP]` doldurulur.

## Yayın öncesi (geliştirici, bir kez)
1. Canlı Supabase projesi (Frankfurt), `supabase db push`, Edge Function'lar (`docs/RELEASE.md` B.2).
2. **SMS sağlayıcısı** bağlanır (telefonla giriş bunsuz çalışmaz). Yalnızca `+90`, hız limitleri açık. Captcha **kapalı** (mobil henüz göndermiyor, `security/BASELINE.md` S-05).
3. Kendi hesabına `admin` rolü (tek seferlik SQL: `update profiles set role = 'admin' where email = '…'`) ve TOTP.
4. Panel yayına alınır (ör. Vercel; `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`).
5. GitHub secrets `PROD_SUPABASE_URL`, `PROD_SUPABASE_ANON_KEY`; Variables `SUPPORT_PHONE`, `SUPPORT_WHATSAPP`, `SUPPORT_EMAIL`, `OWNER_PANEL_URL`. Web preview iş akışı oyuncu uygulamasını `…/Halisaha/app/` adresine yayınlar; Release build Android APK'sını üretir.
6. Yasal sayfalardaki köşeli parantezler doldurulur (`site/legal/`).

## Bir işletmeyi sisteme alma
1. Saha ekibi işletmecinin e-postasını alır.
2. Geliştirici: Supabase → Authentication → Add user (e-posta + geçici şifre, auto confirm). Panel → **İşletmeci Ekle** → e-posta → yetki ver.
3. İşletmeci (saha ekibiyle birlikte) panele veya mobilde "Sahamı yöneteceğim"e girer: tesis, sahalar, ücretler, **kapora 0**, çalışma saatleri, fotoğraflar.
4. Sabit takımlar **Sabit Rezervasyonlar** ekranından, bilinen telefon rezervasyonları takvimden girilir. Bu adım önemli: girilmezse uygulama o saatleri boş gösterir.
5. Geliştirici: **Saha Onayları** → Onayla → **90 gün Pro (pilot)**.
6. İşletmeci Güvenlik sayfasından iki adımlı doğrulamayı açar.
7. İşletmeciye oyuncu linki verilir; kendi müşteri grubuna paylaşır.

## Haftalık geri bildirim
Tek kanal (WhatsApp grubu veya paylaşılan tablo). Her kayıt:
```
Ne oldu / ne istendi:
Hangi saha:
Kaç işletme aynı şeyi söylüyor:
Ekran görüntüsü:
Aciliyet: hata / istek / fikir
```
Haftada bir 30 dakikalık görüşme. Kural: tek işletmenin isteği özellik olmaz; 2–3 sahanın ortak sorunu öne alınır; hatalar her zaman önce.

## Ziyaretlerde sorulacaklar (fiyat ve öncelik için)
- Sabit takımlarını nasıl takip ediyorsun? Kaç tane var?
- Ayda kaç takım haber vermeden gelmiyor?
- Rezervasyonların yüzde kaçı telefonla, kaçı WhatsApp'la geliyor?
- Hangi gün/saatler boş kalıyor?
- Bu araçlar için ayda ne öderdin? (Ölçü: ayda bir gelmeyen takımı önlese kendini çıkarır; Van'daki bir saatlik ücretin altında kalsın.)

Vergi, şirket, fatura gibi sorulara saha ekibi tavsiye vermez; işletmeciyi kendi mali müşavirine yönlendirir.

## Ölçülecekler (2–3 ay)
| Ölçüt | Nereden | Devam eşiği (öneri) |
|---|---|---|
| Paneli düzenli kullanan saha | Rezervasyon ekleme tarihleri | ≥ 5 saha, haftada en az birkaç kayıt |
| Oyuncu rezervasyonu | `bookings.source = 'app'` | Haftalık artış, tekrar eden oyuncular |
| Sabit rezervasyon kullanımı | `booking_series` | Sahaların çoğu kullanıyor |
| Gelmeme oranı | Raporlar | Takip ediliyor |
| Ödeme isteği | Ziyaret notları | Birkaç işletme "buna para veririm" / "kapora şart" diyor |

Eşik tutarsa: şirket kurulur, abonelik tahsilatı ve PayTR kaporası açılır. **Kapora açılmadan önce** `paytr-create-payment` içindeki pazaryeri split alanları (`VERIFY(paytr)`) uygulanmalıdır; şu an gönderilmiyor (red-team RT-2). Tutmazsa proje portföy olarak kalır.
