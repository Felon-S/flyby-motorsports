# Flyby Motorsports

Android için geliştirilmiş, fizik odaklı GT prototip yarış simülasyonu.
Godot 4 (GL Compatibility) ile geliştirildi; 1:1 ölçekli 5.79 km Monza pisti,
1. viraj (Variante del Rettifilo) kaçış yolu ve slalom panoları, 3 araçlık
3D showroom (1'i sürülebilir, 2'si "YAKINDA"), tam pit yolu ve çok dokunuşlu
mobil kumanda içerir.

![Flyby Motorsports](screenshot.png)

## Özellikler

- **Araç fiziği:** RigidBody3D gövde + 4 raycast tekerlek, yay/sönümleme ve
  viraj demiri, birleşik kayma (friction-ellipse) lastik modeli, yük duyarlı
  sürtünme, tork eğrisi, 6 ileri tam otomatik şanzıman + **Geri Vites (R)**
  geçişi, kademeli GT fren hidroliği, limitli kaydırmalı diferansiyel, aero
  yük/sürükleme, ABS ve çekiş kontrolü (TC), ağırlık transferi, lastik aşınması.
- **Pist:** 1:1 Autodromo Nazionale Monza düzeni (5.793 m; Rettifilo, Curva
  Grande, Roggia, Lesmo, Ascari, Parabolica), kapalı merkez çizgisi;
  **Variante del Rettifilo (1. viraj) asfalt kaçış yolu**, yeşil kaçış adası,
  yüksek görünürlüklü sosis kerb'ler, frenleme mesafe tabelaları ve devrilebilir
  **4 FIA köpük slalom ok panosu**.
- **3 Araçlık 3D Showroom:** Ana menüden **PRATİK** seçildiğinde açılan
  etkileşimli garaj ekranı. Şu an sürülebilen tek araç **Midnight Velocity
  GT-P**'dir; **APEX V10 GT3** ve **FLYBY Hypercar LMH** katalogda "YAKINDA"
  olarak kilitli durur. Canlı 3D önizleme, sürükleyerek 360° kamera dönüşü,
  araç sınıfı ve performans çubukları, başlangıç lastik hamuru seçimi içerir.
- **Pit yolu ve servis:** Batı/iç tarafta pit yolu, 3 pit box (P1–P3), duvar,
  otomatik 60 km/s pit limitörü, durunca dokunmatik **Pit Lastik Seçici**
  (`Yumuşak [S]`, `Orta [M]`, `Sert [H]` hamurları; tutuş ve aşınma dengesi),
  3.5 s servis (lastik değişimi/sıfırlama), HUD'da servis ilerlemesi ve pit uyarıları.
- **Kameralar:** Takipte (chase), kaput ve kokpit. Kokpitte araç modeli
  gizlenir, HUD'da direksiyon/gösterge paneli çizilir. Üst bardaki **KAMERA**
  düğmesi ile döngü.
- **Ses:** `EngineAudio` dört gerçek V8 motor kaydını (`engine_idle/low/mid/high.ogg`)
  devir ve vitese göre perdeleyip çapraz geçişle karıştırır; vites geçişi,
  gaz kesme ve limitör efektleri uygular. Lastik kayma sesi ayrı bir örnekten
  gelir; rüzgar/çakıl/egzoz patlaması efektleri `AudioStreamGenerator` ile
  üretilir. Menü ve showroom'da motor sesi kapalıdır; duraklatmada otomatik
  sessize alınır. Lisans ve atıflar aşağıdadır.
- **Mobil Arayüz & Kontroller:** Tamamen dokunmatik Android arayüzü (klavye/gamepad
  bağımlılığı yok), çok dokunuşlu analog direksiyon pedi, analog gaz/fren pedalları,
  üst eylem çubuğu (`II`, `KAMERA`, `SIFIRLA`, `R · GERİ`, `TC`, `ABS`),
  Android geri tuşu desteği (`NOTIFICATION_WM_GO_BACK_REQUEST`), yatay ekran ve
  kompakt mobil HUD düzeni.
- **Optimizasyon:** Tek çizimde birleştirilmiş yol/kerb/duvar ağları, MultiMesh
  ağaçlar, kalite profiline göre sahne yoğunluğu, GL Compatibility renderer.

## Dokunmatik Kontroller (Android)

| Eylem | Dokunmatik Kontrol |
| --- | --- |
| Gaz | Sağdaki **GAZ** pedalı (analog sürükleme) |
| Fren | Sağdaki **FREN** pedalı (analog sürükleme) |
| Direksiyon | Soldaki **DİREKSİYON** pedi (analog sürükleme) |
| Geri vites (R) geçişi | Üst bar: **R · GERİ** |
| Çekiş Kontrolü / ABS | Üst bar: **TC** / **ABS** |
| Pit lastiği seç ve başlat | Hamur kartına dokun · **SERVİSİ BAŞLAT** |
| Kamera | Üst bar: **KAMERA** |
| Piste dön (Sıfırla) | Üst bar: **SIFIRLA** |
| Duraklat / Geri | Üst bar: **II** veya Android **Geri** tuşu |

## Test ve Ekran Görüntüsü Modları

```bash
# Fizik otomatik testi (hız, vites, süspansiyon, lastik)
godot --headless --path . -- --autotest

# QA sondası: pist yüzeyleri, 3 şeritte tam tur lastik teması (2898 konum), çarpışma maskesi ve süspansiyon inişi (~53 sn)
godot --headless --path . res://tests/qa_probe.tscn

# Ekran görüntüleri (res://screenshot.png veya --out=<dosya>)
godot --path . -- --shot              # yarış / takip kamerası
godot --path . -- --shot --menu       # ana menü
godot --path . -- --shot --car-select # araç seçim showroom'u
godot --path . -- --shot --t1         # Monza 1. viraj & kaçış yolu
godot --path . -- --shot --pit        # pit box
godot --path . -- --shot --cockpit    # kokpit
godot --path . -- --shot --touch      # mobil dokunmatik HUD
```

## Android APK

`export_presets.cfg` içinde hazır bir **Android** ön ayarı var (arm64-v8a,
imzalı debug APK, `com.flyby.motorsports`). Godot 4 dışa aktarma şablonları
ve Android SDK build-tools kuruluysa:

```bash
./build_apk.sh                                    # debug APK -> build/FlybyMotorsports.apk
./build_apk.sh build/FlybyMotorsports.apk --export-release
```

Elle:

```bash
godot --headless --path . --export-debug "Android" build/FlybyMotorsports.apk
```

APK'yı cihaza kurmak için: `adb install -r build/FlybyMotorsports.apk`.

## Proje yapısı

```
scenes/            main.tscn, car.tscn
scripts/main.gd    yarış yönetmeni (menü, geri sayım, tur, pit, kayıtlar)
scripts/track/     Monza pisti ve sahne üretimi
scripts/vehicle/   araç fiziği, katalog ve görsel lastik animasyonu
scripts/camera/    takip/kaput/kokpit kamerası
scripts/audio/     katmanlı V8 motor sesi + şasi efektleri
scripts/ui/        tema, ana menü, araç seçimi, duraklat, mobil HUD, dokunmatik kumanda
scripts/settings.gd, touch_input.gd, input_setup.gd   autoload'lar
assets/models/     Meshy araç modeli + CC0 pist kiti
assets/fonts/      Titillium Web, Rajdhani
tests/qa_probe.gd  başsız QA sondası (pist yüzeyi, çarpışma maskesi, süspansiyon)
```

## Ayar ve notlar

- Grafik kalitesi anında viewport/MSAA ve 3D ölçeğini değiştirir; tribün
  sayısı ve ağaç yoğunluğu (Düşük 70 / Orta 120 / Yüksek 170) bir sonraki
  açılışta uygulanır.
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
- **Motor sesi:** "2008 BMW M3 E92 S65 Exhaust Sound Recordings (Raw WAV Files)"
  — Nate Lee, **CC BY 4.0** (https://archive.org/details/2008-bmw-m3-e92-s65-exhaust-sound-recordings).
  Loop'lara ayrılmış, yüksek geçiren filtre/RMS normalleştirme/perde sabitleme
  uygulanmış ve OGG Vorbis'e kodlanmıştır.
- **Lastik kayma sesi:** "Car Tire Squeal / Skid Loop" — audible-edge (Tom Haigh),
  qubodup tarafından loop'lanmış, **CC BY 3.0**
  (https://opengameart.org/content/car-tire-squeal-skid-loop). Kazanç ayarı ve
  OGG Vorbis kodlaması yapılmıştır. Ayrıntılı lisans metni
  `assets/audio/engine/LICENSE.txt` içindedir.
- **Oyun motoru:** [Godot Engine](https://godotengine.org) — MIT.

> Meshy modeli CC BY 4.0 olduğu için yeniden dağıtımda yukarıdaki atıf
> korunmalıdır.
