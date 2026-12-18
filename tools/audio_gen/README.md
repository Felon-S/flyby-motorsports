# Flyby Motorsports — Ses/Müzik Üretici Betikleri (`tools/audio_gen`)

Bu klasör, Tur 3 ses/müzik ajanının (`gelistirme/ses` dalı) tüm özgün seslerini
sıfırdan üreten Python betiklerini ve doğrulama araçlarını içerir. Hiçbir üçüncü
taraf kayıt/örnek kullanılmaz; çıktılar CC0'dır.

## Gereksinimler

- Python 3.10+ (bu makinede 3.12.10)
- `numpy`, `scipy`, `imageio-ffmpeg` (libvorbis ile OGG kodlama), `matplotlib` (rapor grafikleri)
- Godot 4.7.2 (headless test ve import için; yalnızca `godot_*` araçlarıyla başlatılır)

## Üretim

```powershell
python tools/audio_gen/make_music.py        # 4 parça -> assets/audio/music/*.ogg  (~30 sn)
python tools/audio_gen/make_sfx.py          # 16 ses  -> assets/audio/sfx/*.wav    (~3 sn)
python tools/audio_gen/analyze_audio.py     # ölçümler -> tools/audio_gen/audio_metrics.json + audio_metrics.md
python tools/audio_gen/plot_analysis.py     # grafikler -> docs/screenshots/ses_analiz/*.png
```

Tek parça üretmek için: `python tools/audio_gen/make_music.py menu race time_attack victory`.

## Godot import akışı

`.import` dosyaları depoya dahildir; `.godot/imported/` altındaki türetilmiş ikililer
gitignore kapsamındadır ve Godot tarafından ilk açılışta yeniden üretilir.

1. Godot ile ilk tarama/import yapılır (`godot --headless --path . --import`; bu ortamda
   `godot_run_headless` ile `scene="--import"` üzerinden çağrıldı; ilk çalıştırmada çıkışta
   düşebilir, ikinci çalıştırma tamamlanır).
2. `python tools/audio_gen/patch_imports.py` çalıştırılır: müzik OGG'lerinde `loop=true`
   ve BPM/bar bilgisi, döngü SFX'lerinde `edit/loop_mode=2`, tüm WAV'larda `compress/mode=0`
   (kayıpsız PCM) ayarlanır.
3. Değişen `.import` ayarları için Godot ile tekrar import edilir.
4. `docs/screenshots/ses_analiz/.gdignore` sayesinde rapor grafikleri Godot tarafından
   resource olarak içe aktarılmaz.

Not: Godot import taraması, depoda izlenen diğer `.import` dosyalarının biçimini de
yenileyebilir; bu worktree'de yalnızca ses dosyalarına ait değişiklikler bırakılmıştır.

## Test

Headless duman testi (autoload AudioDirector gerçek proje ayarlarıyla yüklenir):

```
godot_run_headless(project_path=<wt-ses>, scene="tools/audio_gen/audio_smoke.tscn", timeout_ms=120000)
```

Beklenen: `SMOKE_RESULT pass=97 fail=0`, çıkış kodu 0. Test; bus'ları, dosya yüklemeyi,
otomatik menü başlangıcını, sahne tabanlı otomatik mod izlemeyi, `set_mode` geçişlerini,
`play_sfx` geçerli/geçersiz isimleri, duraklatma davranışını, `set_weather`, ERS/ruzgar
döngülerini, `results` fanfar ve otomatik dönüşü, EngineAudio profillerini (EQ/filtre),
motor sessizliğini, otomatik ERS algılamayı ve bus temizliğini doğrular.

Gerçek pencere doğrulaması için `tools/audio_gen/ses_client.py` (varsayılan port 9105)
kendi örneğine doğrudan TCP ile bağlanır:

```powershell
python tools/audio_gen/ses_client.py state
python tools/audio_gen/ses_client.py eval "return AudioDirector.play_sfx('ui_click')"
```

## Dosya haritası

| Dosya | Görev |
|---|---|
| `synth_core.py` | Osilatörler (PolyBLEP testere/kare), süpersaw, FM zil, pluck, lead, davul sentezi, dairesel reverb/delay, master (HP + ton rafları + tanh doyum + tepe normalizasyonu), WAV yazımı, libvorbis OGG kodlama, analiz yardımcıları |
| `make_music.py` | `menu_theme` (D minor, 92 BPM, 24 bar), `race_theme` (E minor, 128 BPM, 32 bar), `time_attack_theme` (C minor, 140 BPM, 24 bar), `victory_sting` (D major fanfar) kompozisyonları |
| `make_sfx.py` | 13 tek atımlık SFX + 3 kusursuz döngü (ERS, yağmur, rüzgar) |
| `analyze_audio.py` | Teslim edilen OGG/WAV dosyalarını ölçer (OGG'ler ffmpeg ile çözülür): süre, boyut, tepe/RMS, crest, DC, sınır sıçraması, spektral bant dengesi, stereo korelasyon |
| `plot_analysis.py` | Dalga formu + RMS seyri + spektrogram grafikleri (`docs/screenshots/ses_analiz/`) |
| `patch_imports.py` | Godot `.import` dosyalarına döngü/PCM parametrelerini yazar |
| `audio_smoke.gd` / `.tscn` | 97 kontrollük headless entegrasyon testi |
| `ses_client.py` | 127.0.0.1:9105 (veya `SES_PORT` ortam değişkeni) üzerinden çalışan örneğe doğrudan eval istemcisi |
| `ses_probe.py` / `real_window_probe.json` | 9105–9120 portlarını tarayıp kendi `wt-ses` penceresini bulur, gerçek pencere ses doğrulamasını çalıştırır ve ham JSON sonucunu yazar |
| `audio_metrics.json` / `audio_metrics.md` | Üretilen ölçüm çıktıları (raporla aynı kaynak) |
