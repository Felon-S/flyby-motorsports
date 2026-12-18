# TRELLIS.2 araç GLB işleme hattı (`tools/trellis/`)

Kaggle T4'te Microsoft TRELLIS.2-4B ile üretilen **tek parça, ~1 birim normalize,
tek malzemeli, 2048² WebP dokulu** araç GLB'lerini oyunun kullanacağı çok parçalı,
gerçek ölçekli, mobil dostu GLB'lere dönüştürür.

| Betik | Görev |
| --- | --- |
| `process_vehicle.py` | Blender 4.5 headless: yönelim (+Z ön → −Z ön), gerçek ölçek (m), zemin hizalama, tekerlek otomatik tespiti, gövde/teker ayrıştırma, Decimate (UV korumalı), GLB + `.meta.json` yazımı |
| `analyze_wheels.py` | Blender'sız hızlı inceleme: dış yan duvar kümeleri, önerilen hub/yarıçap/kesim değerleri (otomatik tespit başarısızsa `--wheel-spec` için) |
| `check_articulation.py` | İşlenmiş GLB'yi tekerler dönmüş + önler direksiyon kırmış halde Blender Cycles ile render eder (fender/arch artefakt QA'sı) |
| `render_glb.py` | Ham/işlenmiş GLB için 4 açılı stüdyo turntable önizlemesi (Blender Cycles CPU) |
| `trigger_import.gd` | `godot_run_headless` ile çağrılan headless editör `--import` tetikleyicisi (yeni/değişen GLB'ler için `.import` üretir) |
| `tcp_client.py` | Kendi oyun örneğine (varsayılan 9102) doğrudan TCP eval istemcisi |

## Komutlar

```powershell
$bl = "C:\Tools\Blender\blender-4.5.17-windows-x64\blender.exe"
# 1) İşle (örnek: apex_v10)
& $bl -b --factory-startup -P tools/trellis/process_vehicle.py -- `
    --input <raw_trellis2.glb> --out-dir assets/models/trellis/apex_v10 --id apex_v10 `
    --length 4.65 --body-tris 60000 --wheel-tris 4000
# 2) Görsel QA
& $bl -b --factory-startup -P tools/trellis/check_articulation.py -- `
    --glb assets/models/trellis/apex_v10/apex_v10.glb --out <png> --steer-deg 24 --spin-deg 57
# 3) Godot içe aktarma (worktree kökünde; godot_run_headless ile)
#    script: tools/trellis/trigger_import.gd
# 4) Testler
#    godot_run_headless scene=tests/qa_araclar_probe.tscn  → ARACLAR_PROBE PASS/FAIL
#    godot_run_headless scene=tests/qa_probe.tscn          → QA_PROBE PASS
```

## Çıktı sözleşmesi (`<id>.glb`)

- Düğümler: `Body`, `Wheel0` (ön sol, −X), `Wheel1` (ön sağ, +X), `Wheel2` (arka sol, −X), `Wheel3` (arka sağ, +X).
- Koordinat: **+Y yukarı, −Z ileri, +X sağ**, birim metre. Gövde mesh'inin zemin düzlemi y=0'dır; `WheelN` düğümleri kendi hub merkezlerine ötelenmiştir (mesh lokal olarak hub etrafındadır, aks X eksenidir).
- Malzeme: tek PBR malzeme; 2048² baseColor + metallicRoughness WebP dokuları UV'lerle korunur.
- Tekerlekler, gövde yüzeyinden silindirik bölge ile ayrılır: dış yan duvarın en dış %.4'lük dilimi (alt %47 yükseklikteki en geniş noktalar) sürüş ekseni boyunca kümelenir; her büyük küme bir tekerlektir (ön/arka, sol/sağ). Kesim silindiri: `|x| > x_inner` ve hub etrafındaki YZ yarıçapı `< cut_radius`. `--trim-wheel-boundary` (varsayılan açık) kesim silindirini aşan çamurluk dudağı üçgenlerini gövdeye geri verir; böylece tekerlek mesh'i yalnızca lastik+jant içerir ve dönerken/steer alırken çamurluk parçası taşımaz.
- Decimate: Blender `DECIMATE` / `COLLAPSE`, `use_collapse_triangulate=True`; hedef gövde 60.000, teker başına 4.000 üçgen (toplam ~76.000).
- `<id>.meta.json`: kaynak/işlenmiş üçgen sayıları, ölçüler, teker hub koordinatları, tespit edilen yarıçaplar; `CarProfiles` fizik geometrisi (wheelbase/track) buradan alınır.

## Notlar / sınırlar

- Otomatik teker tespiti, tekerleri gövde yanından dışarı taşan ve az çok dairesel lastik silueti olan modeller için tasarlandı (APEX V10'da başarılı). Jantları gövdeyle kaynaşmış, tekerleri gövdeden dar olan veya kanat/çamurluk uçları gövde genişliğini aşan modellerde `analyze_wheels.py` ile küme çıktısına bakıp `--wheel-spec spec.json` verin ya da `--wheel-mode none` kullanın.
- Tekerlek lastiği dönerken gövdede kalan ince dudak halkası sabit kalır (oynatıcı jant/sırt yüzeyi döner); direksiyonda görünen artefaktı önlemek için trim açıktır.
- Blender dışa aktarımı `export_image_format=AUTO`, kalite 88 kullanır; dokular 2048² WebP olarak kalır.
