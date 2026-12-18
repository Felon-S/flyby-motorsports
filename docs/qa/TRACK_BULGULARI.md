# Statik Denetim — Kalan Pist Bulguları + HUD / Dokunmatik / main.gd Taraması

- **Tur 2 güncellemesi (2026-12-18, af98f3f):** A–D bulgularının tamamı entegre son sürümde **hâlâ geçerli**; sayılar baseline ile birebir aynı. Ayrıntı ve Tur 2 çıktısı için §7'ye bakın. (§1–§6 baseline `f81851c` kaydıdır; satır numaraları main birleşmeleriyle kaymış olabilir, bulgu ölçümleri `tests/track_audit.tscn` ile yeniden alınmıştır.)

- Tarih: 2026-12-18 (Europe/Istanbul), QA Tur 3
- Worktree: `default-workspace/wt-qa`, dal `gelistirme/qa`, baseline commit `edff1f9` (main `f81851c` + plan)
- Ölçüm aracı: [`tests/track_audit.tscn`](../../tests/track_audit.tscn) (`tests/track_audit.gd`, salt-okunur; gerçek `scenes/main.tscn` yüklenir, üretim kodu değiştirilmez)
- Komut: `godot_run_headless(project_path=wt-qa, scene="tests/track_audit.tscn", timeout_ms=45000)` → çıkış 0
- **Üretim dosyalarına dokunulmadı**; aşağıdaki patch'ler öneridir, uygulama görsel ajanı / lead'in işidir.

## Özet

| # | Bulgu | Durum | Ölçüm özeti | Önem |
| --- | --- | --- | --- | --- |
| A | Sponsor/marshal tabelaları ters yöne bakıyor | **Doğrulandı** | 12/12 sponsor board `dot(okunabilir yüz, tangent) = +1.0`; 8/8 marshal kulübesi aynı yaw; `Label3D.double_sided` varsayılanı `true` | Düşük-orta (görsel) |
| B | Lastik duvarındaki görsel yığınların bir kısmı çarpışmasız | **Doğrulandı, sanılandan ciddi** | 24 görsel lastik, 12 collider (%50); 12 görselin collider'ı yok; collider aralığı 4.24–8.16 m, çap 0.88 m → 3.4–7.3 m boşluk | Orta (kaçış alanı güvenliği) |
| C | İç bariyerlerin dar virajlarda kendi üstüne katlanması | **Doğrulandı** | 9 katlanmış duvar segmenti: 3 sol (918–919) + 6 sağ (387–388, 926–929); 62 örnekte iç kaydırma yarıçapı < 15.8 m; en dar merkez yarıçapı 12.73 m | Orta (görsel + çarpışma geometrisi) |
| D | Bazı yol yüzeylerinde `generate_normals()` yok | **Doğrulandı** | 8+ SurfaceTool mesh'inde `ARRAY_NORMAL` hiç yok (`normals=0`): RoadMesh, RunoffMesh, GravelTraps, RettifiloEscapeRoadMesh, EscapeOuterApronMesh, GreenRunoffIslandMesh, RoggiaEscapeApronMesh, PitLane, Paddock | Orta (ışıklandırma / yeni shader'lar) |

Ek tarama: `hud.gd`, `touch_controls.gd`, `main.gd` için kanıtlı küçük bulgular raporun sonunda (bölüm 6).

---

## 1. (A) Sponsor ve marshal tabelaları ters yöne bakıyor — DOĞRULANDI

### Kod
- `scripts/track/track.gd:1816-1818`:
  ```gdscript
  func _yaw_facing_track(index: int) -> float:
      var forward := tangents[index]
      return atan2(forward.x, forward.z)
  ```
  Bu yaw, yerel **+Z** eksenini ileri tangent yönüne çevirir: `R_y(yaw) * (0,0,1) = (sin yaw, 0, cos yaw) = normalize(forward)`.
- `track.gd:2054-2070` (`_build_sponsors`): `board.rotation.y = _yaw_facing_track(idx)`; `Label3D` yerel `(0, 1.95, +0.16)` konumunda, yani yazının okunabilir ön yüzü +Z tarafında. Araç +tangent yönünde gelirken tabelanın **arka yüzünü** görür.
- `track.gd:2090` (`_build_marshal_posts`): `hut.rotation.y = _yaw_facing_track(idx)` — aynı yön; kulübenin bayrak direği yerel +X'te, cephe kavramı simetrik olsa da ön yüz ileri bakar.
- `track.gd:1770` (Parabolica ek tribünü) da aynı yardımcıyı kullanıyor; tribün yönü ayrıca görsel olarak doğrulanmalı.

### Ölçüm (gerçek sahne ağacı)
```
AUDIT labels_total=45 sponsor_boards=12
AUDIT sponsor_facing_along_forward=12/12
AUDIT label3d_default_double_sided=true
SPONSOR { "text": "FLYBY", "pos": (153.3, 4.2, -1244.4), "face": (0.71, 0.0, -0.71), "tangent": (0.71, 0.01, -0.71), "dot_face_tangent": 1.0 }
SPONSOR { "text": "MIDNIGHT VELOCITY", "pos": (244.9, 0.9, 384.3), "face": (0.0, 0.0, 1.0), "tangent": (0.0, 0.0, 1.0), "dot_face_tangent": 1.0 }
SPONSOR { "text": "MONZA", "pos": (208.2, 0.4, 743.5), "face": (-0.05, 0.0, 1.0), "tangent": (-0.05, 0.0, 1.0), "dot_face_tangent": 1.0 }
AUDIT marshal_huts=8
MARSHAL { "pos": (271.1, 5.2, -1288.6), "yaw_deg": 122.9, "dot_forward": 1.0 }
MARSHAL { "pos": (24.7, 0.1, 592.5), "yaw_deg": -176.1, "dot_forward": 1.0 }
```
- 12 sponsor board'un 12'sinde etiket ön yüzü tangent ile aynı yönde (`dot = +1.000`).
- 8 marshal kulübesinin 8'inde yerel +Z tangent ile aynı yönde (`dot = +1.000`).
- `Label3D.double_sided` varsayılanı `true` olduğundan yaklaşan araç yazıyı arka yüzden **aynalanmış** görür; ön yüz ise geçen araca bakar. Örnek: `FLYBY` tabelası (153.3, 4.2, −1244.4), yüz normali (0.71, 0, −0.71) = gidiş yönü.

### Somut öneri patch
`track.gd` içine ayrı ve doğru isimli bir yardımcı ekleyip yalnızca tabela/kulübe çağrılarında kullanın (tribün yönünü istemeden çevirmemek için):
```gdscript
func _yaw_facing_oncoming_traffic(index: int) -> float:
    var forward := tangents[index]
    return atan2(-forward.x, -forward.z)   # yerel +Z = -tangent
```
```gdscript
# _build_sponsors (satır ~2054)
var yaw := _yaw_facing_oncoming_traffic(idx)
...
label.double_sided = false      # arka yüzden aynalanmış yazı görünmesin

# _build_marshal_posts (satır ~2090)
hut.rotation.y = _yaw_facing_oncoming_traffic(idx)
```
Beklenen ölçüm (audit sonrası): `sponsor_facing_along_forward=0/12`, `dot_face_tangent = -1.0`; `marshal dot_forward = -1.0`.
Aynı düzeltme `_spawn_braking_board` (track.gd:1400-1417, `yaw := atan2(-fwd.x, -fwd.z)`) ve `_add_trackside_sign` ile karşılaştırılmalı: braking board'lar `atan2(-fwd.x, -fwd.z)` kullanıyor (öndeki arabaya doğru, doğru); PIT IN/OUT tabelaları `-PI*0.5` yaw ile −X'e bakıyor, pist tarafından (+X) okunması için ayrıca yön doğrulaması önerilir.

---

## 2. (B) Lastik duvarı görselleri çarpışmasız — DOĞRULANDI

### Kod
`scripts/track/track.gd:878-915` (`_build_escape_tire_wall`):
```gdscript
for k in range(28, wb_pts.size() - 2, 1):
    ...
    var mi := MeshInstance3D.new()      # her k için görsel var
    mi.position = tp
    tire_body.add_child(mi)
    if count % 2 == 0:                  # yalnız çift sıralarda collider
        var cs := CollisionShape3D.new()
        var cyl := CylinderShape3D.new()
        cyl.radius = 0.44
        cyl.height = 0.90
        cs.position = tp
        tire_body.add_child(cs)
    count += 1
```
Collider yalnızca `count % 2 == 0` iken ekleniyor; görsel lastikler her örnekte var. Ayrıca ardışık görseller arasındaki mesafe (2.1–4.1 m) collider çapından (0.88 m) çok büyük.

### Ölçüm
```
AUDIT tirewall visuals=24 colliders=12 coverage_ratio=0.5
AUDIT tirewall_visual_spacing min=2.114 mean=2.986 max=4.079
AUDIT tirewall_visuals_without_own_collider=12 (even=12, odd=12) worst_offset=4.079 m at (-15.98, 0.8, -842.37)
AUDIT tirewall_first=(-15.98, 0.79, -838.29) last=(4.58, 0.9, -895.9)
AUDIT tirewall_collider_spacing min=4.24 max=8.159 collider_radius=0.44 (diameter=0.88)
TIRE_COLLIDER idx=0 visual_idx=0 pos=(-15.98, 0.79, -838.29) r=0.44
TIRE_COLLIDER idx=1 visual_idx=2 pos=(-15.98, 0.81, -846.44) r=0.44
TIRE_COLLIDER idx=2 visual_idx=4 pos=(-15.98, 0.82, -854.6) r=0.44
TIRE_COLLIDER idx=3 visual_idx=6 pos=(-15.98, 0.84, -862.76) r=0.44
TIRE_COLLIDER idx=4 visual_idx=8 pos=(-15.98, 0.85, -870.92) r=0.44
TIRE_COLLIDER idx=5 visual_idx=10 pos=(-15.85, 0.86, -877.45) r=0.44
```
- 24 görsel lastiğin yalnız 12'sinde kendi collider'ı var; tek sıralı (odd) 12 görsel tamamen çarpışmasız. En kötü örnek `(-15.98, 0.80, -842.37)`; en yakın collider 4.079 m uzakta, collider yarıçapı 0.44 m → araç bu görsel yığının içinden geçebilir.
- Collider'lar arası boşluk: min 4.24 m, max 8.16 m; 0.88 m çapında silindirler arasında 3.36–7.28 m çarpışmasız aralık kalıyor. Duvar, "tire barrier" olarak fiziksel süreklilik sağlamıyor; yalnızca noktasal engeller var.
- Not: escape tire wall dışında ayrı bir outer barrier (`EscapeOuterBarrierMesh`) da var; ancak görsel lastik duvarının kendisi araç tarafından geçilebilir durumda.

### Somut öneri patch
Her görsel yığına kendi collider'ı + ardışık yığınlar arasında sürekli bir bariyer segmenti ekleyin:
```gdscript
# _build_escape_tire_wall içinde: count paritesi kaldırılsın
var prev_tp := Vector3.ZERO
var first := true
for k in range(28, wb_pts.size() - 2, 1):
    ...
    var cs := CollisionShape3D.new()
    var cyl := CylinderShape3D.new()
    cyl.radius = 0.46
    cyl.height = 0.90
    cs.shape = cyl
    cs.position = tp
    tire_body.add_child(cs)
    # Görsel yığınlar arası boşluğu kapatan sürekli kutu (çarpışma çizgisi)
    if not first:
        var mid := (prev_tp + tp) * 0.5
        var seg := tp - prev_tp
        var flat := Vector2(seg.x, seg.z)
        if flat.length() > 0.05:
            var box := BoxShape3D.new()
            box.size = Vector3(0.90, 0.90, flat.length() + 0.90)
            var cs2 := CollisionShape3D.new()
            cs2.shape = box
            cs2.position = Vector3(mid.x, 0.44, mid.z)
            cs2.rotation.y = atan2(flat.x, flat.y)   # +Z'yi segment yönüne çevir
            tire_body.add_child(cs2)
    prev_tp = tp
    first = false
    count += 1
```
Not: `tp = p0 + inward*0.52 + UP*0.44`; `CylinderShape3D` varsayılan ekseni Y olduğundan dikey lastik yığını için doğru; kutu da Y düşey eksende kalır. Beklenen ölçüm: `visuals=24, colliders>=24 (+23 kutu)`; `visuals_without_own_collider=0`; collider boşluğu 0 m. Görsel lastiklerin aralığı (min 2.11 m) araç genişliğine göre hâlâ seyrek görünebilir; istenirse `wb_pts` örneklemesi sıklaştırılmalı, ancak sürekli kutu çarpışmayı kapatır.

---

## 3. (C) İç bariyerlerin dar virajlarda kendi üstüne katlanması — DOĞRULANDI

### Kod
`scripts/track/track.gd:602-646` (`_build_walls`): duvar her örnekte merkez çizgisinin sağ/sol normali boyunca sabit `inner_offset = HALF_WIDTH + RUNOFF_WIDTH + extra = 15.8 + extra` kadar kaydırılarak üretiliyor:
```gdscript
var inner_offset_i := HALF_WIDTH + RUNOFF_WIDTH + extra_i   # 15.8 +
...
var bi := centerline[i] + right_vectors[i] * side * inner_offset_i - UP * 0.15
```
Viraj iç tarafında eğrilik yarıçapı `R < inner_offset` olduğunda paralel kaydırma eğrisinin türevi işaret değiştirir (`1 - offset/R < 0`); ardışık duvar noktaları merkez çizgisinin tersi yönde ilerler, kuadlar katlanır ve çakışır. Collision `faces` de aynı katlanmış kuadlardan üretilir (`_quad_faces`, `_add_static_surface`).

### Ölçüm
```
AUDIT wall side=-1.0 inner_face_offset=15.8+extra folded_segments=3 cusp_indices(radius<offset)=22
WALL_FOLD side=-1.0 range=917..919 n=3 mid_i=918 pos=(661.1, 9.6, -1474.0) center_radius=15.29 signed_radius=7.29 seg_dot=-0.116
AUDIT wall side=1.0 inner_face_offset=15.8+extra folded_segments=6 cusp_indices(radius<offset)=40
WALL_FOLD side=1.0 range=387..388 n=2 mid_i=387 pos=(10.2, 0.2, -771.0) center_radius=18.82 signed_radius=8.67 seg_dot=-0.122
WALL_FOLD side=1.0 range=926..929 n=4 mid_i=927 pos=(667.3, 9.6, -1490.6) center_radius=15.62 signed_radius=7.38 seg_dot=-0.018
AUDIT wall_fold_totals folded_segments=9 cusp_indices=62
AUDIT centerline_radius min=12.73 at idx=394 pos=(22.2, 0.2, -777.6) indices_below_16.25=9 below_12=0
```
- `seg_dot = (inner[j]-inner[i]) · (center[j]-center[i]) / |center[j]-center[i]|²`; negatif değer, duvarın merkez çizgisi ilerleyişine zıt yönde geri katlandığını gösterir.
- Toplam **9 katlanmış segment**:
  - Roggia (T4) girişi/çıkışı, sol dış? duvar `side=-1`, idx 917–919, merkez (661.1, 9.6, −1474.0), yerel imzalı yarıçap 7.29 m; `seg_dot=-0.116`.
  - T1 (Rettifilo) iç duvarı `side=+1`, idx 387–388, merkez (10.2, 0.2, −771.0), imzalı yarıçap 8.67 m; `seg_dot=-0.122`.
  - Roggia `side=+1`, idx 926–929, merkez (667.3, 9.6, −1490.6), imzalı yarıçap 7.38 m; `seg_dot=-0.018`.
- 62 örnekte (22 sol + 40 sağ) iç kaydırma yarıçapı 15.8 m'den küçük (cusp adayı); 9'u gerçekten ters segmente dönüşmüş.
- En dar merkez yarıçapı `_radius_at` ile 12.73 m (idx 394, (22.2, 0.2, −777.6)); `indices_below_16.25 = 9`. Katlanma yalnızca görsel değil: `BarrierMesh` collider'ı da bu katlanmış üçgenleri içeriyor; dar viraj içinde duvarın üst üste binmesi/ince çıkıntılar oluşması mümkün.

### Somut öneri patch (katlanmayı önleyen offset polyline)
`_build_walls` içinde duvar noktalarını doğrudan her örnekte üretmek yerine, merkez çizgisi yönüyle geri dönen noktaları atlayan bir offset-polyline kurun (loop erasure); ardından duvarın 4 yüzeyini (iç, üst, dış, uç) bu noktalardan üretin:
```gdscript
# side = -1 veya +1 için güvenli iç-duvar polyline'ı (index listesiyle)
func _safe_wall_indices(side: float) -> PackedInt32Array:
    var n := centerline.size()
    var keep := PackedInt32Array()
    var last_i := -1
    for i in n:
        if side < 0.0 and (_is_main_straight_index(i) or _is_t1_escape_wall_gap(i)):
            continue
        var extra := _roggia_apron_extra(i) if side > 0.0 else 0.0
        var off := HALF_WIDTH + RUNOFF_WIDTH + extra
        var p := centerline[i] + right_vectors[i] * side * off
        if last_i >= 0:
            var prev_p := centerline[last_i] + right_vectors[last_i] * side * (HALF_WIDTH + RUNOFF_WIDTH + (_roggia_apron_extra(last_i) if side > 0.0 else 0.0))
            var cdir := centerline[i] - centerline[last_i]
            var wdir := p - prev_p
            # Geri dönen (katlanan) veya neredeyse sıfır adımlı örnekleri atla
            if wdir.length_squared() < 0.04 or wdir.dot(cdir) < 0.08 * cdir.length_squared():
                continue
        keep.append(i)
        last_i = i
    return keep
```
Ardından `_build_walls` döngüsünü `for k in range(keep.size() - 1): i = keep[k]; j = keep[k+1]` şeklinde yazın (kapalı döngü için son noktayı ilk noktaya bağlarken de aynı yön testini uygulayın); `faces` de bu düzeltilmiş polyline'dan gelsin. Daha muhafazakâr alternatif: `R < offset` olan bölgelerde duvarı 15.8 m yerine `max(6.0, 0.82 * R_signed)` offsetine çekmek; ancak bu, kaçış alanını daraltır ve görsel değişimi büyütür. Tercih edilen: chord-bridge/loop-erasure ile duvarı dışarıda tutup yalnızca katlanan örnekleri atlamak.
Beklenen ölçüm: `folded_segments=0` (her iki taraf), `cusp_indices` yalnızca bilgi amaçlı kalır; T1/Roggia iç duvar kuadları çakışmaz.

---

## 4. (D) Yol yüzeylerinde `generate_normals()` çağrılmıyor — DOĞRULANDI

### Kod (commit öncesi `generate_normals` yok)
`scripts/track/track.gd`:
| SurfaceTool → Mesh | satır | `generate_normals()` var mı? |
| --- | --- | --- |
| `_build_road` → `RoadMesh` | 435–460 (`st.commit()` 456) | **Yok** |
| `_build_runoff` → `RunoffMesh` | 498–529 (`st.commit()` 525) | **Yok** |
| `_build_runoff` → `GravelTraps` | 532–562 (`gst.commit()` 558) | **Yok** |
| `_build_rettifilo_escape` → `RettifiloEscapeRoadMesh` | ~652–770 (`st.commit()` 770) | **Yok** |
| `_build_escape_outer_apron` → `EscapeOuterApronMesh` | 918–948 (`st.commit()` 944) | **Yok** |
| `_build_green_runoff_island` → `GreenRunoffIslandMesh` | ~976–1041 (`island_st.commit()` 1041) | **Yok** |
| `_build_roggia_escape_apron` → `RoggiaEscapeApronMesh` | 1312–1343 (`st.commit()` 1339) | **Yok** |
| `_build_pit_lane` → `PitLane` | 1423–1441 (`st.commit()` 1437) | **Yok** |
| `_build_paddock` → `Paddock` | 1549–1582 (`st.commit()` 1576) | **Yok** |
| `_build_kerbs` → `KerbsMesh` | 565–599 | Var (592) ✓ |
| `_build_walls` → `BarrierMesh` | 602–646 | Var (640) ✓ |
| `_build_terrain` → `Terrain` | 1628–1664 | Var (1656) ✓ |
| `_build_start_line`, `PitBox1..3`, `EdgeLines`, `EscapeRoadLines`, `T1T2*`, `EscapeIslandChevrons` | çeşitli | Var ✓ |

### Ölçüm (gerçek mesh ArrayMesh formatı)
```
AUDIT mesh_normals (direct MeshInstance3D children of Track):
MESH RoadMesh            format=34359738385 has_normal_flag=false vertices=17382 normals=0
MESH RunoffMesh          format=34359738385 has_normal_flag=false vertices=34212 normals=0
MESH GravelTraps         format=34359738385 has_normal_flag=false vertices=4080 normals=0
MESH RettifiloEscapeRoadMesh format=34359738385 has_normal_flag=false vertices=528 normals=0
MESH EscapeOuterApronMesh   format=34359738385 has_normal_flag=false vertices=528 normals=0
MESH GreenRunoffIslandMesh  format=34359738385 has_normal_flag=false vertices=312 normals=0
MESH RoggiaEscapeApronMesh  format=34359738385 has_normal_flag=false vertices=240 normals=0
MESH PitLane             format=34359738385 has_normal_flag=false vertices=3000 normals=0
MESH Paddock             format=34359738385 has_normal_flag=false vertices=3030 normals=0
MESH EdgeLines           format=34359738375 has_normal_flag=true  vertices=34764 normals=34764 downward_normals=34764 (unshaded materyal; görsel etki yok)
MESH KerbsMesh           format=34359738383 has_normal_flag=true  vertices=4692 normals=4692 downward_normals=0
MESH StartLine           has_normal_flag=true normals=192 downward_normals=0
MESH Terrain             has_normal_flag=true normals=34764 downward_normals=162
```
- Format biti `Mesh.ARRAY_FORMAT_NORMAL` bu 9 mesh'te **kapalı**; `surface_get_arrays()[Mesh.ARRAY_NORMAL]` `null` (0 normal). Vertex sayıları yukarıda.
- Materyaller `StandardMaterial3D` (lit). Normal verisi olmadığından renderer varsayılan normal kullanır; yüzeyler eğim/ışık yönüne göre doğru gölgelenemez, spekülar/parlaklık tepkisi yanlış olur. Görsel ajanı PBR doku + normal map/özel shader eklediğinde bu mesh'lerde tutarsızlık/hatalar beklenir. `EdgeLines` normali aşağı (−Y) ama `shading_mode = UNSHADED` olduğundan görsel etkisi yoktur; temizlik için düzeltilebilir.
- Not: `generate_normals()` çağrısı tek başına yeterli; sıralama `_add_quad_uv` ile ters çevrilmiş (CW) üçgenler için +Y normal üretir (KerbsMesh'te olduğu gibi). `RoadMesh` gibi `_add_quad_uv` kullanan yüzeylerde `st.generate_normals()` eklemek yeterlidir.

### Somut öneri patch
Her ilgili commit'ten hemen önce:
```gdscript
# _build_road (satır ~454)
st.generate_normals()
var mi := MeshInstance3D.new()

# _build_runoff (satır ~523 ve ~555)
st.generate_normals()       # RunoffMesh
...
gst.generate_normals()      # GravelTraps

# RettifiloEscapeRoadMesh (~769), EscapeOuterApronMesh (~943),
# GreenRunoffIslandMesh (~1040), RoggiaEscapeApronMesh (~1338),
# PitLane (~1436), Paddock (~1575)
st.generate_normals()       # (veya ilgili SurfaceTool değişkeni)
mi.mesh = st.commit()
```
Beklenen ölçüm: audit tablosunda bu 9 mesh için `has_normal_flag=true`, `normals=vertices`, `downward_normals=0`. Dikkat: `island_st`, `st`, `gst` gibi değişken adları `_build_runoff` içinde `gst`, `_build_pit_lane` içinde ilk blok `st`, `_build_paddock` içinde `st`'dir; yama uygulanırken her fonksiyonun kendi değişken adı kullanılmalı.

---

## 5. Öneri öncelik sırası (görsel/lead için)
1. **(D)** Tüm lit yüzeylere `generate_normals()` — 9 satır, risk düşük, yeni PBR/görsel işler için ön koşul.
2. **(A)** Sponsor/marshal yönü + `double_sided=false` — düşük risk, anında görsel kazanç.
3. **(B)** Lastik duvarı collider'ları + ardışık kutu segmentleri — kaçış alanı güvenilirliği; test: `track_audit` çıktısında `visuals_without_own_collider=0`.
4. **(C)** `_build_walls` loop-erasure/chord bridge — en riskli görsel değişiklik; uygulandıktan sonra `qa_probe` (yüzey/kaçış yolu) ve `lap_driver` mutlaka tekrar çalıştırılmalı.

---

## 6. Küçük hata taraması: `hud.gd`, `touch_controls.gd`, `main.gd`

Aşağıdaki maddeler kod okuması + çalıştırılan test çıktılarıyla kanıtlanmıştır; hiçbiri üretimde değiştirilmedi. Önem sırasına göre:

### 6.1 `main.gd` — `--autotest` duvara çarpmayı ve pist dışını PASS sayıyor (ORTA; test güvenilirliği)
- `scripts/main.gd:865-947` (`_process_autotest`, `_finish_autotest`): 12 sn boyunca sabit senaryo; kontroller `main.gd:925-932`:
  - `"hız > 72 km/h": _test_max_speed > 20.0` — sadece **maksimum** hız (m/s) eşiği;
  - `"mesafe > 60 m": _test_distance > 60.0` — **maksimum** mesafe;
  - `"tur sayacı": current_lap_time > 5.0` — tur tamamlanması değil, sadece süre;
  - duvar teması, pist dışı, `lap_invalid`, `current_lap` artışı, bitiş hızı kontrolü yok.
- `tests/autotest_wrapper.tscn` çıktısı (üretim `main.gd` değişmeden aynı `_process_autotest`/`_finish_autotest` çalıştırıldı):
  - t=7.5'te `steer_right` ile x=1.0 → t=8.0 x=4.6 → t=8.5 x=10.6 (pist yarı genişliği 5.8 m) → t=9.0 x=13.4, hız 57.3→17.6 km/h → t=10.5 hız 0.2 km/h; son konum `(13.4, 0.4, -153.5)`; `tur_süresi=12.00 s`, `vitesler=[1,2,3]`, `yan=9.17 g` (car.gd:336'daki ±90 m/s² clamp'inin tavana vurması), `AUTOTEST PASS`.
  - Yani araç pistten çıkıp çime (x≈13.4 m, merkez çizgisi x=0) duruyor, tur tamamlanmıyor (`current_lap` yine 1), test yine PASS veriyor. `qa_probe` bu boşluğu kapatıyor ama `--autotest` tek başına regresyon kapısı olarak kullanılmamalı.
- Öneri: `_finish_autotest`'e `_collision_ticks==0`/`get_colliding_bodies()` veya `_car._contact` kontrolü, tüm tekerlek yüzeyi `asphalt|kerb`, `not lap_invalid`, `current_lap >= 2` ve `last_lap_time >= MIN_LAP_TIME` koşulları eklenmeli; `max_lat_g` collision clamp'i yerine gerçek sürüş penceresinde ölçülmeli. (Bu görev kapsamı dışında üretim değişikliği yapılmadı; `tests/lap_driver` yeni regresyon aracı.)

### 6.2 `hud.gd` — Lastik hamuru çubukları `TireModel` ile tutarsız (DÜŞÜK-ORTA; yanıltıcı bilgi)
- `scripts/ui/hud.gd:23-24`: `COMPOUND_GRIP_LEVELS := [1.0, 0.78, 0.58]`, `COMPOUND_LIFE_LEVELS := [0.44, 0.72, 1.0]`.
- Gerçek değerler `scripts/vehicle/tire_model.gd:41-58`: `compound_grip_mult`: Yumuşak 1.12, Orta 1.00, Sert 0.91 → yumuşağa göre normalize `[1.0, 0.893, 0.813]`; HUD `[1.0, 0.78, 0.58]` gösteriyor (Orta için %22 vs gerçek %10.7 fark; Sert için %42 vs %18.8 fark).
- `compound_wear_mult`: 1.55, 1.00, 0.58 → ömür oranı (ters) `[0.645, 1.0, 1.724]`; Sert=1.0'a normalize `[0.374, 0.58, 1.0]`; HUD `[0.44, 0.72, 1.0]` gösteriyor (Orta gerçekte Sert'in %58 ömrü, HUD %72).
- Öneri: sabitleri `TireModel` sabitlerinden türetmek (ör. `grip[i]/grip[0]`, `(1/wear_mult[i])/(1/wear_mult[2])`); veya yalnızca niteliksel bar kullanılıyorsa bu değerlerin oransal olmadığını belirtmek.

### 6.3 `hud.gd` — `_compact` her karede zorla `true` (DÜŞÜK; ölü kod)
- `hud.gd:147`: `_compact = true`; `_draw_lap_panel` içindeki `else` (non-compact) değerleri (191, 203-204, 211-214) hiçbir zaman kullanılmıyor. Gelecekte "geniş ekran" düzeni eklenirse sessizce çalışmaz. Öneri: ya `_compact` koşulunu gerçekten hesapla ya da ölü dalları kaldır.

### 6.4 `touch_controls.gd` — kullanılmayan `auto_requested` sinyali (DÜŞÜK; ölü kod)
- `touch_controls.gd:12` sinyal tanımlı, `:294` `_press_button("auto")` içinde emit ediliyor; ancak `_top_buttons()` (107-124) içinde `"auto"` anahtarlı buton yok ve `main.gd` bu sinyale bağlanmıyor (main.gd:127-138 yalnız pause/camera/reset/reverse/tc/abs bağlıyor). Zararsız ama kafa karıştırıcı; kaldırılmalı veya otomatik vites düğmesi eklenmeli.

### 6.5 `main.gd` — `_respawn` pit sayacını sıfırlıyor (DÜŞÜK)
- `main.gd:780-790` `_clear_pit()` içinde `pit_stops = 0`; `_respawn()` (`main.gd:817-839`) başında `_clear_pit()` çağırıyor. Pit servisi tamamlandıktan sonra araç sıfırlanırsa (SIFIRLA / düşme kurtarma) `pit_stops` 0'a düşer; ileride yarış sonucu/pit istatistiği bu değişkene bağlanırsa veri kaybı olur. HUD şu an `pit_stops` göstermediğinden baseline'da görünür etkisi yok. Öneri: `_clear_pit` yalnız servis durumunu sıfırlasın, `pit_stops` seans başında (`_reset_session_state`) sıfırlansın.

### 6.6 `main.gd` — tur süresi `_process(delta)` ile ölçülüyor; düşük FPS'te fizikten sapar (DÜŞÜK-ORTA; mobil adalet)
- `main.gd:581` `current_lap_time += delta` (process zamanı); fizik `physics_ticks_per_second=120`, `max_physics_steps_per_frame=12` (project.godot:49-50). Cihaz ~10 FPS altına düşerse kare başına en fazla 12 fizik adımı işlenir, simülasyon gerçek zamandan yavaş ilerlerken tur sayacı duvar saatiyle ilerler → düşük FPS'li cihazda tur süresi gerçek sürüş süresinden uzun kaydedilir. Ayrıca `Engine.time_scale != 1` test ölçümlerinde `current_lap_time` game-time ile uyumludur ancak düşük FPS'te uyumsuzlaşır. Öneri: tur süresini fizik adımlarında biriktirmek (`_physics_process` içinde `delta` ile) veya `Engine.get_physics_frames()` tabanlı ölçüm; HUD için interpolasyon ayrı kalabilir.

### 6.7 `main.gd` — kayıt dosyası yarış dışı testlerden de yazılıyor (DÜŞÜK; test izolasyonu)
- `main.gd:642-664` `_complete_lap()` geçerli turda `_save_records()` çağırıyor (`user://flyby_records.cfg`). `tests/lap_driver.gd` bunu fark etti; test öncesi kayıt yedeği alıp (`_backup_records`) bitişte geri yüklüyor (`_restore_records`). Üretimde kayıt yazımı normal; yalnız otomasyonlar için not: `--headless` testleri kullanıcı rekorunu ezebilir. Öneri: testlerde `RECORDS_PATH` override veya `--qa-no-records` bayrağı (opsiyonel).

### 6.8 `main.gd` — `_load_records` doğrulaması yok (DÜŞÜK)
- `main.gd:850-853`: ConfigFile'dan gelen `best_lap_time` için `is_finite` / `> 0` kontrolü yok; bozuk/elle düzenlenmiş dosyada negatif veya NaN değer HUD'da `--:--.---` yerine anlamsız görünebilir. `if is_finite(v) and v > 0.0` yeterli.

### 6.9 `touch_controls.gd` — `half` yarıçapı çizim ve girişte 2 px farklı (ÇOK DÜŞÜK)
- `touch_controls.gd:300` `_update_steer`: `half := maxf(rect.size.x * 0.5 - 34.0, 1.0)`; `_draw_steer` satır 382: `half := rect.size.x * 0.5 - 36.0`. Parmak tam kenarda %100 yerine ~%94-100 arası eşlenir; kozmetik. Öneri: tek yardımcı fonksiyon.

### 6.10 `main.gd` — `tc_enabled`/`abs_enabled` yeni seansta korunuyor (TASARIM NOTU)
- `_reset_session_state` (`main.gd:405-420`) TC/ABS durumlarını varsayılana döndürmüyor; oyuncu bir seansta kapatırsa sonraki seansta da kapalı başlar (car.gd `tc_enabled`/`abs_enabled` alanları). Bilinçli tercih olabilir; yeni modlar/reset akışı bunu varsayılan sanmasın diye not edildi.

---

## 7. Tur 2 yeniden denetimi — entegre sürüm `af98f3f` (2026-12-18 12:30 civarı)

- Komut: `godot_run_headless(project_path=wt-qa, scene="tests/track_audit.tscn", timeout_ms=60000)` → **exit 0**.
- Ham çıktı: [`docs/qa/raw_tur2/track_audit_stdout.txt`](raw_tur2/track_audit_stdout.txt). Test-only `tests/track_audit.gd` değiştirilmedi; üretim `track.gd` bu turda QA tarafından değiştirilmedi (main'den gelen görsel ajanı değişiklikleriyle geldi).
- **Track:** Monza 5793 m, 2897 merkez çizgisi örneği, `track_length=5792.9` (baseline ile aynı).

| Bulgu | Baseline (f81851c) | Tur 2 after (af98f3f) | Durum |
| --- | --- | --- | --- |
| **A — Ters sponsor/marshal tabelaları** | 12/12 sponsor `dot_face_tangent=+1.0`; 8/8 marshal `dot_forward=+1.0`; `Label3D.double_sided` varsayılanı `true` | **Değişmedi:** `labels_total=45`, `sponsor_boards=12`, `sponsor_facing_along_forward=12/12` (tümü `dot=1.0`); `marshal_huts=8`, tümü `dot_forward=1.0`; `label3d_default_double_sided=true`. Örnek: FLYBY (153.3, 4.2, −1244.4) yüz (0.71,0,−0.71) = tangent; MONZA (208.2,0.4,743.5) yüz (0,0,1) = tangent. | **Hâlâ geçerli (12/12 + 8/8)** |
| **B — Çarpışmasız lastik duvarı görselleri** | 24 görsel, 12 collider (%50); 12 görselin kendi collider'ı yok; görsel aralık 2.114–4.079 m; collider aralık 4.24–8.159 m, r=0.44 m; en kötü offset 4.079 m @(−15.98,0.80,−842.37) | **Değişmedi:** `visuals=24 colliders=12 coverage_ratio=0.5`; `visual_spacing min=2.114 mean=2.986 max=4.079`; `collider_spacing min=4.24 max=8.159 radius=0.44 (diameter=0.88)`; `visuals_without_own_collider=12 (even=12, odd=12)`; `worst_offset=4.079 m at (-15.98, 0.8, -842.37)`; ilk görsel (−15.98,0.79,−838.29), son (4.58,0.9,−895.9). | **Hâlâ geçerli (24/12, %50 kapsama)** |
| **C — İç bariyerlerin katlanması** | 9 katlanmış segment: sol 3 (917–919) + sağ 6 (387–388, 926–929); 62 cusp örneği; en dar merkez yarıçapı 12.73 m (idx 394) | **Değişmedi:** `folded_segments=3` (side −1, range 917..919, mid idx 918, pos (661.1,9.6,−1474.0), `seg_dot=−0.116`); `folded_segments=6` (side +1, 387..388 mid 387 pos (10.2,0.2,−771.0) `seg_dot=−0.122`; 926..929 mid 927 pos (667.3,9.6,−1490.6) `seg_dot=−0.018`); `wall_fold_totals folded_segments=9 cusp_indices=62`; `centerline_radius min=12.73 at idx=394 pos=(22.2,0.2,−777.6) indices_below_16.25=9 below_12=0`. | **Hâlâ geçerli (9 segment, 62 cusp, min r 12.73 m)** |
| **D — `generate_normals()` eksik yüzeyler** | 9 lit mesh'te `has_normal_flag=false, normals=0`: RoadMesh, RunoffMesh, GravelTraps, RettifiloEscapeRoadMesh, EscapeOuterApronMesh, GreenRunoffIslandMesh, RoggiaEscapeApronMesh, PitLane, Paddock | **Değişmedi:** `RoadMesh` (17,382 vertex, normals=0), `RunoffMesh` (34,212, 0), `GravelTraps` (4,080, 0), `RettifiloEscapeRoadMesh` (528, 0), `EscapeOuterApronMesh` (528, 0), `GreenRunoffIslandMesh` (312, 0), `RoggiaEscapeApronMesh` (240, 0), `PitLane` (3,000, 0), `Paddock` (3,030, 0). Normal bayrağı olanlar: EdgeLines (34,764; yukarısı aşağı, unshaded), KerbsMesh (4,692), BarrierMesh (93,546), EscapeRoadLines (792), EscapeOuterBarrierMesh (954), EscapeIslandChevrons (72), T1T2KerbsMesh (246), T1T2SausageKerbsMesh (486), PitBox1/2/3 (60), StartLine (192), Terrain (34,764), vb. | **Hâlâ geçerli (9 mesh, normal verisi yok)** |

**Tur 2 sonucu:** Görsel ajanının `track.gd` üzerindeki entegre değişiklikleri A–D bulgularından hiçbirini gidermemiştir; dört bulgu da sayılarıyla aynen durmaktadır. Öneri patch'leri §1–§4'teki gibidir. §6'daki HUD/touch/main küçük bulguları bu turda ayrıca yeniden ölçülmedi (kapsam: entegrasyon doğrulaması + performans); yeni modlar `modlar_probe` ile test edildiğinde ERS/AI/TA akışları PASS verdi, ancak `--autotest` zayıflığı (§6.1) hâlâ devam etmektedir: Tur 2 `autotest_wrapper` koşumu PASS vermesine rağmen araç t≈8.5'te x=13.1 m ile pist dışına çıkıp ~11.0 sn'de 0 km/h ile durmakta, tur tamamlanmamakta ve test yine de PASS demektedir (ham: `raw_tur2/autotest_wrapper_stdout.txt`).
