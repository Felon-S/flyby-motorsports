extends Node3D
## Flyby Motorsports race session: 4 kinematic AI rivals + the physics player.
##
## Owns the shared speed profile (corner limit from curvature, backward braking
## pass, forward acceleration pass), the grid, live standings, gaps and the
## final classification. Deterministic for a given RNG seed, so race logic can
## be simulated headlessly far faster than real time.

const AiRacerScript := preload("res://scripts/gameplay/ai_racer.gd")

const DEFAULT_LAPS := 4
# Grid slots P1..P5 measured in centerline samples behind the start line and
# lateral offset in metres (positive = right). The player takes the last slot.
const GRID_BACK_SAMPLES := [12.0, 18.0, 24.0, 30.0, 36.0]
const GRID_LATERAL := [-1.55, 1.55, -1.55, 1.55, -1.55]

const TOP_SPEED := 69.5           # m/s (~250 km/h) for pace 1.0
const LATERAL_ACCEL := 17.0       # m/s^2 cornering budget for pace 1.0
const BRAKE_DECEL := 20.0         # m/s^2 planning deceleration
const ACCEL_BASE := 9.8           # m/s^2 launch acceleration budget
# Single tuning knob for the whole AI pace: multiplies every target speed in
# the shared profile (lap time scales roughly as 1 / factor). Calibrated on the
# baseline car for ~1:35..1:45 AI laps; re-calibrate with the vehicle physics
# profile after integration (all AI lap times move together with this value).
# Tur 3 physics fix (linear damp removed, top speed ~300 km/h) sonrasi
# kalibre edildi: AI en iyi turlari ~1:44.7-1:52.6, 4 tur ~7:07-7:37.
const AI_BASE_SPEED_FACTOR := 1.12

# P1..P4. Race pace is deliberately not in grid order: the quick Katana GP and
# Nordic Motor cars start from the back and have to overtake, while Veloce's
# polesitter defends a slower race pace.
var driver_pool: Array[Dictionary] = [
	{"id": "ai_veloce", "name": "S. YILMAZ", "team": "VELOCE RACING", "number": 7,
		"color": Color(0.94, 0.32, 0.25), "paint": Color(0.70, 0.12, 0.11),
		"pace": 0.945, "mistake_rate": 0.040,
		"aggression": 0.55, "reaction": 0.24, "lane_wave": 0.30, "phase": 0.4, "top_speed": 69.0},
	{"id": "ai_corsa", "name": "D. RICCI", "team": "CORSA NERA", "number": 12,
		"color": Color(0.30, 0.54, 0.98), "paint": Color(0.14, 0.28, 0.66),
		"pace": 0.918, "mistake_rate": 0.060,
		"aggression": 0.42, "reaction": 0.32, "lane_wave": 0.38, "phase": 2.1, "top_speed": 68.0},
	{"id": "ai_nordic", "name": "K. ANDERSEN", "team": "NORDIC MOTOR", "number": 21,
		"color": Color(0.24, 0.84, 0.52), "paint": Color(0.09, 0.44, 0.27),
		"pace": 0.972, "mistake_rate": 0.035,
		"aggression": 0.68, "reaction": 0.19, "lane_wave": 0.28, "phase": 4.0, "top_speed": 69.2},
	{"id": "ai_katana", "name": "T. OKADA", "team": "KATANA GP", "number": 44,
		"color": Color(1.0, 0.80, 0.24), "paint": Color(0.86, 0.62, 0.18),
		"pace": 0.995, "mistake_rate": 0.030,
		"aggression": 0.80, "reaction": 0.14, "lane_wave": 0.32, "phase": 5.3, "top_speed": 69.6},
]

var main = null
var track: RaceTrack
var player: PrototypeCar
var total_laps := DEFAULT_LAPS
var ai_racers: Array = []
var profile_v := PackedFloat32Array()

var elapsed := 0.0
var started := false
var player_finished := false
var player_finish_time := -1.0
var player_finish_position := -1
var player_total_time := 0.0
var player_last_lap := -1.0
var player_best_lap := -1.0
var player_laps_done := 0
var results: Array[Dictionary] = []
var position_changes := 0
var rng := RandomNumberGenerator.new()
var _last_order: Array = []
var _configured := false


func configure(p_main, p_track: RaceTrack, p_car: PrototypeCar, laps: int = DEFAULT_LAPS, seed_value: int = 20261218) -> void:
	main = p_main
	track = p_track
	player = p_car
	total_laps = maxi(laps, 1)
	rng.seed = seed_value
	elapsed = 0.0
	started = false
	player_finished = false
	player_finish_time = -1.0
	player_finish_position = -1
	player_total_time = 0.0
	player_last_lap = -1.0
	player_best_lap = -1.0
	player_laps_done = 0
	results.clear()
	position_changes = 0
	_last_order.clear()
	_clear_racers()
	_build_profile()
	_spawn_ai()
	_configured = true


func _clear_racers() -> void:
	for ai in ai_racers:
		if is_instance_valid(ai):
			ai.queue_free()
	ai_racers.clear()


func _build_profile() -> void:
	profile_v = PackedFloat32Array()
	if track == null or track.centerline.size() < 16:
		return
	var n := track.centerline.size()
	var length := track.track_length
	var ds := length / float(n)
	var pv := PackedFloat32Array()
	pv.resize(n)
	# 1) Cornering speed limit from local curvature.
	for i in n:
		var t_prev: Vector3 = track.tangents[posmod(i - 1, n)]
		var t_next: Vector3 = track.tangents[posmod(i + 1, n)]
		var angle := t_prev.angle_to(t_next)
		var kappa := absf(angle) / (2.0 * ds)
		var v := sqrt(LATERAL_ACCEL / maxf(kappa, 0.00001))
		pv[i] = minf(TOP_SPEED, v)
	# 2) Backward pass: every point must be reachable from the next one under
	#    braking. Several wraps converge the closed circuit.
	for _pass in 4:
		for j in range(n - 1, -1, -1):
			var nxt := pv[(j + 1) % n]
			pv[j] = minf(pv[j], sqrt(nxt * nxt + 2.0 * BRAKE_DECEL * ds))
	# 3) Forward pass: acceleration capability limits how quickly speed builds.
	for _pass in 2:
		for j in n:
			var prv := pv[posmod(j - 1, n)]
			var a := _accel_cap(prv)
			pv[j] = minf(pv[j], sqrt(prv * prv + 2.0 * a * ds))
	# 4) Apply the single global pace factor used for calibration.
	for j in n:
		pv[j] *= AI_BASE_SPEED_FACTOR
	profile_v = pv


func _accel_cap(v: float) -> float:
	return ACCEL_BASE * clampf(1.18 - v / (TOP_SPEED * 1.12), 0.20, 1.0)


func _spawn_ai() -> void:
	if track == null:
		return
	var n := track.centerline.size()
	var length := track.track_length
	var spacing := length / float(n)
	for i in driver_pool.size():
		var slot := i
		if slot >= GRID_BACK_SAMPLES.size():
			break
		var ai := AiRacerScript.new()
		ai.name = "AiRacer%d" % (i + 1)
		add_child(ai)
		var idx := posmod(track.start_index - int(GRID_BACK_SAMPLES[slot]), n)
		var grid_distance := fposmod(float(idx) * spacing, length)
		var driver: Dictionary = driver_pool[i].duplicate(true)
		ai.configure(track, driver, length, total_laps, grid_distance, GRID_LATERAL[slot])
		ai_racers.append(ai)


func get_ai_count() -> int:
	return ai_racers.size()


# ---------------------------------------------------------------------------
# Player grid helpers (used by the race director)
# ---------------------------------------------------------------------------
func player_grid_slot() -> int:
	return mini(driver_pool.size(), GRID_BACK_SAMPLES.size() - 1)


func player_grid_index() -> int:
	var n := track.centerline.size()
	var slot := player_grid_slot()
	return posmod(track.start_index - int(GRID_BACK_SAMPLES[slot]), n)


func player_grid_transform() -> Transform3D:
	var idx := player_grid_index()
	var xf: Transform3D = track.transform_at_progress(idx, 0.58)
	xf.origin += track.right_vectors[idx] * GRID_LATERAL[player_grid_slot()]
	return xf


# ---------------------------------------------------------------------------
# Session control
# ---------------------------------------------------------------------------
func begin() -> void:
	elapsed = 0.0
	started = true
	_last_order = _order_ids()


func stop() -> void:
	started = false


func tick(delta: float) -> void:
	if not started or not _configured:
		return
	elapsed += delta
	var snapshot: Array = []
	for ai in ai_racers:
		if not is_instance_valid(ai):
			continue
		snapshot.append({"id": ai.id, "progress": ai.race_progress(), "lane": ai.lane, "speed": ai.speed})
	if not player_finished and is_instance_valid(player):
		snapshot.append({"id": "player", "progress": player_race_progress(), "lane": player_lateral(), "speed": maxf(player.speed_ms, 0.0)})
	for ai in ai_racers:
		if is_instance_valid(ai):
			ai.step(delta, elapsed, profile_v, snapshot, rng)
	_update_positions()


## Fast-forwards the race logic for tests/calibration without waiting in real
## time. Node transforms are updated on every step, exactly like gameplay.
func advance(seconds: float, step: float = 1.0 / 60.0) -> void:
	var remaining := maxf(seconds, 0.0)
	var guard := 0
	while remaining > 0.00001 and guard < 2000000:
		var dt := minf(step, remaining)
		tick(dt)
		remaining -= dt
		guard += 1


func _order_ids() -> Array:
	var order: Array = []
	for e in _build_entries():
		order.append(e["id"])
	return order


func _update_positions() -> void:
	var entries := _build_entries()
	var order: Array = []
	for i in entries.size():
		order.append(entries[i]["id"])
		var ai = entries[i].get("ai")
		if ai != null:
			ai.race_position = i + 1
	if not _last_order.is_empty():
		for i in order.size():
			for j in range(i + 1, order.size()):
				var before_i := _last_order.find(order[i])
				var before_j := _last_order.find(order[j])
				if before_i >= 0 and before_j >= 0 and before_i > before_j:
					position_changes += 1
	_last_order = order


# ---------------------------------------------------------------------------
# Progress / standings
# ---------------------------------------------------------------------------
func player_race_progress() -> float:
	if main != null and main.has_method("get_player_race_progress"):
		return float(main.get_player_race_progress())
	if is_instance_valid(player) and track != null:
		return float(track.closest_index(player.global_position, -1)) / float(track.centerline.size()) * track.track_length
	return 0.0


func player_lateral() -> float:
	if not is_instance_valid(player) or track == null or main == null:
		return 0.0
	var idx: int = main._track_index
	if idx < 0 or idx >= track.centerline.size():
		return 0.0
	var offset: Vector3 = player.global_position - track.centerline[idx]
	return offset.dot(track.right_vectors[idx])


func _build_entries() -> Array:
	var entries: Array = []
	for ai in ai_racers:
		if not is_instance_valid(ai):
			continue
		entries.append({
			"id": ai.id, "is_player": false, "ai": ai,
			"finished": ai.finished, "finish_time": ai.finish_time,
			"progress": ai.race_progress(), "speed": maxf(ai.speed, 18.0),
		})
	var player_speed := 18.0
	if is_instance_valid(player):
		player_speed = maxf(player.speed_ms, 18.0)
	entries.append({
		"id": "player", "is_player": true, "ai": null,
		"finished": player_finished, "finish_time": player_finish_time,
		"progress": player_race_progress(), "speed": player_speed,
	})
	entries.sort_custom(_entry_before)
	return entries


func _entry_before(a: Dictionary, b: Dictionary) -> bool:
	var af: bool = bool(a["finished"])
	var bf: bool = bool(b["finished"])
	if af and bf:
		return float(a["finish_time"]) < float(b["finish_time"])
	if af != bf:
		return af
	return float(a["progress"]) > float(b["progress"])


func get_player_position() -> int:
	var entries := _build_entries()
	for i in entries.size():
		if bool(entries[i]["is_player"]):
			return i + 1
	return 1


func get_standings() -> Array:
	var out: Array = []
	var entries := _build_entries()
	for i in entries.size():
		var e: Dictionary = entries[i]
		out.append({"pos": i + 1, "id": e["id"], "is_player": bool(e["is_player"]), "finished": bool(e["finished"]), "progress": float(e["progress"])})
	return out


## Live timing gaps for the HUD. ahead/behind are seconds; -1 means none.
func get_gaps() -> Dictionary:
	var entries := _build_entries()
	var idx := 0
	for i in entries.size():
		if bool(entries[i]["is_player"]):
			idx = i
			break
	var length := track.track_length if track != null else 5793.0
	var finish_progress := float(total_laps) * length
	var out := {
		"position": idx + 1,
		"total": entries.size(),
		"ahead": -1.0, "behind": -1.0,
		"ahead_name": "", "behind_name": "",
	}
	var cur: Dictionary = entries[idx]
	var p_prog: float = minf(float(cur["progress"]), finish_progress)
	if idx > 0:
		var a: Dictionary = entries[idx - 1]
		var a_prog: float = minf(float(a["progress"]), finish_progress)
		var ref_speed: float = maxf(float(cur["speed"]), 25.0)
		out["ahead"] = maxf((a_prog - p_prog) / ref_speed, 0.0)
		out["ahead_name"] = _entry_name(a)
	if idx + 1 < entries.size():
		var b: Dictionary = entries[idx + 1]
		var b_prog: float = minf(float(b["progress"]), finish_progress)
		var b_speed: float = maxf(float(b["speed"]), 25.0)
		out["behind"] = maxf((p_prog - b_prog) / b_speed, 0.0)
		out["behind_name"] = _entry_name(b)
	return out


func _entry_name(entry: Dictionary) -> String:
	if bool(entry["is_player"]):
		return "SEN"
	var ai = entry.get("ai")
	if ai != null and is_instance_valid(ai):
		return ai.driver_name
	return "RAKİP"


# ---------------------------------------------------------------------------
# Player laps / finish
# ---------------------------------------------------------------------------
## Called by the race director for every completed player lap. Returns
## {finished, lap, position}.
func on_player_lap(lap_time: float, valid_lap: bool) -> Dictionary:
	player_laps_done += 1
	player_last_lap = lap_time
	player_total_time += lap_time
	if valid_lap and (player_best_lap < 0.0 or lap_time < player_best_lap):
		player_best_lap = lap_time
	var info := {"finished": false, "lap": player_laps_done, "position": get_player_position()}
	if player_laps_done >= total_laps and not player_finished:
		player_finished = true
		# Sum of lap times in real play; max() also keeps the clock consistent
		# when lap times were injected synthetically (tests / fast-forward).
		player_finish_time = maxf(player_total_time, elapsed)
		_finalize_results()
		info["finished"] = true
		info["position"] = player_finish_position
	return info


func _finalize_results() -> void:
	results.clear()
	if track == null:
		return
	var length := track.track_length
	var rows: Array[Dictionary] = []
	for ai in ai_racers:
		if not is_instance_valid(ai):
			continue
		var row := {
			"name": ai.driver_name, "team": ai.team_name, "number": ai.car_number,
			"color": ai.color, "is_player": false, "car_id": "ai_" + ai.id,
			"best_lap": ai.best_lap_time, "laps": total_laps, "projected": false,
			"time": ai.finish_time,
		}
		if not ai.finished:
			var remaining := maxf(float(total_laps) * length - ai.race_progress(), 0.0)
			var avg_speed := maxf(ai.speed, 26.0)
			row["time"] = player_finish_time + remaining / avg_speed
			row["projected"] = true
		rows.append(row)
	rows.append({
		"name": "SEN", "team": "FLYBY MOTORSPORTS", "number": 1,
		"color": Color(1.0, 0.356, 0.078), "is_player": true,
		"car_id": String(main.get_current_car_id()) if main != null and main.has_method("get_current_car_id") else "flyby_gtp",
		"best_lap": player_best_lap, "laps": total_laps, "projected": false,
		"time": player_finish_time,
	})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["time"]) < float(b["time"]))
	var winner_time := float(rows[0]["time"])
	for i in rows.size():
		rows[i]["pos"] = i + 1
		rows[i]["gap"] = float(rows[i]["time"]) - winner_time
		if bool(rows[i]["is_player"]):
			player_finish_position = i + 1
	results = rows


func reference_lap_estimate() -> float:
	if profile_v.is_empty() or track == null:
		return -1.0
	var ds := track.track_length / float(profile_v.size())
	var total := 0.0
	for v in profile_v:
		total += ds / maxf(v, 1.0)
	return total
