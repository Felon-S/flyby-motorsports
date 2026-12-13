# Flyby Motorsports

Fizik odaklı GT prototip yarış simülasyonu. Godot 4 (GL Compatibility) ile
geliştirildi; Monza esintili 5.6 km'lik prosedürel pist, tam pit yolu ve
mobil öncelikli dokunmatik kumanda içerir.

![Flyby Motorsports](screenshot.png)

## Özellikler

- **Araç fiziği:** RigidBody3D gövde + 4 raycast tekerlek, yay/sönümleme ve
  viraj demiri, birleşik kayma (friction-ellipse) lastik modeli, yük duyarlı
  sürtünme, tork eğrisi, 6 ileri + geri vites, otomatik/manuel vites, limitli
  kaydırmalı diferansiyel, aero yük/sürükleme, ABS ve çekiş kontrolü, ağırlık
  transferi, lastik aşınması.
- **Pist:** Monza düzeni (Rettifilo, Curva Grande, Lesmo, Ascari, Parabolica),
  2800 örnekli kapalı merkez çizgisi; asfalt, kerb, çakıl tuzakları, duvarlar,
  tribünler, pit garajları, başlangıç portalı, ışıkları, sponsor panoları,
  marşal kulübeleri ve aydınlatma kuleleri.
- **Pit yolu ve servis:** Batı/iç tarafta pit yolu, 3 pit box (P1–P3), duvar,
  otomatik 60 km/s pit limitörü, durunca etkileşimli **Pit Lastik Seçici**
  (`Yumuşak [S]`, `Orta [M]`, `Sert [H]` hamurları; tutuş ve aşınma dengesi),
  3.5 s servis (lastik değişimi/sıfırlama), HUD'da servis ilerlemesi ve pit uyarıları.
- **Kameralar:** Takipte (chase), kaput ve kokpit. Kokpitte araç modeli
  gizlenir, HUD'da direksiyon/gösterge paneli çizilir. `C` tuşu veya dokunmatik
  **KAMERA** düğmesi ile döngü.
- **Arayüz:** Flyby Motorsports kimliği, ana menü (yalnızca Pratik şimdilik),
  ayarlar paneli (grafik kalitesi, dokunmatik mod, vites, kamera, ses), yarış
  HUD'u (tur/zaman, minimap, takometre, lastik aşınması, telemetri) ve duraklat
  menüsü. Tüm metinler Türkçe.
- **Mobil:** Çok dokunuşlu analog direksiyon pedi, analog gaz/fren pedalları,
  üst eylem çubuğu, yatay ekran, dokunmatik algılama ve kompakt HUD düzeni.
- **Optimizasyon:** Tek çizimde birleştirilmiş yol/kerb/duvar ağları, MultiMesh
  ağaçlar, kalite profiline göre sahne yoğunluğu, GL Compatibility renderer.

## Kontroller

| Eylem | Klavye | Oyun kolu | Dokunmatik |
| --- | --- | --- | --- |
| Gaz | W / ↑ | Sağ tetik | GAZ pedalı |
| Fren | S / ↓ | Sol tetik | FREN pedalı |
| Direksiyon | A / D veya ← / → | Sol çubuk | Direksiyon pedi |
| El freni | Space | A | — |
| Vites yükselt / düşür | E / Q | RB / LB | — |
| Otomatik vites | M | — | OTO |
| TC / ABS | T / B | — | — |
| Pit lastiği (Yumuşak / Orta / Sert) | 1 / 2 / 3 | D-Pad Sol / Yukarı / Sağ | Pit kartına dokun |
| Pit lastiği onayla | Enter / F | — | ONAYLA düğmesi |
| Kamera | C | Back | KAMERA |
| Piste dön | R | Y | SIFIRLA |
| Telemetri | F3 | — | — |
| Duraklat | Esc / P | Start | II |

## Çalıştırma

Godot 4.4+ (test: 4.8) ile projeyi açın ve `scenes/main.tscn` sahnesini
çalıştırın. Alternatif olarak:

```powershell
godot --path . 
```

### Test ve ekran görüntüsü modları

```powershell
# Fizik otomatik testi (hız, vites, süspansiyon, lastik, pit)
godot --headless --path . -- --autotest

# Ekran görüntüleri (res://screenshot.png)
godot --path . -- --shot            # yarış / takip kamerası
godot --path . -- --shot --menu     # ana menü
godot --path . -- --shot --pit      # pit box
godot --path . -- --shot --cockpit  # kokpit
godot --path . -- --shot --touch    # dokunmatik HUD
```

## Android APK

`export_presets.cfg` içinde hazır bir **Android** ön ayarı var (arm64-v8a,
imzalı debug APK, `com.flyby.motorsports`). Godot 4.8 dışa aktarma şablonları
ve Android SDK build-tools kuruluysa tek komut yeterli:

```powershell
.\build_apk.ps1            # debug APK -> build\FlybyMotorsports.apk
.\build_apk.ps1 -Release   # release APK (kendi keystore'unuzu gerekir)
```

Elle:

```powershell
godot --headless --path . --export-debug "Android" build/FlybyMotorsports.apk
```

APK'yı cihaza kurmak için: `adb install -r build\FlybyMotorsports.apk`.

## Proje yapısı

```
scenes/            main.tscn, car.tscn
scripts/main.gd    yarış yönetmeni (menü, geri sayım, tur, pit, kayıtlar)
scripts/track/     Monza pisti ve sahne üretimi
scripts/vehicle/   araç fiziği ve görsel lastik animasyonu
scripts/camera/    takip/kaput/kokpit kamerası
scripts/ui/        tema, ana menü, duraklat, HUD, dokunmatik kumanda
scripts/settings.gd, touch_input.gd   autoload'lar
assets/models/     Meshy araç modeli + CC0 pist kiti
assets/fonts/      Titillium Web, Rajdhani
```

## Ayar ve notlar

- Grafik kalitesi anında viewport/MSAA ve 3D ölçeğini değiştirir; tribün ve
  ağaç yoğunluğu gibi sahne üretimi bir sonraki açılışta uygulanır.
- En iyi tur süresi `user://flyby_records.cfg`, ayarlar
  `user://flyby_settings.cfg` dosyasında saklanır.
- Fizik 120 Hz'de çalışır (`common/physics_ticks_per_second=120`).

## Lisanslar ve atıflar

- **Araç modeli:** "Midnight Velocity" — [Meshy](https://www.meshy.ai/s/yh45Se)
  üzerinde `ademwolf12345` tarafından, **CC BY 4.0**. Model Flyby Motorsports
  için GLB'ye dönüştürülüp gövde/tekerlek olarak ayrıldı ve doku/UV düzenlendi.
- **Pist kiti modelleri:** Grab3D "Cozy Race Track Kit" (Kenney tasarımı) —
  **CC0**. Tribün, pit garajı, başlangıç portalı, lastik bariyeri ve tel örgü.
- **Yazı tipleri:** Titillium Web ve Rajdhani — **SIL Open Font License 1.1**.
- **Oyun motoru:** [Godot Engine](https://godotengine.org) — MIT.

> Meshy modeli CC BY 4.0 olduğu için yeniden dağıtımda yukarıdaki atıf
> korunmalıdır.
