# Mimari Karar Kayıtları (ADR)

Format: bağlam → karar → sonuç. Yeni karar en alta eklenir. Eski kararlar silinmez; gerekirse "yerini aldı: ADR-N" notu düşülür.

## ADR-1 · Flutter + Supabase (2026-11-20)
Bağlam: Tek geliştirici, iOS + Android, ilişkisel ve çakışmaya duyarlı rezervasyon verisi.
Karar: Mobil için Flutter, backend için Supabase (Postgres + RLS + Edge Functions).
Sonuç: Çift rezervasyon DB kısıtıyla çözülür. Tek kod tabanı kullanılır. Firebase'e göre SQL raporlaması kolaydır. Vendor bağımlılığı düşüktür (Postgres taşınabilir).

## ADR-2 · İşletme paneli Next.js (2026-11-20)
Karar: Panel ayrı bir Next.js uygulaması olur. Flutter web kullanılmaz.
Sonuç: Takvim ve tablo ağırlıklı masaüstü arayüz için web ekosistemi daha olgun. Edge Functions ile aynı dil (TypeScript) kullanılır.

## ADR-3 · Pazaryeri modeli, PayTR (2026-11-20)
Bağlam: Platformun müşteri parasını tutması 6493 sayılı Kanun kapsamında ödeme kuruluşu lisansı gerektirebilir.
Karar: Kapora PayTR Pazaryeri (alt üye işyeri) ile tahsil edilir. Platform komisyonu PayTR tarafından ayrılır, kalan tutar işletmeye aktarılır.
Sonuç: Alt üye işyeri kaydı ve transfer API ayrıntıları PayTR sözleşmesinden sonra doğrulanır (`VERIFY(paytr)` işaretleri). Komisyon kapora üzerinden alınır.

## ADR-4 · Komisyon yalnızca kapora üzerinden (2026-11-20)
Karar: Kalan ücret sahada nakit veya POS ile ödenir. Platform yalnızca kaporadan `commission_bps` keser.
Sonuç: İşletmeye "sana ek iş yükü yok, sadece kapora online" mesajı verilir. Gelir modeli kapora tutarına bağlıdır, bu nedenle ileride abonelik eklenebilir.

## ADR-5 · Rezervasyon tutma süresi 10 dakika, kullanıcı başına en fazla 2 tutma (2026-11-20)
Karar: Ödeme için 10 dk süre verilir. Kötüye kullanıma (saatleri ödemeden kilitleme) karşı aynı anda en fazla 2 bekleyen tutma olabilir.

## ADR-6 · Müşteri girişi telefon OTP, işletme girişi e-posta (2026-11-20)
Karar: Müşteriler telefon numarasıyla girer (sahaların zaten telefonla iletişim kurduğu bir kitle). İşletme panelinde e-posta ve şifre kullanılır.
Sonuç: SMS maliyeti oluşur ve SMS pumping riski vardır. Supabase Auth rate limit ve captcha (hCaptcha/Turnstile) açılmalıdır.

## ADR-7 · Flutter 3.47 `material_ui` geçişi ertelendi (2026-11-20)
Bağlam: CI'daki Flutter 3.47, `package:flutter/material.dart` importunu kullanımdan kaldırılmış (deprecated) olarak işaretliyor. Yerine `package:material_ui` geliyor.
Karar: v1'de `material.dart` ile devam ediliyor ve `flutter analyze --no-fatal-infos` kullanılıyor. Geçiş, paket kararlı hale gelince tek bir PR ile yapılacak.
Sonuç: CI bilgi notlarını raporlar ama başarısız olmaz. Uyarı (warning) ve hatalar hâlâ CI'ı başarısız yapar.

## ADR-8 · Marka "Rövanş", paket kimliği com.rovans.app, tasarım A+B (2026-11-21)
Bağlam: "Halısaha" adı ayırt edici değil ve korunamaz. "Saha…" ve "Maç…" ile başlayan çok sayıda uygulama var.
Karar: Ad "Rövanş", paket kimliği `com.rovans.app` (değiştirilemez). Tasarım: açık "Temiz Çim" varsayılan, sistem koyu modunda "Gece Maçı" (tasarım kısmı ADR-10 ile değişti). Ek UI kiti kullanılmıyor (Material 3 + kendi tokenlarımız). Ayrıntı: `docs/DESIGN.md`.
Sonuç: Marka için TÜRKPATENT başvurusu yapılmalı. Kontrast kuralları (`#22B573` üzerine beyaz yazı yok) testle korunuyor.

## ADR-9 · Kaporasız mod ile erken yayın seçeneği (2026-11-21)
Bağlam: PayTR ve kurumsal mağaza hesapları şirket kuruluşuna bağlı.
Karar: `deposit_kurus = 0` olan sahalarda rezervasyon ödeme olmadan onaylanır. Bu davranış zaten şemada var ve kötüye kullanım sınırlarıyla korunuyor. İlk işletmelerle ödeme altyapısı olmadan canlıya çıkılabilir.
Sonuç: No-show koruması bu modda yok. İşletmeye bunun söylenmesi ve kara liste özelliğinin v1.1'e alınması gerekir. (Kara liste ADR-13 ile Pro pakette geldi.)

## ADR-10 · "Skorbord" tasarım dili (2026-11-21)
Bağlam: Kullanıcı `flutter/samples` örneklerini referans gösterdi. Rezervasyon akışına en yakın örnek Compass'tı. Tuvalde 3 yön karşılaştırıldı: A Skorbord, B Çim Sahası, C Projektör.
Karar: A "Skorbord" seçildi. Mürekkep `#0E0F0C` + kâğıt zemin, tek vurgu voltaj `#D4FF3A` (yalnızca mürekkep yazıyla), olumlu durumlar çim yeşili `#1E5A37`. Başlık ve sayılarda Barlow Condensed, gövdede Inter. Yeni ikon: eğik "R" + voltaj top noktası. ADR-8'in tasarım kısmının yerini alır; ad ve paket kimliği aynı kalır.
Sonuç: Token adları korundu, `highlight`/`onHighlight` eklendi; ekranlar token okuduğu için değişiklik çoğunlukla tema dosyasında. Android/iOS ikonları "Scaffold native platforms" iş akışıyla yeniden üretilmeli. Tasarım tuvali: https://claude.ai/artifact/2expRRm9AUcabesofwtYqx

## ADR-11 · İl → ilçe konum filtresi (2026-11-22)
Bağlam: Kullanıcı "önce il, sonra o ilin ilçeleri" seçilerek sahaların listelenmesini istedi. Uygulama İstanbul dışına açılacak.
Karar: 81 il / 973 ilçe veritabanında referans tablo olarak tutulur (`tr_provinces`, `tr_districts`). Tesislerin il/ilçesi bu listeye yabancı anahtarla bağlanır, böylece "Kadiköy" gibi yazım farkları filtreyi bölemez. Müşteri seçicisi yalnızca sahası olan il/ilçeleri gösterir (`list_venue_locations`). İlçe çoklu seçilebilir.
Sonuç: `list_venues` imzası değişti (`p_city`, `p_districts[]`). İl/ilçe listesi yasal bir değişiklikte (yeni ilçe vb.) yeni migration ile güncellenir.

## ADR-12 · Uygulama açılışında oyuncu / işletmeci seçimi (2026-11-22)
Bağlam: İşletmeci modu Profilim'de bir anahtarla açılıyordu; profesyonel görünmüyordu ve iki kitlenin ekranları iç içeydi.
Karar: İlk açılışta rol seçimi yapılır ve cihazda saklanır. Oyuncu telefon OTP ile (ADR-6), işletmeci web paneliyle aynı e-posta + şifre hesabıyla girer. Seçim yalnızca hangi ekranların gösterileceğini belirler; **yetki sunucudadır**: `owner` rolünü yalnızca admin verir, RLS ve RPC kontrolleri değişmedi. Rol seçimi kimseye işletmeci yetkisi vermez. Mod değişimi oturumu kapatır, böylece bir oturum tek kitleye aittir.
Sonuç: Mobilde e-posta/şifre girişi eklendi. Captcha açıldığında (BASELINE S-05) bu uç da `captchaToken` göndermeli. İşletmeci başvurusu v1'de iletişim üzerinden yapılır (self-servis kayıt yok). Demo modda işletmeci girişi herhangi bir e-posta/şifreyle demo işletmeciye düşer; Profilim'deki demo anahtarı kaldırıldı.


## ADR-13 · İşletme Pro paketi: aylık abonelik (2026-12-13)
Bağlam: Kaporasız pilotta komisyon geliri yok. İşletmeye değer katan şey müşteri getirmekten çok takvim yönetimi ve no-show'u azaltmak.
Karar: Temel özellikler (listelenme, online rezervasyon, takvim, telefon rezervasyonu, saat kapatma, geldi/gelmedi) **ücretsiz** kalır; çünkü uygulamanın oyuncuya değer taşıması için önce çok sayıda sahanın sisteme girmesi gerekir. **Pro** pakette: haftalık sabit rezervasyonlar (abone takımlar), müşteri listesi + gelmeme geçmişi + kara liste, doluluk ve tahmini ciro raporu. Paket `venues.plan` + `plan_expires_at` ile tutulur ve yalnızca admin değiştirir (`audit_log`). Ödeme altyapısı yok: abonelik ücreti şirket kurulana kadar alınmaz, pilotta admin Pro'yu süreli (ör. 90 gün) verir. Sabit rezervasyonlar ayrı bir kayıt türü değil, `series_id` ile bağlı normal manuel rezervasyonlardır.
Sonuç: Fiyat pilotta işletmecilerle konuşularak belirlenir (`docs/PILOT_VAN.md`). Abonelik tahsilatı (fatura, otomatik ödeme) şirket kurulduktan sonra eklenir. Müşteriye otomatik hatırlatma (SMS/push) Pro'ya eklenecek bir sonraki özelliktir (M10). ADR-9'daki "kara liste v1.1" notu bu ADR ile karşılandı.

## ADR-14 · Van pilotu ve kaporasız sahaların PayTR anahtarsız yayını (2026-12-13)
Bağlam: Pilot Van'da, kaporasız (ADR-9) yapılacak. F-03 düzeltmesi PayTR alt üye işyeri anahtarı olmayan sahanın yayına alınmasını tamamen engelliyordu; bu, kaporasız pilotu imkânsız kılıyordu. Saha ziyaretlerini iki ekip arkadaşı yapıyor, geliştirici sahaya gitmiyor.
Karar: Anahtar yalnızca kapora alan aktif sahası olan tesis için zorunlu. Yayındaki anahtarsız tesiste kapora girilemez (tetikleyici). Kaporalı tutma zaten anahtarsız açılmıyordu. Böylece müşteri parası hiçbir yolla platform hesabına düşemez (F-03 korunur, A101/A113). İşletmeci hesabı panelden e-postayla açılır (`admin_grant_owner`), SQL gerekmez. Bölge kısıtı kodda yoktur: yalnızca Van sahaları eklendiği için uygulama yalnızca Van'ı gösterir (ADR-11).
Sonuç: Pilot süreci ve ekip iş bölümü `docs/PILOT_VAN.md` dosyasında.
