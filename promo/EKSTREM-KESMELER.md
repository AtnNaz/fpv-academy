# Ekstrem video: kesmeler ve ses

150 BPM, bir vuruş 0,4 sn (60 FPS'te 24 kare).

| Başlangıç (sn) | Vuruş | Süre | Numara | Kamera |
|---|---|---|---|---|
| 0.0 | 0 | 16 | Giriş: FPV AKADEMİ ve geliştiriciler | Çevresinde dönen |
| 6.4 | 16 | 6 | Bina şaftına dalış | FPV |
| 8.8 | 22 | 3 | Bina şaftına dalış | Sabit |
| 10.0 | 25 | 6 | Vinçte power loop | FPV |
| 12.4 | 31 | 6 | Vinçte power loop | Çevresinde dönen |
| 14.8 | 37 | 6 | Silo slalomu | FPV |
| 17.2 | 43 | 5 | Konteyner geçişi | FPV |
| 19.2 | 48 | 3 | Konteyner geçişi | Sabit |
| 20.4 | 51 | 3 | Gözlem kulesi platformu | FPV |
| 21.6 | 54 | 6 | Gözlem kulesi platformu | Takip |
| 24.0 | 60 | 7 | Baca sarmalı | Dıştan takip |
| 26.8 | 67 | 5 | Baca sarmalı | FPV |
| 28.8 | 72 | 4 | Salon çemberleri | FPV |
| 30.4 | 76 | 8 | Çim üstü hız | FPV |
| 33.6 | 84 | 3 | Çim üstü hız | Sabit |
| 34.8 | 87 | 5 | Depoda fıçı tonosu | Takip |
| 36.8 | 92 | 5 | Hangar tonosu ve ters dalış | FPV |
| 38.8 | 97 | 7 | Hangar tonosu ve ters dalış | FPV |

Toplam 104 vuruş, 41.6 sn.

## Ses

- **Beat:** 0-16 giriş, 16 ilk düşüş, 43-56 ağır çekim (motor önde), 60 ikinci düşüş, 102 kapanış.
- **Uçuş sesi:** Motor devirleri, hız, en yakın yüzey ve kamera uzaklığı uçuştan saniyede 120 kez okunur (`out/telemetry.json`).
- Harman ayarı `ekstrem-audio.js` içindeki `G` (kanal düzeyleri) ve `front` (motorun öne çıkışı) satırlarındadır.

## Yeniden üretim

1. Uçuş verisi: `godot --headless --path . --fixed-fps 480 res://tests/film.tscn -- out=$PWD/promo/out telemetry`
2. Ses: `node promo/ekstrem-audio.js`
3. Kareler: komut `tests/film.gd` dosyasının başında.
4. MP4: `promo/out/encode <kare klasörü> promo/out/ekstrem.wav <çıktı.mp4> 60 26`

Uçuşların çarpma ve sapma kontrolü: `tests/stunt_check.tscn`.
