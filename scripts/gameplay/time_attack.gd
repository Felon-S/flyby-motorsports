extends RefCounted
## Flyby Motorsports Time Attack (SIRALAMA) session logic.
##
## Keeps three sector splits per lap, personal-best sectors, a live delta
## against the personal-best lap (projected at the same track distance), medal
## targets, a 3-lap session result and storage for the best-lap ghost replay.
## Pure logic: the race director feeds sector crossings, timing samples and the
## car transform; tests can drive it directly headlessly.

const TA_LAPS := 3
const SAMPLE_INTERVAL := 0.05
const MIN_VALID_LAP := 20.0
const GHOST_VERSION := 1

# Medal targets (seconds). Calibrated against the AI reference pace so Gold
# sits just above the quickest rival's race lap and Bronze is a clean lap for
# a careful human driver. See docs/ajan-raporu-modlar.md.
const GOLD_TIME := 96.0     # 1:36.000
const SILVER_TIME := 106.0  # 1:46.000
const BRONZE_TIME := 118.0  # 1:58.000
const MEDAL_GOLD := Color(1.0, 0.80, 0.22)
const MEDAL_SILVER := Color(0.80, 0.86, 0.94)
const MEDAL_BRONZE := Color(0.89, 0.56, 0.30)
const SECTOR_BEST := Color(0.78, 0.60, 1.0)

var car_id := "flyby_gtp"
var records_path := "user://flyby_records.cfg"
var ghost_prefix := "user://flyby_ghost_"
var total_laps := TA_LAPS

var laps_completed := 0
var finished := false
var best_lap_time := -1.0                 # career PB for this car
var best_lap_sectors := [-1.0, -1.0, -1.0] # sector splits of the PB lap
var best_sectors := [-1.0, -1.0, -1.0]     # career PB per sector
var session_best_lap := -1.0
var session_best_sectors := [-1.0, -1.0, -1.0]
var last_lap_time := -1.0
var last_sectors := [-1.0, -1.0, -1.0]
var lap_sectors := [-1.0, -1.0, -1.0]      # split END times of the current lap
var current_lap_valid := true
var delta := 0.0
var delta_available := false
var ghost_samples: Array = []
var ghost_lap_time := -1.0
var ghost_available := false
var last_result: Dictionary = {}

var _recording: Array = []
var _next_sample_t := 0.0
var _recording_on := false
var _dirty := false


func configure(p_car_id: String, p_records_path: String = "user://flyby_records.cfg", p_laps: int = TA_LAPS, p_ghost_prefix: String = "user://flyby_ghost_") -> void:
	car_id = p_car_id
	records_path = p_records_path
	total_laps = maxi(p_laps, 1)
	ghost_prefix = p_ghost_prefix
	_load_records()
	_load_ghost()
	reset_session()


func ghost_path() -> String:
	return ghost_prefix + car_id + ".json"


func reset_session() -> void:
	laps_completed = 0
	finished = false
	session_best_lap = -1.0
	session_best_sectors = [-1.0, -1.0, -1.0]
	last_lap_time = -1.0
	last_sectors = [-1.0, -1.0, -1.0]
	last_result = {}
	delta = 0.0
	delta_available = best_lap_time > 0.0
	_reset_lap_state()


func _reset_lap_state() -> void:
	lap_sectors = [-1.0, -1.0, -1.0]
	current_lap_valid = true
	delta = 0.0
	delta_available = best_lap_time > 0.0
	_recording = []
	_next_sample_t = 0.0
	_recording_on = false


## Starts timing/recording a fresh lap. Called when the car crosses the start
## line for the first time and at the beginning of every following lap.
func begin_lap() -> void:
	lap_sectors = [-1.0, -1.0, -1.0]
	current_lap_valid = true
	delta = 0.0
	delta_available = best_lap_time > 0.0
	_recording = []
	_next_sample_t = 0.0
	_recording_on = true


func mark_lap_invalid() -> void:
	current_lap_valid = false


## sector_number is 1 (end of S1) or 2 (end of S2); lap_time is the running lap
## clock at the crossing.
func on_sector(sector_number: int, lap_time: float) -> void:
	if lap_sectors[0] < 0.0:
		delta = 0.0
	if sector_number == 1:
		lap_sectors[0] = lap_time
	elif sector_number == 2 and lap_sectors[0] >= 0.0:
		lap_sectors[1] = lap_time


## Reference PB time at a lap fraction (0..1), linearly interpolated inside
## each PB sector split.
func reference_time_at(frac: float) -> float:
	if best_lap_time <= 0.0:
		return 0.0
	var f := clampf(frac, 0.0, 1.0)
	var s := _pb_splits()
	if f <= 1.0 / 3.0:
		return s[0] * (f * 3.0)
	if f <= 2.0 / 3.0:
		return s[0] + s[1] * ((f - 1.0 / 3.0) * 3.0)
	return s[0] + s[1] + s[2] * ((f - 2.0 / 3.0) * 3.0)


func _pb_splits() -> Array:
	var s := [float(best_lap_sectors[0]), float(best_lap_sectors[1]), float(best_lap_sectors[2])]
	var sum: float = float(s[0]) + float(s[1]) + float(s[2])
	if s[0] <= 0.0 or s[1] <= 0.0 or s[2] <= 0.0 or absf(sum - best_lap_time) > 0.25:
		var third: float = best_lap_time / 3.0
		return [third, third, third]
	return s


## Updates the live delta (elapsed lap time minus PB reference at the same
## track fraction). Positive = slower than the PB, negative = faster.
func update_delta(lap_time: float, lap_fraction: float) -> void:
	if best_lap_time <= 0.0:
		delta = 0.0
		delta_available = false
		return
	delta = lap_time - reference_time_at(lap_fraction)
	delta_available = true


# ---------------------------------------------------------------------------
# Ghost recording
# ---------------------------------------------------------------------------
func record_sample(t: float, xform: Transform3D, throttle: float, brake: float, steer: float) -> void:
	if not _recording_on:
		return
	if not _recording.is_empty() and t < _next_sample_t:
		return
	var q := xform.basis.get_rotation_quaternion().normalized()
	_recording.append([
		snappedf(t, 0.001),
		snappedf(xform.origin.x, 0.01), snappedf(xform.origin.y, 0.01), snappedf(xform.origin.z, 0.01),
		snappedf(q.x, 0.0001), snappedf(q.y, 0.0001), snappedf(q.z, 0.0001), snappedf(q.w, 0.0001),
		snappedf(throttle, 0.01), snappedf(brake, 0.01), snappedf(steer, 0.01),
	])
	_next_sample_t = t + SAMPLE_INTERVAL


func recording_count() -> int:
	return _recording.size()


func take_lap_samples() -> Array:
	_recording_on = false
	var out := _recording.duplicate(true)
	_recording = []
	return out


# ---------------------------------------------------------------------------
# Lap completion
# ---------------------------------------------------------------------------
## Completes the current lap. `valid_lap` is the race director's verdict
## (off-track / wrong way / respawn); the lap is also invalid when sector
## splits are missing. Returns a result dictionary for the HUD/overlay.
func complete_lap(lap_time: float, samples: Array = [], valid_lap: bool = true) -> Dictionary:
	last_lap_time = lap_time
	var t1 := float(lap_sectors[0])
	var t2 := float(lap_sectors[1])
	var split_ok := t1 > 0.0 and t2 > t1 and lap_time > t2
	var sectors := [-1.0, -1.0, -1.0]
	if split_ok:
		sectors = [t1, t2 - t1, lap_time - t2]
	var valid: bool = valid_lap and current_lap_valid and lap_time >= MIN_VALID_LAP and split_ok and float(sectors[2]) > 0.0
	var prev_pb := best_lap_time
	var lap_delta := 0.0
	if prev_pb > 0.0:
		lap_delta = lap_time - prev_pb
	var new_best := false
	var new_sector_best := [false, false, false]
	if valid:
		if session_best_lap < 0.0 or lap_time < session_best_lap:
			session_best_lap = lap_time
			session_best_sectors = sectors.duplicate()
		for i in 3:
			var sec: float = float(sectors[i])
			if float(best_sectors[i]) < 0.0 or sec < float(best_sectors[i]) - 0.0005:
				best_sectors[i] = sec
				new_sector_best[i] = true
				_dirty = true
		if prev_pb < 0.0 or lap_time < prev_pb - 0.0005:
			new_best = true
			best_lap_time = lap_time
			best_lap_sectors = sectors.duplicate()
			_dirty = true
			if samples.size() > 1:
				ghost_samples = samples.duplicate(true)
				ghost_lap_time = lap_time
				ghost_available = true
			save_ghost(lap_time, sectors, ghost_samples)
		if prev_pb <= 0.0:
			lap_delta = 0.0
		if _dirty:
			_save_records()
			_dirty = false
	else:
		lap_delta = 0.0
	last_sectors = sectors.duplicate()
	laps_completed += 1
	finished = laps_completed >= total_laps
	var res := {
		"valid": valid,
		"lap_time": lap_time,
		"sectors": sectors.duplicate(),
		"delta": lap_delta,
		"had_pb": prev_pb > 0.0,
		"new_best": new_best,
		"new_sector_best": new_sector_best,
		"session_best": session_best_lap,
		"session_best_sectors": session_best_sectors.duplicate(),
		"pb": best_lap_time,
		"best_sectors": best_sectors.duplicate(),
		"medal": medal_for(lap_time) if valid else "",
		"finished": finished,
		"laps_completed": laps_completed,
		"total_laps": total_laps,
	}
	last_result = res
	_reset_lap_state()
	if not finished:
		begin_lap()
	return res


# ---------------------------------------------------------------------------
# Medal targets & HUD helpers
# ---------------------------------------------------------------------------
func medal_for(t: float) -> String:
	if t <= 0.0:
		return ""
	if t < GOLD_TIME:
		return "ALTIN"
	if t < SILVER_TIME:
		return "GÜMÜŞ"
	if t < BRONZE_TIME:
		return "BRONZ"
	return ""


func medal_color(medal_name: String) -> Color:
	match medal_name:
		"ALTIN":
			return MEDAL_GOLD
		"GÜMÜŞ":
			return MEDAL_SILVER
		"BRONZ":
			return MEDAL_BRONZE
	return Color(0.55, 0.62, 0.69)


static func fmt_time(t: float) -> String:
	if t < 0.0:
		return "--:--.---"
	var total_ms := int(round(t * 1000.0))
	var mins := int(total_ms / 60000)
	var rem := total_ms % 60000
	return "%d:%02d.%03d" % [mins, int(rem / 1000), rem % 1000]


func fmt_gap(t: float) -> String:
	if t < 0.0:
		return "--:--.---"
	var total_ms := int(round(t * 1000.0))
	var mins := int(total_ms / 60000)
	var rem := total_ms % 60000
	if mins > 0:
		return "+%d:%02d.%03d" % [mins, int(rem / 1000), rem % 1000]
	return "+%d.%03d" % [int(rem / 1000), rem % 1000]


## Presentation state for the three sector boxes of the HUD.
func sector_display(i: int) -> Dictionary:
	var out := {"time": -1.0, "best": float(best_sectors[i]), "done": false, "is_best": false}
	if i < 2 and float(lap_sectors[i]) > 0.0:
		var end_t := float(lap_sectors[i])
		var start_t := float(lap_sectors[i - 1]) if i > 0 else 0.0
		var split := end_t - start_t
		out["time"] = split
		out["done"] = true
		var best := float(best_sectors[i])
		# Highlight while the sector is still being driven: a split at or under
		# the standing PB sector is a new personal best (committed at lap end).
		out["is_best"] = best > 0.0 and split <= best + 0.0006
	return out


## Next medal target to chase, for the HUD strip.
func hud_goal() -> Dictionary:
	var earned := medal_for(session_best_lap) if session_best_lap > 0.0 else ""
	if earned == "ALTIN":
		return {"label": "ALTIN KAZANILDI", "value": "< " + fmt_time(GOLD_TIME), "color": MEDAL_GOLD}
	if earned == "GÜMÜŞ":
		return {"label": "HEDEF ALTIN", "value": "< " + fmt_time(GOLD_TIME), "color": MEDAL_GOLD}
	if earned == "BRONZ":
		return {"label": "HEDEF GÜMÜŞ", "value": "< " + fmt_time(SILVER_TIME), "color": MEDAL_SILVER}
	if earned == "":
		if session_best_lap > 0.0:
			return {"label": "HEDEF BRONZ", "value": "< " + fmt_time(BRONZE_TIME), "color": MEDAL_BRONZE}
	return {"label": "HEDEF ALTIN", "value": "< " + fmt_time(GOLD_TIME), "color": MEDAL_GOLD}


# ---------------------------------------------------------------------------
# Persistence (records merge into the shared ConfigFile; ghost is JSON)
# ---------------------------------------------------------------------------
func _load_records() -> void:
	best_lap_time = -1.0
	best_sectors = [-1.0, -1.0, -1.0]
	best_lap_sectors = [-1.0, -1.0, -1.0]
	var cfg := ConfigFile.new()
	if cfg.load(records_path) != OK:
		return
	var p := car_id + "_"
	var pb := float(cfg.get_value("time_attack", p + "best_lap", -1.0))
	if pb > 0.0:
		best_lap_time = pb
		best_lap_sectors = [
			float(cfg.get_value("time_attack", p + "pb_s1", -1.0)),
			float(cfg.get_value("time_attack", p + "pb_s2", -1.0)),
			float(cfg.get_value("time_attack", p + "pb_s3", -1.0)),
		]
		best_sectors = [
			float(cfg.get_value("time_attack", p + "best_s1", -1.0)),
			float(cfg.get_value("time_attack", p + "best_s2", -1.0)),
			float(cfg.get_value("time_attack", p + "best_s3", -1.0)),
		]


func _save_records() -> void:
	var cfg := ConfigFile.new()
	cfg.load(records_path)
	var p := car_id + "_"
	cfg.set_value("time_attack", p + "best_lap", best_lap_time)
	cfg.set_value("time_attack", p + "pb_s1", float(best_lap_sectors[0]))
	cfg.set_value("time_attack", p + "pb_s2", float(best_lap_sectors[1]))
	cfg.set_value("time_attack", p + "pb_s3", float(best_lap_sectors[2]))
	cfg.set_value("time_attack", p + "best_s1", float(best_sectors[0]))
	cfg.set_value("time_attack", p + "best_s2", float(best_sectors[1]))
	cfg.set_value("time_attack", p + "best_s3", float(best_sectors[2]))
	cfg.save(records_path)


func save_ghost(lap_time: float, sectors: Array, samples: Array) -> bool:
	if samples.size() < 2:
		return false
	var payload := {
		"version": GHOST_VERSION,
		"car_id": car_id,
		"lap_time": lap_time,
		"sectors": [float(sectors[0]), float(sectors[1]), float(sectors[2])],
		"sample_interval": SAMPLE_INTERVAL,
		"samples": samples,
	}
	var f := FileAccess.open(ghost_path(), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(payload))
	f.close()
	return true


func _load_ghost() -> void:
	ghost_samples = []
	ghost_lap_time = -1.0
	ghost_available = false
	if not FileAccess.file_exists(ghost_path()):
		return
	var f := FileAccess.open(ghost_path(), FileAccess.READ)
	if f == null:
		return
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	var samples = data.get("samples", [])
	if not (samples is Array) or samples.size() < 2:
		return
	ghost_samples = samples
	ghost_lap_time = float(data.get("lap_time", -1.0))
	ghost_available = ghost_lap_time > 0.0
