class_name TireModel
extends RefCounted
## Normalised combined-slip tire model.
##
## The real Pacejka Magic Formula is normalised around its peak here:
## a slip vector is built from normalised longitudinal and lateral slip,
## one force curve is evaluated, and the result is split back into the two
## directions. That naturally creates a friction ellipse, so adding throttle
## while cornering consumes lateral grip (power oversteer) and braking while
## turning can lock a wheel and make it wash out.

const COMPOUND_SOFT := 0
const COMPOUND_MEDIUM := 1
const COMPOUND_HARD := 2

const PEAK_SLIP_RATIO := 0.12
const PEAK_SLIP_ANGLE_DEG := 6.2
const PEAK_SLIP_ANGLE := 6.2 * PI / 180.0
const PEAK_TAN := tan(PEAK_SLIP_ANGLE)

static func compound_name(c: int) -> String:
	match c:
		COMPOUND_SOFT:
			return "YUMUŞAK"
		COMPOUND_HARD:
			return "SERT"
		_:
			return "ORTA"


static func compound_short(c: int) -> String:
	match c:
		COMPOUND_SOFT:
			return "S"
		COMPOUND_HARD:
			return "H"
		_:
			return "M"


static func compound_grip_mult(c: int) -> float:
	match c:
		COMPOUND_SOFT:
			return 1.12
		COMPOUND_HARD:
			return 0.91
		_:
			return 1.00


static func compound_wear_mult(c: int) -> float:
	match c:
		COMPOUND_SOFT:
			return 1.55
		COMPOUND_HARD:
			return 0.58
		_:
			return 1.00


static func compound_color(c: int) -> Color:
	match c:
		COMPOUND_SOFT:
			return Color(1.0, 0.23, 0.19)
		COMPOUND_HARD:
			return Color(0.90, 0.95, 0.98)
		_:
			return Color(1.0, 0.82, 0.16)


## Returns the force as a fraction of mu * Fz.
## x = longitudinal (forward positive), y = lateral (wheel-right positive).
static func combined_force(slip_ratio: float, slip_angle: float) -> Vector2:
	var sx := slip_ratio / PEAK_SLIP_RATIO
	var sy := tan(clampf(slip_angle, -1.5, 1.5)) / PEAK_TAN
	var s_long := sqrt(sx * sx + (sy * 0.85) * (sy * 0.85))
	var s_lat := sqrt((sx * 0.70) * (sx * 0.70) + sy * sy)
	var fx := (force_curve(s_long) * sx / s_long) if s_long > 0.00001 else 0.0
	var fy := (force_curve(s_lat) * sy / s_lat) if s_lat > 0.00001 else 0.0
	return Vector2(fx, fy)


## Force vs. normalised slip. Peaks exactly at 1.0 and falls off gently
## beyond the peak, simulating a slick tire losing grip when sliding.
static func force_curve(x: float) -> float:
	if x <= 0.0:
		return 0.0
	if x < 1.0:
		return sin(pow(x, 0.85) * PI * 0.5)
	return 1.0 - 0.10 * (1.0 - exp(-(x - 1.0) * 0.75))


## Tire load sensitivity: a heavily loaded tire has slightly less mu.
static func load_sensitivity(load_n: float) -> float:
	return clampf(1.0 - 0.000038 * maxf(load_n - 2500.0, 0.0), 0.84, 1.02)


## Longitudinal slip ratio from wheel surface speed and ground speed.
## The speed floor keeps the equation well behaved at a standing start.
static func slip_ratio(wheel_surface_speed: float, ground_speed: float) -> float:
	return (wheel_surface_speed - ground_speed) / maxf(absf(ground_speed), 2.5)


## Slip angle from lateral and longitudinal contact-patch velocities.
static func slip_angle(lateral_speed: float, longitudinal_speed: float) -> float:
	return atan2(lateral_speed, maxf(absf(longitudinal_speed), 1.5))


## Normalised combined slip, used by skid marks, audio and telemetry.
static func combined_slip(slip_ratio: float, slip_angle: float) -> float:
	var sx := slip_ratio / PEAK_SLIP_RATIO
	var sy := tan(clampf(slip_angle, -1.5, 1.5)) / PEAK_TAN
	return sqrt(sx * sx + sy * sy)
