# Veri Modeli

Tek doğruluk kaynağı: `supabase/migrations/`. Bu dosya özet ve gerekçedir.

```
auth.users 1─1 profiles (role: customer|owner|admin)
profiles 1─* venues (owner_id)
venues 1─1 venue_payout_accounts (IBAN; yalnızca sahibi + admin görür)
venues 1─* venue_hours (iso_weekday, open_time, close_time; close<=open → gece yarısını aşar)
venues 1─* pitches (hourly_price_kurus, deposit_kurus, slot_minutes)
pitches 1─* bookings (source: app|manual|block; status: pending_payment|confirmed|cancelled|expired|completed|no_show)
bookings 1─* payments (merchant_oid unique; status: initiated|succeeded|failed|refund_required|refund_processing|refunded)
profiles *─* venues  via favorites
profiles 1─* device_tokens
tr_provinces 1─* tr_districts 1─* venues (city, district) → (province, name)
venues 1─* booking_series 1─* bookings (series_id)
venues *─* profiles via venue_customer_blocks (kara liste)
```

## Kritik kurallar
- **Çift rezervasyon:** `bookings.no_overlapping_bookings`, yani `EXCLUDE USING gist (pitch_id =, tstzrange(starts_at, ends_at) &&) WHERE status IN ('pending_payment','confirmed')`.
- **Tutma (hold):** `pending_payment` + `hold_expires_at = now()+10dk`. `expire_stale_holds()` dakikada bir (pg_cron) ve her yeni rezervasyon öncesi çalışır.
- **Bir rezervasyonda en fazla bir başarılı ödeme olabilir:** `payments_one_success_per_booking` partial unique index.
- **Komisyon:** `commission_kurus = deposit_kurus × venues.commission_bps / 10000` (varsayılan %10). Rezervasyon anında sabitlenir.
- **Durum geçişleri:**
  - `pending_payment → confirmed` (ödeme başarılı) | `cancelled` (müşteri) | `expired` (süre doldu)
  - `expired → confirmed` (geç gelen başarılı ödeme, slot hâlâ boşsa ve maç başlamamışsa; aksi halde ödeme `refund_required`)
  - Ödeme: `initiated → succeeded | failed | refund_required`; `succeeded → refund_required` (iade hakkı doğan iptal); `refund_required → refund_processing` (iade işi talep eder) `→ refunded`, PayTR reddederse geri `refund_required`
  - `confirmed → cancelled` (müşteri/işletme) | `completed` (cron, bitiş saatinden sonra) | `no_show` (işletme)
- **Silinen kullanıcı:** `bookings.user_id` ve `payments.user_id` alanları `set null` olur. Mali kayıt korunur.

## Güvenlik ekleri (2026-11-21, kırmızı takım)
- `bookings.cancellation_window_hours` rezervasyon anındaki iptal süresidir, sonradan değişmez. `bookings.confirmed_at` gerçek (ödenmiş/onaylı) rezervasyon anıdır.
- `bookings.commission_kurus` istemcilere kolon izniyle kapalıdır.
- `venue_payout_accounts.verified_at`: admin onayı. Sahibi değiştirince sıfırlanır.
- `audit_log` (append-only): saha durum, komisyon, PayTR anahtarı, iptal süresi ve IBAN değişiklikleri (IBAN'ın yalnızca son 4 hanesi).
- `consent_events` (append-only): KVKK aydınlatma ve pazarlama izni geçmişi.
- `venues_photo_paths_ok`: fotoğraflar `<venue_id>/<uuid>.(jpg|png|webp)` biçiminde olur, en fazla 10 tanedir, kapak fotoğrafı listeden seçilir.
- `venues.photo_labels` (2026-12-19): `{ "<fotoğraf yolu>": "<etiket>" }`. Etiketler sabit listeden: `exterior` (Dış görünüm), `pitch` (Saha), `locker_room` (Soyunma odası), `shower` (Duş), `cafe` (Kafeterya), `parking` (Otopark), `other` (Diğer). `venues_photo_labels_ok` başka değeri reddeder; `venues_prune_photo_labels` tetikleyicisi listede olmayan fotoğrafların etiketini siler, böylece fotoğraf silmek hiçbir zaman etiket yüzünden başarısız olmaz. Herkes okur, sahibi yazar.
- İşletme MFA'sı (2026-11-22, S-18): doğrulanmış MFA faktörü olan işletmenin yetkileri (`is_venue_owner()`, sahibine özel `venues`/`pitches`/`venue_hours`/`bookings`/`payments`/`venue_payout_accounts` erişimi, işletme RPC'leri, `venue-photos` yazma) JWT `aal2` ister (`owner_mfa_satisfied()`). Faktörü olmayan işletme ve müşteri erişimi değişmez.

## Konum (il / ilçe) (2026-11-22, ADR-11)
- `tr_provinces(plate smallint pk, name text unique)`: 81 il. `tr_districts(province text → tr_provinces.name, name text, pk (province, name))`: 973 ilçe.
  Kaynak: İçişleri Bakanlığı e-icisleri listesi (mertmtn/CityDistrictJSONAPI, 2023) ile ubeydeozdmr/turkiye-api (2025, MIT) çapraz kontrol edildi.
  Yazım Türkçe büyük/küçük harf kuralıyla ("Ataşehir", "Merkez", "19 Mayıs"). Büyükşehir olmayan 51 ilin "Merkez" ilçesi vardır.
- Bu iki tablo yalnızca migration ile değişir; herkes okuyabilir, kimse yazamaz.
- `venues (city, district)` → `tr_districts (province, name)` yabancı anahtarı: işletme sahibi listede olmayan bir il/ilçe giremez.

## Paket ve işletme özellikleri (2026-12-13, ADR-13 / ADR-14)
- `venues.plan` (`free`|`pro`, varsayılan `free`) ve `venues.plan_expires_at` (null = süresiz). Bu kolonlara istemcinin
  kolon izni yoktur; yalnızca `admin_set_venue_plan` değiştirir, `owner_get_plan` okur. Pro = `plan='pro'` ve süresi bitmemiş.
- `booking_series`: haftalık sabit rezervasyon tanımı (saha, gün, yerel başlangıç saati, süre, ilk tarih, hafta sayısı ≤ 26).
  Maçlar normal `manual` rezervasyon olarak üretilir ve `bookings.series_id` ile bağlanır; müsaitlik, çakışma kısıtı ve
  takvim değişmez. Tablo yalnızca RPC ile okunur/yazılır.
- `venue_customer_blocks (venue_id, user_id)`: kara liste. Engelli müşteri o sahada `create_booking_hold` çağıramaz
  (`customer_blocked`). Tablo yalnızca RPC ile okunur/yazılır.
- Kaporasız tesis PayTR anahtarı olmadan yayına alınabilir. `pitches_deposit_needs_key` tetikleyicisi, yayındaki
  anahtarsız tesiste kapora girilmesini engeller (F-03 korunur).

## İndeksler
`bookings(user_id, starts_at desc)`, `bookings(venue_id, starts_at)`, `bookings(hold_expires_at) where pending`, `venues(status, city, district)`.
