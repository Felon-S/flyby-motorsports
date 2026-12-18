# Flyby Motorsports — Entegrasyon Sonrası Performans Ölçümü (`PERF_AFTER`)

- Ölçüm tarihi: **2026-12-18 12:35:05–12:38:12** (Europe/Istanbul; makine saati UTC+3)
- Worktree / dal: `default-workspace/wt-qa`, `gelistirme/qa`
- Ölçülen commit: **`af98f3f`** (`git merge main` c8b6550 üzerine fast-forward, çakışma yok; tüm dallar birleşik: arayüz, görsel final, modlar, ses, profil, araçlar 5 araç, QA)
- Baseline: **`f81851c`** (Tur 2 sonu; `docs/qa/baseline_snapshot/perf_baseline.json` kopyası ile çalışma dosyası hash'i birebir aynı; baseline dosyaları değiştirilmedi)
- Motor: Godot **4.7.2-stable**, **GL Compatibility / opengl3**, DisplayServer Windows
- Donanım: AMD Ryzen 5 240 (12 mantıksal işlemci), NVIDIA GeForce RTX 5060 Laptop GPU (sürücü 621.24, 8151 MiB VRAM), 23.3 GB RAM
- Gerçek pencere: **1600×900**, viewport **1600×900**, **VSync açık** (dokuz koşunun dokuzunda da `vsync_mode=1`; project ayarı `display/window/vsync/vsync_mode=1`)
- Ölçüm aracı: [`tests/perf_probe_after.gd`](../../tests/perf_probe_after.gd) + [`tests/perf_probe_after.tscn`](../../tests/perf_probe_after.tscn) — baseline `perf_probe.gd`'nin test-only kopyası; çıktı hedefleri `perf_after.json`, `perf_after_raw.txt`, `_perf_after_live.txt`; oturum `after-af98f3f-20261218`. Üretim kodu (`scripts/**`, `project.godot` içeriği) değiştirilmedi.

## 1. Özet karar

| Soru | Sonuç |
| --- | --- |
| 9/9 koşu tamamlandı mı? | **Evet** — kalite 0/1/2 × menü / yarış düzü / Parabolica; `complete: true`, her hücre 180–181 kare |
| FPS düşüşü var mı? | **VSync tavanında ölçülebilir düşüş yok.** Ortalama FPS 9/9 hücrede 60.00–60.01 (baseline 59.85–60.01). Minimum anlık FPS 53.96–58.48 (baseline 41.60–58.93); p05 59.05–59.43 (baseline 58.56–59.50); p95 kare süresi 16.822–16.935 ms (baseline 16.806–17.073 ms). En uzun tek kare 18.53 ms (q0 menü) — baseline'daki 24.04 ms'lik q0 düz sıçraması tekrarlamadı. |
| Draw call regresyonu var mı? | **Kalite 1 ve 2'de belirgin artış var.** Menüde 376.6→501.1 (+%33.1, q1) ve 369.4→572.2 (+%54.9, q2); düzde 442.8→494.6 (+%11.7, q1) ve 442.6→542.3 (+%22.5, q2); Parabolica'da 173→185 (+%6.9, q1) ve 176→209 (+%18.8, q2). q0 düz neredeyse aynı (437.9→441.1, +%0.7), q0 viraj daha düşük (173→164, -%5.2); q2 menü 614 maksimum draw ile yeni tepe. |
| Üçgen regresyonu var mı? | **Kaliteye bağlı iki zıt yön var.** q0 baseline'a göre çok daha hafif (menü 579,231→347,321 −%40.0; düz 474,657→278,049 −%41.4; viraj 445,451→193,117 −%56.6). q1/q2'de menü ve düz ağırlaştı: q1 menü +%25.9, q1 düz +%30.7; q2 menü 611,050→1,010,179 (+%65.3), q2 düz 516,008→925,986 (+%79.5). Virajda q1 neredeyse aynı (+%0.9), q2 +%20.1. |
| Bellek regresyonu var mı? | **Evet, istisnasız tüm hücrelerde.** Statik bellek baseline 95.62–100.02 MiB → after 109.01–116.19 MiB; hücre başına **+13.39 … +16.33 MiB** (+%13.5 … +%16.7). Düğüm sayısı +116…+126 (1013–1021 → 1129–1138.8), nesne sayısı 3,642–3,832 → 4,102–4,318. |
| Fizik süresi? | Bütçenin çok altında: ortalama 0.547–0.908 ms (baseline 0.492–1.081), p95 0.656–1.812 ms (baseline 0.549–1.820). 120 Hz bütçesi 8.33 ms. Tek dikkat çeken ölçüm q0 menü p95 1.812 ms (baseline 0.618); ortalama 0.757 ms ve mutlak değer küçük — tekrarlanmalı. |
| Headroom (VSync kapalı) ölçüldü mü? | **Hayır.** VSync açık olduğu için FPS tavanı 60; asıl GPU başlık payı bilinmiyor. Draw/üçgen artışı FPS'e yansımadı ama düşük güçlü GPU'larda risk yaratabilir. |

**Yorum:** Entegrasyon sonrası sürüm bu makinede (RTX 5060 Laptop, 1600×900, GL Compatibility, VSync) hâlâ 60 FPS'e kilitli ve kare zamanlaması baseline'dan kötü değil. Ancak bu durum "maliyet aynı" demek değil: **kalite 1/2'de çizim yükü (draw + üçgen) ve tüm koşullarda statik bellek belirgin arttı**. Özellikle kalite 2 menü (1.01M üçgen, 572 draw ort./614 maks.) ve kalite 2 yarış düzü (926k üçgen, 542 draw) yeni ağır hücreler. Kalite 0 ise bilinçli olarak hafiflemiş görünüyor (üçgen −%40…−%57) fakat bellek artışından o da muaf değil. Ayrıntılı regresyon listesi §5'te.

## 2. Ölçüm koşulları ve ortam

- **Chrome:** Ölçüm öncesi kontrolte Chrome süreci **yok** (0 süreç). Baseline ölçümleri sırasında Chrome arka planda 11 süreç, ~1.116 GB çalışma seti ile açıktı. Bu, after lehine (daha az arka plan yükü) bir ortam farkıdır; FPS'in düşmemesi kısmen bundan kaynaklanabilir. Draw/üçgen/statik bellek için Chrome etkisizdir.
- **GPU:** Ölçüm öncesi `nvidia-smi`: RTX 5060 Laptop GPU, kullanımda görünen VRAM 0 MiB (idle), toplam 8151 MiB, GPU kullanımı %0, sıcaklık ~42 °C, sürücü 621.24. Koşu başına VRAM ölçülmedi.
- **Diğer süreçler:** Ortamda DSH/ide bağımlı birkaç Node/Python süreci vardı (~50–107 MB working set). Lead'in final galeri penceresi ölçümler bittikten **sonra** açıldı; ölçümler sırasında başka Godot oyun penceresi yoktu (`Get-Process godot` = 0; yalnız `godot-ai.exe` servisleri).
- **Import önbelleği (kritik tekrarlanabilirlik notu):** `wt-qa/.godot/imported` merge sonrası 78 eski artefakt içeriyordu; yeni TRELLIS GLB'leri, PBR dokuları, ses ve FX'ler yoktu. İlk `qa_probe` denemesinde tüm bu kaynaklar `Failed loading resource` verdi, TRELLIS modelleri legacy modele düştü. `wt-qa` içindeki 100 `.import` meta dosyasının tamamının `flyby-motorsports` (af98f3f) ile SHA-256 birebir aynı olduğu doğrulandıktan sonra, ana çalışma ağacının `.godot/imported` klasöründen eksik **141 artefakt (59.1 MB)** yalnız `wt-qa/.godot/imported` içine kopyalandı (izlenmeyen türetilmiş önbellek; üretim dosyası değil). Sonrasında probe'larda eksik kaynak hatası kalmadı. Kopyalanan bazı `.scn` dosyalarında `invalid UID ... using text path instead` uyarıları çıkmaktadır (TRELLIS webp alt kaynakları); kaynak metin yoluyla yüklendi, `qa_araclar_probe` 5 aracı da `legacy=false`, `tex=(2048,2048)` doğruladı. **Yeni bir worktree'de ölçümden önce `godot --headless --import` çalıştırılmalı veya eşleşen import önbelleği kullanılmalıdır; aksi halde after sayıları baseline ile kıyaslanamaz.**
- **Baseline dosya güvenliği:** Ölçümden önce tüm baseline dosyaları [`docs/qa/baseline_snapshot/`](baseline_snapshot/) altına yedeklendi. `perf_probe_after` farklı çıktı adları kullanır; `docs/qa/perf_baseline.json` hash'i yedekle aynı kalmıştır.
- **Enjeksiyon:** `godot_run_project` `McpInteractionServer` autoload'unu `wt-qa/project.godot`'a enjekte etti; baseline ile aynı şekilde kök düğüme +1 Node olarak ölçümde aktifti. Commit öncesi enjeksiyon ve `autoload/` dosyaları temizlenir.

### Yöntem
- Dokuz koşu, baseline ile aynı sırayla: `q0 menu → q0 race_straight → q0 race_corner_parabolica → q1 … → q2 …`.
- Probe **resumable** çalışır: her `godot_run_project(project_path=wt-qa, scene="tests/perf_probe_after.tscn", port=9106)` çağrısı yeni bir Godot süreci açar, eksik ilk koşulu ölçer, JSON'a ekler ve `get_tree().quit(0)` ile çıkar. 12:35:05'te başlayıp 9 çağrı ile 12:38:12'de `PERF ALL DONE conditions=9` / `complete=true` elde edildi.
- Her koşulda `scenes/main.tscn` sıfırdan yüklenir; `Settings.quality` main instantiate edilmeden önce set edilir, ölçüm sonunda orijinal değere döndürülür. Probe, seçili aracı ölçüm boyunca **`flyby_gtp`**'ye sabitler (baseline'daki ile aynı araç; çıkışta eski değere döner). `RenderDirector`/`PostFX`/`TrackDressing`/`VehicleFX` yeni sürümde main tarafından eklenir.
- Anlar baseline ile aynı: `menu` (1.5 sn oturduktan sonra), `race_straight` (`idx 70`, progress 0.58, %80 gazla 0.8 sn hızlanma sonrası), `race_corner_parabolica` (`idx 2435`, progress 0.58, duran araç).
- Örnekleme: **0.6 sn ısınma + 3.0 sn** (min 90 kare; fiilen 180–181 kare). Her hücre tek örneklemdir; medyan/varyans için tekrar koşusu yapılmadı.
- Tanımlar baseline [`PERF_BASELINE.md`](PERF_BASELINE.md) §Tanımlar ile aynıdır: `fps.min` en düşük anlık `1/dt`; `fps.p95/p05` anlık FPS dağılımının üst/alt yüzdeliği; `p95 kare` duvar saati kare süresi 95. yüzdelik (ms); draw/nesne/üçgen `RENDER_TOTAL_*` ortalama; statik bellek `MEMORY_STATIC` MiB; fizik `TIME_PHYSICS_PROCESS×1000`.

## 3. Açılış / sahne kurulum süreleri (baseline → after)

| Ölçüm | Baseline (f81851c) | After (af98f3f) | Fark |
| --- | ---: | ---: | ---: |
| Yalnız `RaceTrack` izole kurulum | 629.1 ms | **704.9 ms** | +75.8 ms (+%12.0) |
| `main.tscn` q0: sahne yükleme + instantiate/add_child + ilk kare | 213.6 + 637.9 + 551.7 ms | **333.0 + 930.0 + 258.5 ms** | toplam 1403.2 → 1521.5 ms (+8.4%) |
| `main.tscn` q1: sahne yükleme + instantiate/add_child + ilk kare | 171.1 + 675.0 + 88.2 ms | **332.2 + 945.3 + 75.0 ms** | toplam 934.3 → 1352.5 ms (+44.7%) |
| `main.tscn` q2: sahne yükleme + instantiate/add_child + ilk kare | 298.8 + 1341.2 + 133.1 ms | **309.9 + 968.2 + 85.2 ms** | toplam 1773.1 → 1363.3 ms (−23.1%) |

Notlar: After'da `scene_load_ms` üç kalitede de ~310–333 ms (soğuk ilk çağrı q0 333 ms; baseline'da 171–299 ms dalgalıydı). `instantiate_add_child_ms` after'da kararlı biçimde 930–968 ms; baseline q1'de 675 ms iken belirgin artmış, baseline q2'deki 1341 ms'lik dalgalanma after'da görülmemiştir. İlk kare q0'da 258.5 ms (soğuk shader/ilk kullanım), q1/q2'de 75–85 ms (baseline 88–133 ms). Track-only +%12 yeni pist süsleme/katman kurulumuyla uyumlu; tek ölçüm olduğu için kesin nedensellik iddiası değildir.

## 4. Gerçek pencere sonuçları — baseline vs after (1600×900, VSync açık, GL Compatibility)

### 4.1 FPS ve kare süresi

| Kalite | An | Kare (b→a) | FPS min b→a | FPS ort b→a | FPS p95 b→a | FPS p05 b→a | p95 kare ms b→a | Maks kare ms b→a | Monitör FPS ort/min b→a |
| ---: | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | menü | 181→181 | 58.02→**53.96** | 60.00→60.01 | 60.67→60.72 | 59.34→59.26 | 16.852→16.875 | 17.23→18.53 | 60.00/60.0→60.00/60.0 |
| 0 | yarış düzü | 180→181 | 41.60→**55.89** | 59.85→60.00 | 61.19→60.69 | 58.56→59.43 | 17.073→16.826 | 24.04→17.89 | 58.70/51.0→59.81/59.0 |
| 0 | Parabolica | 181→181 | 53.78→**57.08** | 60.00→60.00 | 60.50→60.67 | 59.48→59.23 | 16.813→16.883 | 18.59→17.52 | 59.25/52.0→59.38/53.0 |
| 1 | menü | 181→180 | 58.17→**58.48** | 60.00→60.00 | 60.81→60.53 | 59.33→59.41 | 16.855→16.822 | 17.19→17.10 | 60.00/60.0→59.67/59.0 |
| 1 | yarış düzü | 181→181 | 57.91→**58.18** | 60.01→60.00 | 61.06→60.86 | 59.00→59.05 | 16.949→16.935 | 17.27→17.19 | 59.29/56.0→58.48/48.0 |
| 1 | Parabolica | 181→181 | 58.76→**56.63** | 60.00→60.00 | 60.49→60.82 | 59.50→59.17 | 16.806→16.900 | 17.02→17.66 | 59.28/50.0→59.65/57.0 |
| 2 | menü | 181→180 | 56.89→**57.59** | 60.00→60.00 | 61.39→60.78 | 58.80→59.29 | 17.006→16.857 | 17.58→17.36 | 59.67/59.0→60.00/60.0 |
| 2 | yarış düzü | 181→180 | 58.93→**58.17** | 60.00→60.00 | 60.64→60.75 | 59.36→59.20 | 16.845→16.874 | 16.97→17.19 | 58.41/44.0→60.00/60.0 |
| 2 | Parabolica | 181→180 | 57.90→**58.42** | 60.00→60.00 | 61.47→60.54 | 58.79→59.39 | 17.010→16.836 | 17.27→17.12 | 60.13/60.0→59.88/59.0 |

`proc` (process ms ortalaması) after: q0 16.639 / 16.235 / 16.176; q1 17.543 / 16.081 / 16.207; q2 17.043 / 16.209 / 16.262 ms (baseline 16.238 / 16.868 / 16.249 / 16.364 / 16.160 / 16.101 / 18.805 / 16.084 / 15.980). Hepsi ~16.7 ms VSync periyoduna yakın; CPU maliyeti göstergesi değil.

### 4.2 Çizim yükü, bellek, fizik

| Kalite | An | Draw ort b→a (Δ%) | Draw maks b→a | Üçgen ort b→a (Δ%) | Statik bellek MiB b→a (Δ) | Nesne ort b→a | Düğüm b→a | Fizik ms ort b→a | Fizik ms p95 b→a |
| ---: | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 0 | menü | 371.4→**435.2** (+%17.2) | 404→**468** | 579,231→**347,321** (−%40.0) | 95.62→**109.01** (+13.39) | 773.4→1855.2 | 1013→1129 | 0.528→0.757 | 0.618→**1.812** |
| 0 | yarış düzü | 437.9→441.1 (+%0.7) | 460→457 | 474,657→**278,049** (−%41.4) | 99.86→**116.19** (+16.33) | 1018.1→1106.4 | 1013→1138.8 | 0.712→0.799 | 1.289→1.322 |
| 0 | Parabolica | 173.0→164.0 (−%5.2) | 173→164 | 445,451→**193,117** (−%56.6) | 99.63→**114.97** (+15.35) | 752.0→788.0 | 1013→1129 | 1.081→0.735 | 1.820→0.929 |
| 1 | menü | 376.6→**501.1** (+%33.1) | 409→**533** | 616,967→**776,797** (+%25.9) | 95.70→**109.19** (+13.48) | 778.6→1921.1 | 1018→1134 | 0.605→0.648 | 0.640→0.790 |
| 1 | yarış düzü | 442.8→**494.6** (+%11.7) | 461→**519** | 511,993→**669,111** (+%30.7) | 99.95→**115.68** (+15.74) | 1023.0→1125.4 | 1018→1134 | 0.711→0.661 | 0.812→0.739 |
| 1 | Parabolica | 173.0→**185.0** (+%6.9) | 173→**185** | 445,451→449,529 (+%0.9) | 99.71→**115.16** (+15.45) | 752.0→809.0 | 1018→1134 | 0.492→0.628 | 0.549→0.656 |
| 2 | menü | 369.4→**572.2** (+%54.9) | 404→**614** | 611,050→**1,010,179** (+%65.3) | 95.77→**109.39** (+13.62) | 771.4→1992.2 | 1021→1137 | 0.992→0.908 | 1.144→1.532 |
| 2 | yarış düzü | 442.6→**542.3** (+%22.5) | 461→**567** | 516,008→**925,986** (+%79.5) | 100.02→**115.88** (+15.86) | 1022.8→1173.1 | 1021→1137 | 0.610→0.635 | 1.311→0.670 |
| 2 | Parabolica | 176.0→**209.0** (+%18.8) | 176→**209** | 502,475→**603,429** (+%20.1) | 99.78→**115.37** (+15.58) | 755.0→833.0 | 1021→1137 | 1.044→0.547 | 1.085→0.690 |

Ek göstergeler (after): `OBJECT_COUNT` 4102 (q0 menü) – 4318 (q0 düz) (baseline 3642–3832); `OBJECT_NODE_COUNT` 1129 (q0) / 1134 (q1) / 1137 (q2) (baseline 1013 / 1018 / 1021). Monitör FPS ort. 58.48–60.00, min 48–60 (q1 düz min 48 baseline 56'nın altında; duvar saati FPS istatistikleri bu düşüşü göstermiyor — monitör örnekleme gürültüsü olarak not edildi). Ölçüm sırasında araç hızları: menü 0.2 km/h; düz **127.7–128.4 km/h** (baseline ~110.8–111.0); Parabolica 0.2 km/h.

## 5. Yorum ve regresyon değerlendirmesi

### 5.1 FPS / kare zamanlaması
- Dokuz hücrenin dokuzunda ortalama FPS **60.00–60.01**; VSync tavanına tam oturuyor. Baseline'da yalnız q0 düz 59.85 idi (tek 24 ms'lik kare yüzünden); after'da bu sıçrama yok (maks kare 17.89 ms).
- **Min anlık FPS** bazı hücrelerde after aleyhine: q0 menü 58.02→53.96 (−4.06; 18.53 ms'lik tek kare), q1 Parabolica 58.76→56.63 (−2.13; 17.66 ms), q2 düz 58.93→58.17 (−0.76; 17.19 ms). Buna karşılık q0 düz 41.60→55.89 (+14.29) ve q0 Parabolica 53.78→57.08 (+3.30) belirgin iyileşti. After'ın en düşük min değeri 53.96, baseline'ın 41.60'ının çok üzerinde.
- **p05 ve p95 kare süresi** neredeyse aynı: p05 farkı −0.33…+0.87 FPS; p95 kare süresi farkı −0.247…+0.094 ms (tümü 16.82–16.94 ms bandında). q1/q2'de Parabolica ve q2 düzde p95 kare after lehine 0.03–0.17 ms daha iyi; q0 menü ve q1 Parabolica'da 0.02–0.09 ms daha kötü. 3 saniyelik tek örneklemde bu farklar tek karelik dalgalanma düzeyindedir.
- **Sonuç:** Ölçülebilir FPS regresyonu yok; kare zamanlaması stabil. Ancak VSync tavanı nedeniyle bu, GPU'nun rahat olduğunu kanıtlamaz. Özellikle q2'de draw +%55 ve üçgen +%65–80 artmışken 60 FPS'te kalınması RTX 5060'ın bu yükü hâlâ rahat kaldırdığını gösterir; entegre GPU / mobil hedef için VSync kapalı headroom ve daha uzun süreli test önerilir.

### 5.2 Draw call ve üçgen — net kaynak regresyonları
- **Kalite 1:** Menüde draw +%33.1 (501.1 ort., 533 maks.), üçgen +%25.9 (777k); düzde draw +%11.7 (494.6 ort., 519 maks.), üçgen +%30.7 (669k); Parabolica'da draw +%6.9 (185) fakat üçgen neredeyse aynı (449.5k, +%0.9). Menü ve düz yeni görsel katmanlardan (sky/PBR/post-fx/pist süsleme/ışıklandırma) belirgin etkilenmiş; Parabolica'daki artış çoğunlukla draw call tarafında.
- **Kalite 2:** En ağır regresyonlar burada. Menü draw 369.4→572.2 (+%54.9; maks. 404→614, yeni tepe), üçgen 611k→1.01M (+%65.3); düz draw 442.6→542.3 (+%22.5; maks 461→567), üçgen 516k→926k (+%79.5); Parabolica draw 176→209 (+%18.8), üçgen 502k→603k (+%20.1). `render_director.gd` kalite 2'de 4-split gölge (4096 atlas, 230 m) + bloom/glow bütçesi + tam post-fx kullanıyor; kalite 1'de 2-split/2048 atlas; kalite 0'da güneş gölgesi kapalı ve bloom/chroma sıfır (kod: `render_director.gd:310-326, 374-385`). Ölçülen sıçrama bu kalite kademeleriyle tutarlıdır; kesin nedensellik ayrı bir A/B profillemesi gerektirir.
- **Kalite 0:** Baseline'a göre üçgen yükü %40–57 azaldı; draw q0 menüde +%17.2 (371→435) fakat düz +%0.7 ve Parabolica −%5.2. Yani düşük kalite bilinçli olarak hafifletilmiş; yine de menüde draw call artışı ve tüm hücrelerde bellek artışı var. q0 menünün nesne sayısı 773→1855 (+%140) da dikkat çekici; yeni katmanlar kalite 0'da da düğüm/nesne oluşturuyor.
- **Karşılaştırma uyarısı (düz anı):** Probe aynı prosedürü uyguluyor (idx 70, progress 0.58, 0.8 sn %80 gaz), ancak yeni fizikle araç aynı sürede 110.8 km/h yerine **127.7–128.4 km/h**'e ulaşıyor ve ölçüm boyunca daha ilerideki bir pist kesitini görüntülüyor. Bu nedenle düz hücresi geometrik olarak birebir aynı kamera konumu değildir; q0 düzde üçgenin baseline'ın çok altında çıkması (278k vs 475k) kısmen farklı görüş alanından olabilir. Menü ve Parabolica duran/aynı konumdur; q1/q2 menü ve Parabolica'daki draw/üçgen artışı bu confounder'dan bağımsızdır.

### 5.3 Statik bellek
- Dokuz hücrenin tamamında **+13.39 … +16.33 MiB** artış (95.6–100.0 → 109.0–116.2 MiB). Artış kaliteye neredeyse duyarsız (q0 +13.4–16.3, q1 +13.5–15.7, q2 +13.6–15.9 MiB); bu, yeni ses akışları (müzik/ambiyans/rain/wind), shader/post-fx kaynakları, TRELLIS model önbelleği ve yeni düğüm/nesnelerin kalite 0'da da yüklenmesiyle açıklanabilir. Bu bir sızıntı kanıtı değildir (her koşu yeni süreç, 3 sn örneklem); yalnızca **kalıcı taban maliyet artışıdır**. Nesne sayısı 3,642–3,832 → 4,102–4,318 (+%8–15), düğüm +116–126; menüde nesne neredeyse iki katına çıkmıştır (q2 771→1992, +%158) — yeni menü/Pist süsleme nesneleri. Mobil/8 GB sınıfı cihazlarda bu taban artışı ayrıca izlenmelidir.

### 5.4 Fizik
- Ortalama fizik süresi 0.547–0.908 ms; p95 0.656–1.812 ms. q0 düz (0.799 vs 0.712), q1 Parabolica (0.628 vs 0.492), q0 menü (0.757 vs 0.528; p95 1.812 vs 0.618) ve q1/q2 bazı hücrelerde baseline üstünde; q0 Parabolica (0.735 vs 1.081), q2 Parabolica (0.547 vs 1.044), q2 menü ve q1 düz ise daha düşük. Tamamı 120 Hz bütçesinin (8.33 ms) çok altında; **fizik regresyonu yok**, q0 menü p95'i tek örnek/arka plan olabilir, tekrarında izlenmeli.

### 5.5 Risk / öneri listesi (QA)
1. **Yüksek öncelik:** q2 menü/düz çizim yükü (draw +%55/+%22, üçgen +%65/+%80). Düşük güçlü GPU'lar için VSync kapalı headroom testi ve kalite 2 gölge/post-fx bütçe ayarı (örn. menüde gölge atlası/pist süsleme LOD'u) önerilir.
2. **Orta:** Kalite 1 menü/düzde draw +%33/+%12 ve üçgen +%26/+%31; varsayılan kalite 1 ise orta seviye donanımda dikkat.
3. **Orta:** +13–16 MiB statik bellek tabanı ve +116–126 düğüm; belleğin kalite 0'da düşmemesi beklenmedik; gerekirse kalite 0'da yeni katmanları kapatma seçeneği.
4. **Düşük:** q0 menü p95 fizik 1.812 ms anomali gibi; aynı koşulu 3 tekrarla doğrula.
5. **Süreç:** Yeni worktree'de import önbelleği hazırlanmadan yapılan ölçümler yanıltıcıdır (TRELLIS modelleri legacy'ye düşer). CI/QA için `--headless --import` adımı zorunlu olmalı.

## 6. Dürüstlük notları / sınırlar
- VSync açık olduğu için **GPU headroom'u ve VSync kapalı FPS ölçülmedi**; "60 FPS'te kaldı" ifadesi başlık payı olduğu anlamına gelmez.
- Baseline **Chrome açıkken** (~1.116 GB, 11 süreç), after **Chrome kapalıyken** alındı. Ayrıca arka plan süreçleri ve saat dilimi aynı olsa da CPU/GPU güç durumu birebir aynı olmayabilir. After lehine bu fark, regresyonları gizlemiş olabilir; draw/üçgen/bellek sayıları bundan bağımsız.
- q0 düz hızı after'da daha yüksek (128 km/h vs 111 km/h); düz hücresi aynı pist konumu değildir. Menü ve Parabolica sahneleri sabittir.
- Her hücre 3.0 sn'lik tek koşudur; p95/min değerleri tek karelik olaylara duyarlıdır. İstatistiksel anlamlılık için 3+ tekrar ve daha uzun örnekleme gerekir.
- Statik bellek `MEMORY_STATIC` süreç içi değerdir; VRAM, GPU sürücü tahsisi, disk/IO veya ısı ölçülmedi. nvidia-smi yalnız ölçüm öncesi boşta okundu.
- Baseline dosyalarına dokunulmadı; `docs/qa/baseline_snapshot/` yalnız yedektir. After probe kopyası da orijinal `perf_probe.gd`'yi değiştirmedi.
- Headless modda GPU sayaçları sahte (draw=0) olduğundan bu rapordaki tüm sayılar gerçek pencereden alınmıştır; headless yalnız probe sağlığı için kullanılmadı bu raporda.
- **Yan etki notu:** `perf_probe_after` (baseline probe gibi) `DriverProfile` yolunu izole etmiyordu; gerçek pencerede `main._start_session()` profili kullandığı için `user://flyby_profile.cfg` oluştu (başlangıçta kullanıcıda yoktu). Ölçüm sonrası bu dosya silindi; sayılara etkisi yoktur. Sonraki `final_window_probe` profil yolunu izole etti. Bu rapordaki 9 koşu, dosya yazımı dışında kullanıcı ayarlarını kalıcı değiştirmedi (`Settings.quality` çıkışta geri yüklendi).
- **Ek gözlem (bu matrisin parçası değil):** Final gerçek pencere sondasında kalite 2 `monza_lmh` yarışında (4 AI grid) kısa 2 s örneklerde ort. FPS 60.66–60.69 kaldı; gündüz/gece/yağmur presetlerinde draw 697–936, üçgen 1.11–1.76M, statik bellek 123.5–126.3 MiB ölçüldü; night/rain'de tek 19.527 ms'lik kare (min 51.21 FPS) görüldü. Ayrıntı: [`FINAL_DOGRULAMA.md`](FINAL_DOGRULAMA.md) §6.

## 7. Ham veri ve tekrar üretme
- After: [`docs/qa/perf_after.json`](perf_after.json) (9/9 koşul, `complete: true`), [`docs/qa/perf_after_raw.txt`](perf_after_raw.txt), canlı log [`docs/qa/_perf_after_live.txt`](_perf_after_live.txt).
- Baseline (değişmedi): [`docs/qa/perf_baseline.json`](perf_baseline.json), [`docs/qa/perf_baseline_raw.txt`](perf_baseline_raw.txt), [`docs/qa/_perf_live.txt`](_perf_live.txt), güvenli kopya [`docs/qa/baseline_snapshot/`](baseline_snapshot/).
- Tekrar üretmek için: `wt-qa/docs/qa/perf_after.json` silinir; `godot_run_project(project_path=".../wt-qa", scene="tests/perf_probe_after.tscn", port=9106)` çağrısı `PERF ALL DONE conditions=9` yazana kadar (her çağrı bir eksik hücre) tekrarlanır. Öncesinde import önbelleğinin güncel olduğundan emin olunur.
- Ölçüm sırasında porte 9106 kullanıldı; her koşu kendi kendine çıktı, arkada asılı Godot süreci bırakılmadı (`Get-Process godot` = 0).
