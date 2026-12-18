# Flyby Motorsports — Tur 3 · ARAÇLAR / TRELLIS.2 Ajan Raporu

> Sahip: `araclar` (lead koordinasyonu) · Worktree: `wt-araclar` · Dal: `gelistirme/araclar`
> Başlangıç: 2026-12-18 08:29 (Europe/Istanbul) · Rapor durumu: **TASLAK — yeni TRELLIS çıktıları bekleniyor**

## 1. Ne yapıldı

### 1.1 Kaggle / TRELLIS.2 üretimi (Tur 3)
- **Dataset:** `seekout/flyby-tur3-refs` (özel, CC0 metadata; 3 temizlenmiş stüdyo referansı, `flyby-work/trellis3/dataset/`).
- **Kernel:** `seekout/flyby-trellis-tur3` — 08:38:24'te `kaggle kernels push` ile başlatıldı, T4 (`NvidiaTeslaT4`), private, internet açık. Notebook önceki çalışan `flyby-trellis-araclar.ipynb`'in kopyası; yalnızca `wanted` listesi ve dataset değişti (`flyby_lmh_v2`, `vortex_gt3`, `aurora_lmh`). Pipeline: TRELLIS.2-4B, `pipeline_type=512`, `seed=1`, `decimation_target=300000`, `texture_size=2048`, WebP.
- **Referanslar (AI konsept, Pollinations/Flux; filigran cv2.inpaint ile temizlendi):**
  | Araç | Kaynak aday | Görsel özellik |
  | --- | --- | --- |
  | `flyby_lmh_v2` → oyunda `monza_lmh` | `lmh_s201` | Siyah-altın Le Mans hiperprototipi, 3/4 ön, büyük kanat, tekerler net (koyu grafit stüdyo) |
  | `vortex_gt3` (bonus) | `vortex_s302` | Kırmızı-beyaz agresif GT3, 3/4 ön, parlak açık stüdyo |
  | `aurora_lmh` (bonus) | `aurora_lmh_s103` | Mavi-gümüş hipercar, 3/4 ön, açık gri stüdyo |
- **Durum:** `RUNNING` (rapor sonunda güncellenecek) → çıktılar, süre, üçgen/doku ölçümleri aşağıda.

### 1.2 GLB işleme hattı (`tools/trellis/`)
- `process_vehicle.py` (Blender 4.5.17 headless): ham TRELLIS GLB'sini (tek mesh, normalize, +Z ön) alıp gerçek ölçeğe (4.65 m) getirir, 180° döndürür (−Z ileri), zemin düzlemini y=0'a koyar, tekerleri otomatik tespit edip silindirik kesimle gövdeden ayırır, fender dudağı taşan üçgenleri gövdeye geri verir, gövde+4 tekeri UV korumalı Decimate/Collapse ile hedefe indirir, `Body` + `Wheel0..3` düğümlü GLB ve `.meta.json` yazar.
- `analyze_wheels.py` (ham GLB teker kümesi/geometri analizi), `check_articulation.py` (direksiyon + spin Blender render QA'sı), `render_glb.py` (4 açılı stüdyo turntable), `trigger_import.gd` (Godot headless editör import tetikleyicisi), `tcp_client.py` (kendi oyun örneğine TCP eval). Ayrıntılı kullanım: `tools/trellis/README.md`.

### 1.3 Oyun entegrasyonu
- **`scripts/vehicle/car_profiles.gd` (yeni):** 5 araç için tek kaynak fizik + görsel profili (`flyby_gtp`, `apex_v10`, `monza_lmh`, `vortex_gt3`, `aurora_lmh`).
- **`scripts/vehicle/car.gd`:**
  - `apply_car_config(car_id)`: kütle, ağırlık merkezi, aero/downforce/drag, süspansiyon (yay/damper/ARB), lastik `mu` + yarıçaplar, RPM/tork eğrisi, vites oranları, son dişli, verim, motor ataleti, fren torkları, direksiyon limitleri, tahrik dağılımı ve görsel modeli uygular; sürüş sırasında bile güvenli (hız/sıfır durum reset).
  - `RPM_POINTS`, `TORQUE_POINTS`, `GEAR_RATIOS` artık araç başına `var` tablolar (varsayılan = GTP).
  - **AWD:** `drive_front_share` (0 = RWD, 0.42 = %42 ön / %58 arka). `_update_engine` torku akslara paylaştırır; arka aks LSD'si korunur; `_apply_tire_forces` atalet payını `w.drive_share` ile ölçekler; TC tüm çekişli tekerleri kapsar.
  - **`boost_scale := 1.0`:** `_update_engine` içinde flywheel torkuna `* maxf(boost_scale, 0.0)` (ERS ekibi `car.set("boost_scale", 1.24–1.30)` yazıyor; `apply_car_config` başında 1.0'a döner).
  - **Phantom fren düzeltmesi (QA bulgusu):** `_ready` içinde `linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE`, `linear_damp = 0.0` — Godot proje varsayılanı + eski 0.02 sönümleme 170 km/h'te tıkanmaya neden oluyordu; aero drag artık tek direnç.
  - `get_drive_type()`, `current_car_id`, `static_root_height`, `static_body_lift` teşhis alanları.
- **`scripts/vehicle/car_visual.gd`:** çoklu model. `flyby_gtp` eski Meshy modeli (Body + WheelR/WheelL aynalama, `BODY_LIFT`, `ARCH_OFFSETS` aynen). TRELLIS araçları `res://assets/models/trellis/<id>/<id>.glb` yükler; `Body` + `Wheel0..3` her biri kendi rig + `Spin` + `WheelMesh` altında; eski düğümler `queue_free` ile bırakılır; `set_body_lift()` gövdeyi statik süspansiyon sıkışmasına göre zemine oturtur; `get_arch_offset()` araç başına; eksik modelde güvenli legacy fallback + uyarı.
- **`scripts/vehicle/car_catalog.gd`:** APEX V10 GT3 açıldı (`unlocked=true`, gerçek spec/açıklama); LMH v2, Vortex GT3, Aurora LMH için güncel girişler (yeni GLB'ler gelince açılacak). `get_car(id)` yardımcısı eklendi. `scripts/ui/*`, `scripts/audio/*`, `main.gd`, `engine_audio.gd` **değiştirilmedi**.

## 2. Doğrulama ölçümleri

### 2.1 Sözleşme / birim testler (headless)
- `tests/qa_araclar_probe.tscn` — araç profilleri, `apply_car_config`, görsel düğümler, `boost_scale`, AWD tork payı, direksiyon/spin, canlı araç değiştirme ve düz zemin ivme ölçümü. (Son sonuç aşağıda.)
- `tests/qa_araclar_sahne_probe.tscn` — gerçek `main.tscn` + Monza başlangıç düzlüğünde her açık araç için `_apply_car_config → _start_session → _begin_race → gaz`.
- `tests/qa_probe.tscn` — baseline QA (pist satırı, maske, iniş) **PASS**.

### 2.2 Gerçek pencere gözlemleri
- (Güncellenecek) Ekran görüntüleri `docs/screenshots/araclar_<id>.png`, 1600×900, kendi `wt-araclar` örneğimizden (`ProjectSettings.globalize_path("res://")` ile doğrulandı).
- **APEX V10 GT3:** ilk üretim kesiminde (cut 1.062, trim yok) tekerlek mesh'ine çamurluk dudağı üçgenleri karışıyordu; 24° direksiyon + 57° spin render'ında ve ilk pencere görüntüsünde çamurlukta tırtıklı artefakt görüldü. `--trim-wheel-boundary` (kesim silindirini aşan vertex'i olan yüzler gövdeye iade; 1.284 yüz) eklendi; yeni render ve gerçek pencere görüntüsünde artefakt yok, tekerler çamurluk içinde temiz duruyor. Soğuk/sıcak doku, renk, yönelim doğru.

### 2.3 Fizik profilleri ve düz zemin performansı
(Tablo son ölçümlerle doldurulacak.)

## 3. Hâlâ kırmızı olan / yapılmayan
- (Güncellenecek)
