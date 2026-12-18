# Flyby Motorsports — Tur 3 · Araçlar / TRELLIS.2 Raporu (nihai)

Sahip: `araclar` ajanı (worktree `wt-araclar`, dal `gelistirme/araclar`) · Lead entegrasyonu ve nihai doğrulama: `main` `dcaaceb` / `qa_araclar_probe` PASS.
Başlangıç 2026-12-18 08:29 · Kaggle kernel `seekout/flyby-trellis-tur3` **COMPLETE** (08:38–09:16, T4) · Nihai araç entegrasyonu `c204b12`.

## 1. Kaggle / TRELLIS.2 üretimi

- **Referans veri kümesi:** `seekout/flyby-tur3-refs` (özel; üç AI konsept görseli). Referanslar Pollinations (`flux`/`sana` yedekli) ile üretildi, filigran `cv2.inpaint` ile temizlendi: siyah-altın `flyby_lmh_v2`, kırmızı-beyaz `vortex_gt3`, mavi-gümüş `aurora_lmh`.
- **Kernel:** `seekout/flyby-trellis-tur3`, özel, `NvidiaTeslaT4`, internet açık; Microsoft **TRELLIS.2-4B**, `pipeline_type=512`, `seed=1`, `decimation_target=300000`, `texture_size=2048`, WebP. Çıktılar `kaggle kernels output` ile indirildi (`flyby-work/trellis3/kaggle-out/cikti/`).
- **Ham çıktılar (tek parça, normalize):**

| Ham çıktı | Boyut | İşlenmiş oyun modeli | İşlenmiş GLB |
| --- | ---: | --- | ---: |
| `trellis2_flyby_lmh_v2.glb` | 13.69 MB | `assets/models/trellis/monza_lmh/monza_lmh.glb` → **FLYBY Hypercar LMH** | 4.77 MB |
| `trellis2_vortex_gt3.glb` | 10.54 MB | `assets/models/trellis/vortex_gt3/vortex_gt3.glb` → **Vortex GT3** | 3.88 MB |
| `trellis2_aurora_lmh.glb` | 10.67 MB | `assets/models/trellis/aurora_lmh/aurora_lmh.glb` → **Aurora LMH** | 3.81 MB |
| (önceki tur) `trellis2_apex_v10_gt3.glb` | 11.96 MB | `assets/models/trellis/apex_v10/apex_v10.glb` → **APEX V10 GT3** | 4.43 MB |

## 2. GLB işleme hattı ve kalite

- `tools/trellis/process_vehicle.py` (Blender 4.5.17 headless): ham TRELLIS mesh'ini (tek parça, ~285–296k üçgen, normalize) gerçek ölçeğe getirir, −Z ileri yönelime döndürür, zemin düzlemini y=0'a oturtur; tekerleri silindirik kesimle gövdeden ayırır (`Body` + `Wheel0..3`), çamurluğa taşan sınır üçgenlerini gövdeye iade eder (`--trim-wheel-boundary`), UV korumalı Decimate ile hedefe indirger ve `*.meta.json` yazar.
- Doğrulama/yardımcı araçlar: `analyze_wheels.py`, `check_articulation.py` (24° direksiyon + 57° spin görsel QA), `render_glb.py`, `trigger_import.gd`, `tcp_client.py`. Kullanım: `tools/trellis/README.md`.
- **Nihai model bütçeleri:** her araçta gövde ~60.000 + dört teker × 4.000 = **75.998–76.000 üçgen**, iki adet 2048² WebP PBR doku (baseColor + ORM), gerçek ölçek 4.4–4.9 m boy. `*.meta.json` içinde teker merkezleri/yarıçapları, dingil mesafesi, iz genişliği, gövde yüksekliği ve statik gövde ofseti kayıtlıdır.

## 3. Oyun entegrasyonu

- **`scripts/vehicle/car_profiles.gd` (yeni, tek kaynak):** 5 araç için fizik + görsel profil: kütle, ağırlık merkezi, aero/downforce/drag, yay/damper/ARB, lastik `mu` ve yarıçaplar, RPM/tork eğrisi, vites oranları, son dişli, verim, motor ataleti, fren torkları, direksiyon limitleri, tahrik payı, görsel gövde ofseti ve teker ölçüleri.
- **`scripts/vehicle/car.gd`:** `apply_car_config(car_id)` tüm profili uygular (sürüş sırasında güvenli); RPM/TORK/vites tabloları araç başına; **AWD** (`drive_front_share`: LMH %42, Aurora %45 ön tork payı); **`boost_scale`** tork çarpanı (ERS 1.24–1.30×); **phantom fren düzeltmesi:** `linear_damp_mode = DAMP_MODE_REPLACE`, `linear_damp = 0.0` — proje varsayılanı + eski 0.02 sönümleme 170 km/h tavanına neden oluyordu (QA ölçümü), artık tek direnç aero drag.
- **`scripts/vehicle/car_visual.gd`:** `flyby_gtp` legacy Meshy modelini aynen kullanır; diğer dört araç `assets/models/trellis/<id>/<id>.glb` yükler, gövde + teker riglerini (`Wheel0..3` → `Spin`) fizik tekerleklerine bağlar, statik süspansiyon sıkışmasına göre gövde ofsetini uygular, model değişiminde eski mesh'leri serbest bırakır; eksik modelde güvenli legacy fallback.
- **`scripts/vehicle/car_catalog.gd`:** beş araç da `unlocked=true`; isim, sınıf, gerçek güç/ağırlık/motor türü, açıklama, accent renk ve performans çubukları. UI katalogdan dinamik üretir (showroom 01/05–05/05, garaj kartı, ana menü özeti).
- **`scripts/camera/chase_camera.gd`:** TRELLIS araçlarda kaput kamerası gövde içinde kalıp siyah ekran veriyordu; roof-cam (`y=1.56, z=-0.25`) ve showroom'da daha geniş kadraj eklendi (legacy GTP değişmedi). Kokpit görünümünde araç gizlenir.
- **`scripts/audio/engine_audio.gd`:** araç kimliğine göre V8 (GTP), parlak V10 (APEX), kalın turbo/hibrit (LMH ve diğer TRELLIS) tını profilleri.

## 4. Doğrulama

`godot_run_headless --scene res://tests/qa_araclar_probe.tscn` → **ARACLAR_PROBE PASS** (exit 0), `ARAC_CONTRACT cars=5`, tüm görseller `legacy=false, children=5, rigs=4, albedo_ok=true, tex=(2048,2048)`, tüm profiller sonlu, güvenli fallback çalışıyor.

| Araç | Motor / Çekiş | Güç / Ağırlık | 0–100 km/s | 0–200 km/s | Ölçülen son hız | Son hız vitesi |
| --- | --- | --- | ---: | ---: | ---: | --- |
| `flyby_gtp` (Midnight Velocity GT-P) | V8 · RWD · 6 ileri | 583 BG tepe / 1000 kg | 2.80 s | 7.39 s | 303.4 km/h | 6 |
| `apex_v10` (APEX V10 GT3) | 5.2L V10 · RWD · 6 ileri | 567 BG / 540 Nm / 1245 kg | 3.22 s | 9.38 s | 278.9 km/h | 6 |
| `monza_lmh` (FLYBY Hypercar LMH) | V8 hibrit · AWD %42 · 7 ileri | 698 BG / 700 Nm / 1030 kg | 2.59 s | 6.56 s | 323.2 km/h | 7 |
| `vortex_gt3` (Vortex GT3) | 4.0L V8 TT · RWD · 6 ileri | 620 BG / 730 Nm / 1300 kg | 2.95 s | 8.83 s | 279.0 km/h | 6 |
| `aurora_lmh` (Aurora LMH) | Hibrit V8 · AWD %45 · 7 ileri | 721 BG / 722 Nm / 1040 kg | 2.82 s | 6.66 s | 330.7 km/h | 7 |

> Ölçümler düz zemin, 120 Hz sabit fizik, 4× `time_scale`, tam gaz (46–52 s) koşusudur. AWD tork payı ölçümleri: LMH ön %42.0, Aurora ön %45.0; GTP/APEX/Vortex RWD ön %0.0. `boost_scale=1.25` tork oranı ölçümü 1.251. Canlı araç değiştirme (`apex_v10` → `monza_lmh` → `flyby_gtp`) testi başarılı; teker rigleri yeni modele geçiyor.

**Gerçek pencere gözlemleri:** Beş araç da showroom'da 1600×900'de dokulu, doğru yönde, tekerleri yerinde görüldü (APEX gümüş-beyaz/mavi, LMH siyah-altın, Vortex kırmızı-beyaz, Aurora mavi-gümüş, GTP lacivert-altın). APEX ile gerçek YARIŞ sürüşü, LMH ile pratik + roof-cam, APEX ile kokpit ve SIRALAMA modu ekran görüntüleri alındı (`docs/screenshots/final_*.png`). Yakın plan showroom'da TRELLIS modellerinin çamurluk çevresindeki düşük poligonlu kesim izleri görülebilir; bu, mobil üçgen bütçesi için bilerek yapılan sadeleştirmedir.

## 5. Bilinen sınırlar / yapılmayanlar

- TRELLIS.2 modelleri tek parça statik gövdeli üretildi; tekerler geometrik kesimle ayrıldı, gerçek bir rig/Armature yok — oyunda tekerler ayrı riglerde döner ve direksiyon kırar, gövde sabit kalır.
- GLB içindeki WebP kaynaklarına ait UID satırları Godot içe aktarımında uyarı üretir (`invalid UID ... using text path`); görsel yükleme yol adıyla sorunsuz çalışır. Uyarılar oyunu etkilemez, konsolda görülebilir.
- Üç yeni TRELLIS aracı için ayrı gerçek-zamanlı tam tur atılmadı; fizik/ivme, tork dağılımı, tekerlek dönüşü/direksiyon, canlı geçiş ve gerçek pencere showroom/sürüş görüntüleriyle doğrulandı. Tam tur regresyonu GTP üzerinde `tests/lap_driver.tscn` ile yapıldı (118.653 s, 0 ihlal).
- Android APK/cihaz testi bu turda yapılmadı.
