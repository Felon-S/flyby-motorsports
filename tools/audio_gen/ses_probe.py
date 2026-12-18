#!/usr/bin/env python3
"""wt-ses gercek pencere dogrulama sondasi (hizli, ~8 s).

Paylasilan godot-bridge bazen baska ajanin ornegini GOSTERIR; bu sonda 9105-9120
araligindaki portlari tarar, `ProjectSettings.globalize_path("res://")` degeri
`wt-ses` ile biten KENDI ornegimizi bulur ve kisa bir dogrulama dizisi calistirip
sonucu tools/audio_gen/real_window_probe.json dosyasina yazar.

Not: eval sunucusunda `if ...: return` seklindeki satir ici erken donusler null
dondurebildigi icin tum kontroller kosulsuz tek bir return sozdizimi kullanir.
"""
from __future__ import annotations

import json
import sys
import time
from pathlib import Path

from ses_client import send

HERE = Path(__file__).resolve().parent
OUT = HERE / "real_window_probe.json"
PORTS = list(range(9105, 9121))


def try_eval(port: int, code: str, timeout: float = 8.0):
    try:
        r = send("eval", {"code": code}, port=port, timeout=timeout)
    except Exception:
        return None
    if isinstance(r, dict) and "result" in r:
        return r["result"]
    return r


def find_own_port() -> int | None:
    for p in PORTS:
        res = try_eval(p, "return ProjectSettings.globalize_path('res://')", timeout=2.5)
        if isinstance(res, str) and res.replace("\\", "/").rstrip("/").endswith("wt-ses"):
            return p
    return None


def main() -> int:
    port = find_own_port()
    if port is None:
        print("wt-ses ornegi bulunamadi (9105-9120).")
        return 2
    print(f"wt-ses ornegi bulundu: port {port}")
    report = {"port": port, "timestamp": time.strftime("%Y-%m-%d %H:%M:%S"), "checks": []}

    def ev(label: str, code: str, timeout: float = 12.0):
        res = try_eval(port, code, timeout)
        report["checks"].append({"label": label, "result": res})
        text = json.dumps(res, ensure_ascii=False)
        print(f"[{label}] {text[:420]}")
        return res

    ev("proje_yolu", "return ProjectSettings.globalize_path('res://')")
    ev("pencere", "return {'size': [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y], 'window': [DisplayServer.window_get_size().x, DisplayServer.window_get_size().y], 'driver': DisplayServer.get_name(), 'renderer': RenderingServer.get_video_adapter_name()}")
    ev("baslangic_audio", "return get_node('/root/AudioDirector').get_debug_state()")
    ev("ers_ve_ui_sfx", "var ad = get_node('/root/AudioDirector'); var r = {}; r['ui_click'] = ad.play_sfx('ui_click'); r['ui_hover'] = ad.play_sfx('ui_hover', -3.0); r['countdown_beep'] = ad.play_sfx('countdown_beep'); r['bilinmeyen'] = ad.play_sfx('boyle_bir_ses_yok'); await get_tree().create_timer(0.2).timeout; r['state'] = ad.get_debug_state(); return r", timeout=15.0)
    ev("race_modu", "var ad = get_node('/root/AudioDirector'); ad.set_mode('race'); await get_tree().create_timer(1.1).timeout; return ad.get_debug_state()", timeout=15.0)
    ev("engine_profili", "var ad = get_node('/root/AudioDirector'); var ea = get_tree().current_scene.get_node('EngineAudio'); var r = {'profil_baslangic': ea.get_car_profile(), 'engine_active_baslangic': ea.engine_active}; ea.set_car_profile('apex_v10'); var eb = AudioServer.get_bus_index('Engine'); var eq = AudioServer.get_bus_effect(eb, 0); r['v10_profil'] = ea.get_car_profile(); r['v10_eq_8k_db'] = eq.get_band_gain_db(8); r['v10_lp_acik'] = AudioServer.is_bus_effect_enabled(eb, 1); ea.set_car_profile('monza_lmh'); r['lmh_profil'] = ea.get_car_profile(); r['lmh_eq_31hz_db'] = eq.get_band_gain_db(0); r['lmh_lp_acik'] = AudioServer.is_bus_effect_enabled(eb, 1); ea.set_engine_active(true); await get_tree().create_timer(0.6).timeout; var vols = []; for p in ea.get('_layer_players'): vols.append(snappedf(p.volume_db, 0.1)); r['katman_db_aktif_lmh'] = vols; ea.set_boost_active(true); await get_tree().create_timer(0.35).timeout; r['ers_dongu_calisiyor'] = ad.get_debug_state()['loops']['ers_loop']['playing']; ea.set_engine_active(false); ea.set_boost_active(false); r['katman_db_kapali'] = [snappedf(ea.get('_layer_players')[0].volume_db, 0.1), snappedf(ea.get('_layer_players')[3].volume_db, 0.1)]; ea.use_auto_profile(); r['profil_auto_son'] = ea.get_car_profile(); r['motor_bus_send'] = AudioServer.get_bus_send(eb); return r", timeout=20.0)
    ev("time_attack_modu", "var ad = get_node('/root/AudioDirector'); ad.set_mode('time_attack'); await get_tree().create_timer(0.95).timeout; return ad.get_debug_state()", timeout=15.0)
    ev("practice_yagmur_ers", "var ad = get_node('/root/AudioDirector'); ad.set_mode('practice'); ad.set_weather('rain'); ad.set_boost_active(true); await get_tree().create_timer(1.15).timeout; return ad.get_debug_state()", timeout=15.0)
    ev("dry_menu", "var ad = get_node('/root/AudioDirector'); ad.set_weather('dry'); ad.set_boost_active(false); ad.set_mode('menu'); await get_tree().create_timer(0.7).timeout; return ad.get_debug_state()", timeout=15.0)
    ev("pause_kontrol", "var ad = get_node('/root/AudioDirector'); ad.set_mode('race'); await get_tree().create_timer(1.0).timeout; var pos1 = ad.get_music_position(); get_tree().paused = true; var sfx_paused_ok = ad.play_sfx('ui_confirm'); await get_tree().create_timer(0.55).timeout; var st = ad.get_debug_state(); var pos2 = ad.get_music_position(); get_tree().paused = false; ad.set_mode('menu'); await get_tree().create_timer(0.3).timeout; return {'pos_before': pos1, 'pos_after': pos2, 'delta': pos2 - pos1, 'paused_music_playing': st['music_playing'], 'paused_mode': st['mode'], 'sfx_paused_ok': sfx_paused_ok, 'paused_flag_seen': st['paused'], 'track': st['track']}", timeout=20.0)
    OUT.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    print("yazildi:", OUT.name)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
