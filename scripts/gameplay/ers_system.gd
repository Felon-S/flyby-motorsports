extends RefCounted
## Flyby Motorsports ERS (Energy Recovery System) / overtake boost model.
##
## Pure, deterministic logic with no scene dependencies so it can be unit-tested
## headlessly. The race director calls update() every physics tick with the
## driver's pedals and speed, then mirrors boost_scale onto the car
## (`car.boost_scale`) when the vehicle script exposes that property.
##
## Rules:
##  - Starts every driving session with 60 % energy; the menu holds 0 %.
##  - Holding the boost deploys extra torque (boost_scale ~1.24..1.30) and
##    drains energy; it stops automatically at 0 % and latches until released.
##  - Braking above 30 km/h harvests quickly (proportional to brake pressure).
##  - Partial throttle / coasting above 45 km/h harvests slowly; full throttle
##    never charges. Energy never exceeds 100 %.

const MAX_ENERGY := 100.0
const START_ENERGY := 60.0
const DRAIN_RATE := 10.0             # %/s while deploying
const BRAKE_RECHARGE_RATE := 24.0    # %/s at full brake, above BRAKE_MIN_SPEED_KMH
const PARTIAL_RECHARGE_RATE := 5.5   # %/s while coasting / light throttle
const BRAKE_MIN_SPEED_KMH := 30.0
const PARTIAL_MIN_SPEED_KMH := 45.0
const FULL_THROTTLE := 0.82          # at/above this throttle there is no harvest
const DEPLOY_MIN_THROTTLE := 0.10    # blipping the throttle is not a deployment
const BOOST_BY_CAR := {
	"flyby_gtp": 1.28,
	"apex_v10": 1.24,
	"monza_lmh": 1.30,
	"vortex_gt3": 1.26,
	"aurora_lmh": 1.29,
}
const DEFAULT_BOOST := 1.28

var energy := 0.0
var holding := false
var active := false
var depleted := false
var charging := false
var boost_scale := 1.0
var max_boost := DEFAULT_BOOST
var car_id := "flyby_gtp"
var ready_for_session := false
var deployed_seconds := 0.0
var harvested_seconds := 0.0


func reset_for_menu() -> void:
	energy = 0.0
	holding = false
	active = false
	depleted = false
	charging = false
	boost_scale = 1.0
	ready_for_session = false


func reset_for_session(id: String = "") -> void:
	if not id.is_empty():
		car_id = id
	max_boost = float(BOOST_BY_CAR.get(car_id, DEFAULT_BOOST))
	energy = START_ENERGY
	holding = false
	active = false
	depleted = false
	charging = false
	boost_scale = 1.0
	ready_for_session = true
	deployed_seconds = 0.0
	harvested_seconds = 0.0


func configure_car(id: String) -> void:
	car_id = id
	max_boost = float(BOOST_BY_CAR.get(car_id, DEFAULT_BOOST))
	if not active:
		boost_scale = 1.0


## Stops deployment immediately (finish line, pause-to-menu, respawn helper).
func stop_deploy() -> void:
	active = false
	depleted = false
	charging = false
	boost_scale = 1.0


## Advances the energy model for one tick.
## driving: true only while the car is actually under player control in a
## session (race / time attack / practice); false in menus, countdown and
## after the finish line.
func update(delta: float, throttle: float, brake: float, speed_kmh: float, driving: bool) -> void:
	if delta <= 0.0:
		return
	charging = false
	if not driving:
		active = false
		boost_scale = 1.0
		return

	if not holding:
		depleted = false

	var thr := clampf(throttle, 0.0, 1.0)
	var brk := clampf(brake, 0.0, 1.0)
	var speed := maxf(speed_kmh, 0.0)

	if holding and not depleted and energy > 0.0 and thr >= DEPLOY_MIN_THROTTLE:
		active = true
		energy -= DRAIN_RATE * delta
		deployed_seconds += delta
		if energy <= 0.0:
			energy = 0.0
			active = false
			depleted = true
	else:
		active = false
		# Harvest only while not deploying.
		if brk >= 0.08 and speed > BRAKE_MIN_SPEED_KMH:
			energy += BRAKE_RECHARGE_RATE * brk * delta
			harvested_seconds += delta
			charging = true
		elif brk < 0.08 and speed > PARTIAL_MIN_SPEED_KMH and thr < FULL_THROTTLE:
			var factor := clampf((FULL_THROTTLE - thr) / FULL_THROTTLE, 0.0, 1.0)
			if factor > 0.0:
				energy += PARTIAL_RECHARGE_RATE * factor * delta
				harvested_seconds += delta
				charging = true
	energy = clampf(energy, 0.0, MAX_ENERGY)
	boost_scale = max_boost if active else 1.0


func energy_ratio() -> float:
	return clampf(energy / MAX_ENERGY, 0.0, 1.0)


func status_text() -> String:
	if active:
		return "BOOST AKTİF"
	if depleted:
		return "BOŞALDI · BIRAK"
	if charging:
		return "ŞARJ EDİYOR"
	if ready_for_session and energy <= 0.01:
		return "BOŞ"
	return "HAZIR"
