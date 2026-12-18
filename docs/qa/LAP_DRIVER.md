# Otomatik Temiz Tur Sürücüsü — `tests/lap_driver` (Tur 3 baseline)

- Tarih: 2026-12-18 (Europe/Istanbul), QA Tur 3
- Worktree / dal: `default-workspace/wt-qa`, `gelistirme/qa`; baseline `edff1f9` (`main` = `f81851c` + plan)
- Dosyalar: [`tests/lap_driver.gd`](../../tests/lap_driver.gd), [`tests/lap_driver.tscn`](../../tests/lap_driver.tscn)
- Üretim kodu değiştirilmedi. Sürücü gerçek `scenes/main.tscn` + `PrototypeCar` fiziği + `main.gd` yarış yönetmeni ile çalışır; yalnızca oyuncuyla aynı giriş yolunu kullanır:
  `Input.action_press("throttle"/"brake"/"steer_left"/"steer_right", strength)` (otomatik vites, TC/ABS varsayılan açık).

## 1. Sonuç özeti

| Koşum | Ortam | Fizik adımı | Tur süresi (oyun içi) | Duvar süresi | Maks hız | Ort. hız | Maks yanal | Maks yanal sapma | Sonuç |
| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| **120 Hz gerçek zaman (AUTHORITATIVE)** | Gerçek pencere 1600×900, `godot_run_project(scene="tests/lap_driver.tscn", port=9106)`, `time_scale=1.0` | `dt=0.008333 s` (120 Hz), 17,564 adım | **146.361 s** | **146.37 s** | 172.9 km/h | 143.2 km/h | 1.79 g | 4.54 m | **PASS** — `official_valid=true` |
| 60 Hz hızlandırılmış | Headless (`godot_run_headless`), `time_scale=2.0` | `dt=0.016667 s` (60 Hz), 8,787 adım | 146.421 s | 73.22 s | 172.9 km/h | 143.1 km/h | 1.81 g | 4.43 m | PASS — `official_valid=true` |
| 30 Hz hızlandırılmış | Headless (`godot_run_headless`), `time_scale=4.0` | `dt=0.033333 s` (30 Hz), 4,491 adım | 149.630 s | 37.41 s | 170.6 km/h | 140.1 km/h | 2.35 g | 4.12 m | PASS — `official_valid=true` |

**Kriterler (üçü de sağlandı):** `main.gd` turu tamamladı (`current_lap` 1→2, `last_lap_time == best_lap_time == tur süresi`, mesaj `YENİ TUR REKORU`); sürücü gözlemi boyunca `lap_invalid` hiç `true` olmadı; her fizik karesinde `RigidBody3D.get_colliding_bodies()` boş (duvar/engel teması 0); dört teker her karede temas halinde ve yüzey yalnızca `asphalt`; pit yolu hiç tetiklenmedi (`in_pit_lane=false`, `pit_stops=0`).

### 120 Hz gerçek zaman — ham sonuç satırları
```
LAP_RESULT status=PASS reason=lap_completed lap_time=146.361 s official_valid=true max_speed=172.9 km/h avg_speed=143.2 km/h max_lat_g=1.79 max_long_g=1.09 max_lateral_offset=4.54 m mean_lateral_offset=-0.31 m
LAP_RESULT invalid_seen=false invalid_reason="" invalid_at=-1.00 s invalid_info=[] lap_invalid_now=false message="YENİ TUR REKORU"
LAP_RESULT collisions: wall_contact_ticks=0 bodies={  } first=[] wheel_off_surface_ticks=0 all_wheels_off_ticks=0 partial_contact_ticks=0 min_contacts=4 surface_counts={ "asphalt": 70256 }
LAP_RESULT director: current_lap=2 last_lap_time=146.361 best_lap_time=146.361 current_lap_time=0.00 phase=3 race_active=true in_pit_lane=false pit_stops=0
LAP_RESULT timing: physics_ticks=17564 mean_physics_delta=0.008333 sim_time=146.37 s wall_time=146.37 s time_scale=1.00 end_idx=0 end_pos=(0.0, 0.5, 0.6) end_speed=172.0 km/h
```
- `wall_time=146.37 s` ve `sim_time=146.37 s` birebir → gerçek zamanlı 120 Hz doğrulaması; fizik bütçesi korunmuş, `time_scale` 1.0.
- `surface_counts asphalt=70256`: 17,564 fizik adımı × 4 teker = 70,256 teker-temas örneğinin tamamı asfalt (kerb bile kullanılmadı).
- `max_lateral_offset=4.54 m` (merkez çizgisinden; pist yarı genişliği 5.8 m, araç yarı genişliği ~0.93 m → tekerler asfaltta kaldı).
- `max_lat_g=1.79 g`, `max_long_g=1.09 g`: sürüşün gerçek tepe yanal/boyuna ivmeleri (çarpışma kaynaklı clamp değil; çarpışma yok).
- Ham log: [`docs/qa/LAP_DRIVER_120HZ_RAW.txt`](LAP_DRIVER_120HZ_RAW.txt) (23.2 KB; 2 sn'de bir tüm telemetri + `LAP_TELEMETRY` örnekleri).

### 60 Hz / 30 Hz hızlandırılmış koşumlar (regresyon için hızlı)
```
[time_scale=2.0, headless]
LAP_RESULT status=PASS lap_time=146.421 s official_valid=true max_speed=172.9 km/h avg_speed=143.1 km/h max_lat_g=1.81 max_long_g=1.05 max_lateral_offset=4.43 m
LAP_RESULT invalid_seen=false ... collisions: wall_contact_ticks=0 ... wheel_off_surface_ticks=0 all_wheels_off_ticks=0 partial_contact_ticks=0 min_contacts=4 surface_counts={ "asphalt": 35148 }
LAP_RESULT timing: physics_ticks=8787 mean_physics_delta=0.016667 sim_time=146.45 s wall_time=73.22 s time_scale=2.00
```
- Ham log: [`docs/qa/LAP_DRIVER_TS2_RAW.txt`](LAP_DRIVER_TS2_RAW.txt).
- 30 Hz koşumu: PASS, 149.630 s oyun içi / 37.41 s duvar, `mean_physics_delta=0.033333`, `wall_contact_ticks=0`, `invalid_seen=false`, `asphalt=17964`; ham log [`docs/qa/LAP_DRIVER_TS4_RAW.txt`](LAP_DRIVER_TS4_RAW.txt).

> **Hızlandırma uyarısı:** Bu Godot 4.7.2 + proje ayarında `Engine.time_scale > 1` fizik adımını daha sık çalıştırmıyor; `_physics_process` delta'sını ölçekliyor (time_scale=2 → dt=1/60, time_scale=4 → dt=1/30, adım sayısı 17,564 → 8,787 → 4,491). Yani hızlandırılmış koşumlar 120 Hz fiziğin birebir aynısı değildir; 30 Hz'de araç daha az kararlı (max_lat_g 2.35 g, tur 3.3 s daha yavaş). Bu nedenle **hızlı regresyon için 60 Hz (time_scale=2, ~73 s) veya 30 Hz (time_scale=4, ~37 s) kullanılabilir; nihai kanıt 120 Hz gerçek zamanlı koşumdur.**

### Komutlar
- **120 Hz gerçek zaman (önerilen nihai kanıt):** `godot_run_project(project_path=".../wt-qa", scene="tests/lap_driver.tscn", port=9106)` — sürücü `TIME_SCALE := 1.0` ile ~146 s duvar süresinde kendiliğinden çıkar. `godot_run_headless` tool wrapper'ı 130 s'de kestiği için 120 Hz tur tek headless çağrıya sığmaz; gerçek pencere kullanılır (pencere başka ajanlarca ezilmemeli).
- Doğrudan CLI (worktree dışından): `C:\Tools\Godot\4.7.2\godot.exe --path "<wt-qa>" res://tests/lap_driver.tscn` (worktree'nin `project.godot`'unda `McpInteractionServer` yoksa etkileşim sunucusu başlamaz; sürücü yine de çalışır).
- **Hızlı headless:** `tests/lap_driver.gd` içindeki `TIME_SCALE` sabitini geçici olarak `2.0` (60 Hz, ~73 s) veya `4.0` (30 Hz, ~37 s) yapıp `godot_run_headless(project_path=wt-qa, scene="tests/lap_driver.tscn", timeout_ms=115000|60000)`. Komutta kullanıcı argümanı geçirilemediği için sabit düzenlenir; commit'te varsayılan `1.0`'dır.
- Çıkış kodu: PASS=0, FAIL=1. Sürücü `LAP_RESULT ...` satırlarını ve 2 sn'lik telemetriyi stdout'a basar; ayrıca `user://qa_lap_driver_live.txt` dosyasına yazar. `user://flyby_records.cfg` koşum öncesi yedeklenip sonra geri yüklenir (test kullanıcı rekorunu bırakmaz; koşum sonrası dosyanın oluşmadığı doğrulandı).

## 2. Sürücü tasarımı

- **Direksiyon — pure pursuit:** Merkez çizgisi üzerinde `L = clamp(7.0 + 0.40·v, 7.0, 28.0) m` ilerideki hedef noktaya (segment üzerinde enterpolasyonlu) yönelme açısı `α`; eğrilik `κ = 2·sin(α)/L`; istenen teker açısı `δ = atan(2.76·κ)`; normalize `steer = clamp((δ/limit(v))·1.0, -1, 1)`, `limit(v)=deg_to_rad(lerp(28°, 5.2°, (min(v,75)/75)^0.60))` (araçtaki gerçek direksiyon limitiyle aynı). `steer>0` → `steer_left`, `steer<0` → `steer_right` (car.gd:365-369, 390-418 ile uyumlu).
- **Hız profili — eğrilik tabanlı:** Tangent açılarından `k_i = dθ/ds` (sarım ±π), ±2 örnek moving-average ile 2 geçiş yumuşatma. Viraj limiti: `v_i = min(V_MAX, sqrt(A_LAT_BASE / max(|k_i| − A_LAT_DF, ε)))`, `A_LAT_BASE=13.5 m/s²`, `A_LAT_DF=0.0025`, `V_MAX=82 m/s` (~295 km/h), taban `V_MIN=7 m/s`. Ardından kapalı döngüde 3 kez geriye doğru frenleme geçişi: `v_i ← min(v_i, sqrt(v_{i+1}² + 2·A_BRAKE·ds))`, `A_BRAKE=9.5 m/s²`. Baseline'da en yavaş profil noktaları: T1 içi idx 394 (51.4 km/h), Roggia idx 929 (53.0 km/h) / idx 918 (55.2 km/h), T1 girişi idx 386 (63.7 km/h), Ascari idx 1861 (70.3 km/h).
- **Gaz/fren:** `err = v_ref − v`. `err>0` → `throttle = clamp(0.22 + 0.55·err, 0, 1)`; `−0.6 ≤ err ≤ 0` → sabit tutma gazı 0.16; `err < −0.6` → `brake = clamp((−err−0.6)·0.34 + 0.08, 0, 1)`, gaz 0. Girdiler her fizik adımında `Input.action_press` ile yazılır; `_finalize`'da tüm eylemler bırakılır.
- **İzleme:** `closest_index` pencere 30 ile ilerleme indeksi; sürücü `main._start_session()` sonrası 40 fizik adımı askıda oturma (kontrol kilitli) bekler, `_begin_race()` çağırır; tur tamamlanmasını `main.current_lap > 1` ile yakalar. Her adımda `lap_invalid` geçişi, `get_colliding_bodies()`, teker temas/yüzey, hız, ivme, yanal sapma kaydedilir; ilk ihlalde erken çıkar (hızlı teşhis).
- **Kapsam sınırı:** Bu bir "temiz tur atan" güvenli sürücüdür; yarış çizgisi optimizasyonu yapmaz (merkez çizgisi + pure pursuit'ün doğal iç kesme payı; maks 4.54 m sapma). Baseline'da tur süresi 146.4 s'dir; üretimde lineer sönümleme düzeltilip araç hızlandıktan sonra süre kısalacak, `V_MAX`/ivme limitleri yeniden ayarlanmalıdır (regresyon eşiği olarak mutlak süre değil "PASS + geçerli tur + 0 ihlal" kullanılmalı).

## 3. Örnek telemetri (120 Hz gerçek zaman koşumundan)

| t (s) | hız (km/h) | idx | vites | yanal sapma (m) | anlık yanal g | gaz | fren |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 0.00 | 0.0 | 2889 | 1 | 0.00 | — | 1.00 | 0.00 |
| 6.02 | 141.0 | 63 | 3 | 0.00 | 0.00 | 1.00 | 0.00 |
| 12.03 | 166.0 | 193 | 4 | 0.00 | 0.00 | 1.00 | 0.00 |
| 18.03 | 168.0 | 334 | 4 | 0.01 | −0.06 | 0.16 | 0.00 |
| 24.03 | 87.0 | 412 | 2 | 0.53 | 0.25 | 1.00 | 0.00 |
| 30.03 | 156.0 | 523 | 4 | −0.42 | 0.28 | 1.00 | 0.00 |
| 42.03 | 171.0 | 800 | 4 | −0.29 | 0.22 | 1.00 | 0.00 |
| 48.03 | 61.0 | 918 | 2 | −0.62 | −1.44 | 0.00 | 0.47 |
| 60.03 | 110.0 | 1102 | 4 | −3.60 | 1.57 | 0.00 | 0.15 |
| 84.05 | 172.0 | 1582 | 4 | 0.10 | −0.08 | 1.00 | 0.00 |
| 96.06 | 89.0 | 1852 | 4 | 1.19 | −1.03 | 1.00 | 0.00 |
| 102.06 | 107.0 | 1926 | 3 | 2.15 | −1.03 | 1.00 | 0.00 |
| 126.06 | 130.0 | 2443 | 4 | −4.07 | 1.40 | 1.00 | 0.00 |
| 144.06 | 172.0 | 2842 | 4 | 0.00 | 0.00 | 1.00 | 0.00 |

Tam örnek listesi (26 örnek) `LAP_TELEMETRY samples=[...]` satırında; ham log dosyasında 2 sn'lik tüm fizik telemetrisi vardır. 30 Hz / 60 Hz koşumlarında örnekler benzerdir (60 Hz: t=6.0 140 km/h, t=22.1 idx 393 v≈63.7 km/h fren 0.84, t=48.3 idx 920 v≈57 km/h, t=90.6 v≈173 km/h; 30 Hz: t=8.1 146 km/h, t=24.2 idx 401 v≈62 km/h, t=60.6 idx 1080 v≈104 km/h, t=90.9 v≈170 km/h).

## 4. Baseline fizik bulgusu — araç ~170–173 km/h'te tavan yapıyor (lead'e iletildi)

- Gözlem: Ana düzlükte tam gaz ve düz vites 4'te hız 168→170.2→170.5→172.9 km/h asimptotuna oturuyor; 5. ve 6. vitese hiç geçilmiyor (rpm ~7,130–7,190). Motor torku ~570 Nm, toplam oran 5.265 → tekerlek itişi ~7.7 kN beklenirken net ivme ~0.
- Kök neden: `scripts/vehicle/car.gd:166` `linear_damp = 0.02` + Godot varsayılan proje lineer sönümü (`physics/3d/default_linear_damp = 0.1`, project.godot'da ayrıca set edilmemiş) = **0.12 s⁻¹** toplam. 47 m/s'te bu ~**5.6 kN** geri çekme kuvveti demek; aero drag (`car.gd:667-678`, ölçülen `drag_force` ≈ 1.27 kN) yanında baskın.
- Kanıt ([`tests/vehicle_force_probe.gd`](../../tests/vehicle_force_probe.gd), 120 Hz): vites geçişi sırasında motor torku 0 iken (t≈4.06 s, v=114.6 km/h=31.8 m/s) yavaşlama **−4.38 m/s²** ölçüldü. Hesap: aero drag 0.5635·31.8²≈570 N + lineer sönüm 0.12·31.8·1000≈3,816 N = 4,386 N → −4.39 m/s²; birebir uyum. 170.5 km/h'te denge: itiş ~7.7 kN − drag ~1.27 kN − sönüm ~5.68 kN ≈ 0.75 kN (lastik yuvarlanma + aktarma kaybı ile sıfırlanır).
- Sonuç: baseline'da Monza (5,793 m) turu 120 Hz'de 146.36 s sürüyor; 100–130 s aralığı bu sönümleme ile fiziken mümkün değil (170 km/h sabit hızla bile 122.3 s). Lead bu bulguyu araçlar ajanına iletti ve `linear_damp` düzeltmesi yolda. Düzeltmeden sonra `lap_driver` turu daha kısa sürecek; regresyon eşiği mutlak süreye değil geçerlilik + ihlalsizliğe bağlanmalı, süre ayrıca raporlanmalı.

## 5. Bilinen sınırlar / dürüstlük notları
- 120 Hz AUTHORITATIVE koşum gerçek pencerede (1600×900, GL Compatibility) yapıldı; `time_scale=1.0`, `sim_time == wall_time`. Etkileşim sunucusu (godot_run_project enjeksiyonu) o koşumda aktifti; commit öncesi temizlendi.
- 60 Hz ve 30 Hz koşumları hızlandırılmıştır ve fizik adımı 120 Hz'den farklıdır; yalnız hızlı regresyon/teşhis içindir. 120 Hz dışındaki sonuçlar "gerçek zaman" diye raporlanmamalıdır.
- Sürücü `race_active`, pit/ters yön/pist dışı kurallarını devre dışı bırakmaz; aksine `main.gd`'nin gerçek denetimini test eder. `main._begin_race()` çağrısı gerçek yarış başlangıcıdır; sürücü `main._track_index` alanını yalnızca okur.
- Sürücü ilk ihlalde erken çıkar; negatif testlerde (duvara çarpma, pist dışı) FAIL üretir, ancak bu baseline'da tetiklenmediği için yalnız temiz tur yolu kanıtlanmıştır.
