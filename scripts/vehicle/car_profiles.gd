class_name CarProfiles
extends RefCounted
## Flyby Motorsports — vehicle physics + visual profiles.
##
## Single source of truth for every selectable car. PrototypeCar.apply_car_config()
## copies the physics block into its runtime properties; CarVisual reads visual().
## Values for TRELLIS cars come from tools/trellis/process_vehicle.py metadata
## (assets/models/trellis/<id>/<id>.meta.json): wheelbase, track and wheel radii
## are measured from the generated model so the visual and physics wheels match.

const DEFAULT_ID := "flyby_gtp"

const RPM_POINTS_GTP := [1000.0, 2000.0, 3000.0, 4000.0, 5000.0, 6000.0, 7000.0, 7600.0, 8200.0]
const TORQUE_POINTS_GTP := [310.0, 455.0, 545.0, 605.0, 638.0, 640.0, 585.0, 535.0, 455.0]
const GEAR_RATIOS_GTP := [3.40, 2.55, 2.00, 1.62, 1.34, 1.12]


static func has_profile(car_id: String) -> bool:
	return car_id in ["flyby_gtp", "apex_v10", "monza_lmh", "vortex_gt3", "aurora_lmh"]


static func physics(car_id: String) -> Dictionary:
	match car_id:
		"apex_v10":
			return _apex_v10()
		"monza_lmh":
			return _monza_lmh()
		"vortex_gt3":
			return _vortex_gt3()
		"aurora_lmh":
			return _aurora_lmh()
		_:
			return _flyby_gtp()


static func visual(car_id: String) -> Dictionary:
	match car_id:
		"apex_v10":
			return {
				"legacy": false,
				"scene": "res://assets/models/trellis/apex_v10/apex_v10.glb",
				"mesh_ground_y": 0.0,
				"ground_clearance": 0.008,
				"arch_offsets": [0.0, 0.0, 0.0, 0.0],
			}
		"monza_lmh":
			return {
				"legacy": false,
				"scene": "res://assets/models/trellis/monza_lmh/monza_lmh.glb",
				"mesh_ground_y": 0.0,
				"ground_clearance": 0.008,
				"arch_offsets": [0.0, 0.0, 0.0, 0.0],
			}
		"vortex_gt3":
			return {
				"legacy": false,
				"scene": "res://assets/models/trellis/vortex_gt3/vortex_gt3.glb",
				"mesh_ground_y": 0.0,
				"ground_clearance": 0.008,
				"arch_offsets": [0.0, 0.0, 0.0, 0.0],
			}
		"aurora_lmh":
			return {
				"legacy": false,
				"scene": "res://assets/models/trellis/aurora_lmh/aurora_lmh.glb",
				"mesh_ground_y": 0.0,
				"ground_clearance": 0.008,
				"arch_offsets": [0.0, 0.0, 0.0, 0.0],
			}
		_:
			# Original "Midnight Velocity" Meshy model — untouched behaviour.
			return {
				"legacy": true,
				"scene": "res://assets/models/car_visual.glb",
				"mesh_ground_y": -0.56,
				"ground_clearance": 0.0256,
				"arch_offsets": [-0.017, 0.057, 0.004, 0.014],
			}


# ---------------------------------------------------------------------------
# Baseline: MIDNIGHT VELOCITY GT-P (all baseline values, unchanged behaviour)
# ---------------------------------------------------------------------------
static func _flyby_gtp() -> Dictionary:
	return {
		"id": "flyby_gtp",
		"name": "MIDNIGHT VELOCITY GT-P",
		"mass_kg": 1000.0,
		"wheelbase": 2.76,
		"track_width": 1.86,
		"aero_front_coeff": 1.8,
		"aero_rear_coeff": 2.3,
		# Drag retuned for the now-zero linear damping world: with Cd 0.92 the
		# aerodynamic + wheel-bearing resistance balanced at ~283 km/h; Cd 0.70
		# lets the car pull to ~303 km/h in 6th (drag-limited, not redline-limited).
		"drag_coeff": 0.70,
		"rest_length": 0.37,
		"max_length": 0.46,
		"min_length": 0.16,
		"spring_front": 76000.0,
		"spring_rear": 82000.0,
		"damper_bump_front": 5200.0,
		"damper_rebound_front": 7200.0,
		"damper_bump_rear": 5800.0,
		"damper_rebound_rear": 8000.0,
		"arb_front": 22000.0,
		"arb_rear": 13000.0,
		"mu_front": 1.62,
		"mu_rear": 1.70,
		"front_radius": 0.336,
		"rear_radius": 0.35,
		"idle_rpm": 1100.0,
		"redline_rpm": 8200.0,
		"auto_up_rpm": 7560.0,
		"auto_down_rpm": 3150.0,
		# 3.00 (was 3.25): taller final drive so 6th is usable for 300+ km/h now
		# that the phantom linear damping (old 170 km/h cap) is gone.
		"final_drive": 3.00,
		"drivetrain_efficiency": 0.90,
		"engine_inertia": 0.22,
		"rpm_points": RPM_POINTS_GTP,
		"torque_points": TORQUE_POINTS_GTP,
		"gear_ratios": GEAR_RATIOS_GTP,
		"brake_torque_front": 1120.0,
		"brake_torque_rear": 580.0,
		"handbrake_torque": 1050.0,
		"drive_front_share": 0.0,
		"steer_limit_low_speed": 28.0,
		"steer_limit_high_speed": 5.2,
		"weight_front_ratio": 0.471,
		"com_height": -0.16,
	}


# ---------------------------------------------------------------------------
# APEX V10 GT3 — 5.2 L naturally aspirated V10, RWD, 6-speed sequential.
# Peak power ≈ 560 hp (418 kW) @ ~8300 rpm, peak torque 540 Nm @ 6500 rpm.
# ~1245 kg, 50/50-ish mid-engine balance (43 % front static), strong brakes.
# Geometry: TRELLIS.2 apex_v10 model (wheelbase 2.515 m, track 1.867 m).
# ---------------------------------------------------------------------------
static func _apex_v10() -> Dictionary:
	return {
		"id": "apex_v10",
		"name": "APEX V10 GT3",
		"mass_kg": 1245.0,
		"wheelbase": 2.515,
		"track_width": 1.867,
		"aero_front_coeff": 1.55,
		"aero_rear_coeff": 2.65,
		"drag_coeff": 0.98,
		"rest_length": 0.37,
		"max_length": 0.46,
		"min_length": 0.16,
		"spring_front": 98000.0,
		"spring_rear": 130000.0,
		"damper_bump_front": 6400.0,
		"damper_rebound_front": 8600.0,
		"damper_bump_rear": 7200.0,
		"damper_rebound_rear": 9600.0,
		"arb_front": 26000.0,
		"arb_rear": 15000.0,
		"mu_front": 1.64,
		"mu_rear": 1.72,
		"front_radius": 0.432,
		"rear_radius": 0.430,
		"idle_rpm": 1250.0,
		"redline_rpm": 8800.0,
		"auto_up_rpm": 8480.0,
		"auto_down_rpm": 4200.0,
		"final_drive": 3.40,
		"drivetrain_efficiency": 0.90,
		"engine_inertia": 0.24,
		"rpm_points": [1000.0, 2500.0, 4000.0, 5500.0, 6500.0, 7200.0, 7800.0, 8300.0, 8800.0],
		"torque_points": [315.0, 405.0, 475.0, 525.0, 540.0, 532.0, 508.0, 480.0, 428.0],
		"gear_ratios": [4.74, 3.60, 2.82, 2.25, 1.876, 1.47],
		"brake_torque_front": 2550.0,
		"brake_torque_rear": 1250.0,
		"handbrake_torque": 1250.0,
		"drive_front_share": 0.0,
		"steer_limit_low_speed": 26.0,
		"steer_limit_high_speed": 5.0,
		"weight_front_ratio": 0.43,
		"com_height": -0.24,
	}


# ---------------------------------------------------------------------------
# FLYBY HYPERCAR LMH (monza_lmh) — "LMH v2" black/gold hypercar.
# Hybrid V8 twin-turbo + front e-axle: ~690 hp system, 1030 kg, AWD with 42 %
# of wheel torque on the front axle, 7-speed sequential, high downforce.
# Geometry: filled from TRELLIS.2 v2 model metadata once generated.
# ---------------------------------------------------------------------------
static func _monza_lmh() -> Dictionary:
	return {
		"id": "monza_lmh",
		"name": "FLYBY HYPERCAR LMH",
		"mass_kg": 1030.0,
		"wheelbase": 2.603,
		"track_width": 1.728,
		"aero_front_coeff": 3.10,
		"aero_rear_coeff": 4.90,
		"drag_coeff": 0.70,
		"rest_length": 0.37,
		"max_length": 0.46,
		"min_length": 0.14,
		"spring_front": 110000.0,
		"spring_rear": 150000.0,
		"damper_bump_front": 6500.0,
		"damper_rebound_front": 8800.0,
		"damper_bump_rear": 7200.0,
		"damper_rebound_rear": 9600.0,
		"arb_front": 28000.0,
		"arb_rear": 17000.0,
		"mu_front": 1.72,
		"mu_rear": 1.76,
		"front_radius": 0.392,
		"rear_radius": 0.3918,
		"idle_rpm": 1300.0,
		"redline_rpm": 9000.0,
		"auto_up_rpm": 8660.0,
		"auto_down_rpm": 4400.0,
		"final_drive": 3.05,
		"drivetrain_efficiency": 0.88,
		"engine_inertia": 0.20,
		"rpm_points": [1100.0, 2500.0, 4000.0, 5500.0, 6500.0, 7200.0, 8000.0, 8600.0, 9000.0],
		"torque_points": [450.0, 600.0, 690.0, 700.0, 680.0, 655.0, 612.0, 570.0, 500.0],
		"gear_ratios": [5.13, 3.92, 3.02, 2.46, 2.07, 1.76, 1.30],
		"brake_torque_front": 2500.0,
		"brake_torque_rear": 1500.0,
		"handbrake_torque": 1200.0,
		"drive_front_share": 0.42,
		"steer_limit_low_speed": 27.0,
		"steer_limit_high_speed": 4.8,
		"weight_front_ratio": 0.45,
		"com_height": -0.20,
	}


# ---------------------------------------------------------------------------
# VORTEX GT3 (bonus) — 4.0 L twin-turbo V8, RWD, 6-speed sequential.
# ~620 hp @ 6800 rpm, 1300 kg, torque-rich low end, bigger rear wing/drag.
# Geometry: filled from TRELLIS.2 vortex_gt3 metadata once generated.
# ---------------------------------------------------------------------------
static func _vortex_gt3() -> Dictionary:
	return {
		"id": "vortex_gt3",
		"name": "VORTEX GT3",
		"mass_kg": 1300.0,
		"wheelbase": 2.5127,
		"track_width": 1.5588,
		"aero_front_coeff": 1.65,
		"aero_rear_coeff": 2.85,
		"drag_coeff": 1.02,
		"rest_length": 0.37,
		"max_length": 0.46,
		"min_length": 0.16,
		"spring_front": 102000.0,
		"spring_rear": 115000.0,
		"damper_bump_front": 6700.0,
		"damper_rebound_front": 9000.0,
		"damper_bump_rear": 7000.0,
		"damper_rebound_rear": 9300.0,
		"arb_front": 27000.0,
		"arb_rear": 14000.0,
		"mu_front": 1.66,
		"mu_rear": 1.74,
		"front_radius": 0.4156,
		"rear_radius": 0.4198,
		"idle_rpm": 1200.0,
		"redline_rpm": 7400.0,
		"auto_up_rpm": 7100.0,
		"auto_down_rpm": 3600.0,
		"final_drive": 3.30,
		"drivetrain_efficiency": 0.90,
		"engine_inertia": 0.25,
		"rpm_points": [1000.0, 2000.0, 3000.0, 4000.0, 5000.0, 6000.0, 6800.0, 7200.0, 7400.0],
		"torque_points": [430.0, 590.0, 690.0, 730.0, 720.0, 680.0, 640.0, 600.0, 540.0],
		"gear_ratios": [3.42, 2.66, 2.11, 1.71, 1.44, 1.26],
		"brake_torque_front": 2550.0,
		"brake_torque_rear": 1200.0,
		"handbrake_torque": 1250.0,
		"drive_front_share": 0.0,
		"steer_limit_low_speed": 27.0,
		"steer_limit_high_speed": 5.0,
		"weight_front_ratio": 0.47,
		"com_height": -0.24,
	}


# ---------------------------------------------------------------------------
# AURORA LMH (bonus) — blue/silver electric-boosted hypercar, AWD.
# ~720 hp system, 1040 kg, 45 % front torque share, 7-speed sequential.
# Geometry: filled from TRELLIS.2 aurora_lmh metadata once generated.
# ---------------------------------------------------------------------------
static func _aurora_lmh() -> Dictionary:
	return {
		"id": "aurora_lmh",
		"name": "AURORA LMH",
		"mass_kg": 1040.0,
		"wheelbase": 2.575,
		"track_width": 1.548,
		"aero_front_coeff": 2.90,
		"aero_rear_coeff": 4.60,
		"drag_coeff": 0.70,
		"rest_length": 0.37,
		"max_length": 0.46,
		"min_length": 0.14,
		"spring_front": 108000.0,
		"spring_rear": 152000.0,
		"damper_bump_front": 6400.0,
		"damper_rebound_front": 8600.0,
		"damper_bump_rear": 7000.0,
		"damper_rebound_rear": 9400.0,
		"arb_front": 27000.0,
		"arb_rear": 16500.0,
		"mu_front": 1.70,
		"mu_rear": 1.74,
		"front_radius": 0.399,
		"rear_radius": 0.3895,
		"idle_rpm": 1300.0,
		"redline_rpm": 8900.0,
		"auto_up_rpm": 8560.0,
		"auto_down_rpm": 4300.0,
		"final_drive": 2.80,
		"drivetrain_efficiency": 0.89,
		"engine_inertia": 0.19,
		"rpm_points": [1100.0, 2500.0, 4000.0, 5500.0, 6500.0, 7200.0, 7900.0, 8500.0, 8900.0],
		"torque_points": [465.0, 620.0, 708.0, 722.0, 705.0, 680.0, 640.0, 595.0, 528.0],
		"gear_ratios": [5.05, 3.86, 2.98, 2.42, 2.03, 1.71, 1.30],
		"brake_torque_front": 2520.0,
		"brake_torque_rear": 1500.0,
		"handbrake_torque": 1200.0,
		"drive_front_share": 0.45,
		"steer_limit_low_speed": 27.5,
		"steer_limit_high_speed": 4.9,
		"weight_front_ratio": 0.44,
		"com_height": -0.20,
	}


# ---------------------------------------------------------------------------
# Helpers (shared by tests / HUD tooling)
# ---------------------------------------------------------------------------
static func torque_at(profile: Dictionary, engine_rpm: float) -> float:
	var pts: Array = profile["rpm_points"]
	var trq: Array = profile["torque_points"]
	if engine_rpm <= float(pts[0]):
		return float(trq[0])
	for i in range(1, pts.size()):
		if engine_rpm <= float(pts[i]):
			var t := inverse_lerp(float(pts[i - 1]), float(pts[i]), engine_rpm)
			return lerpf(float(trq[i - 1]), float(trq[i]), t)
	return float(trq[trq.size() - 1])


## Crank horsepower (PS) at a given rpm.
static func power_hp_at(profile: Dictionary, engine_rpm: float) -> float:
	return torque_at(profile, engine_rpm) * engine_rpm * TAU / 60.0 / 735.49875


## Peak crank power (PS) sampled every 50 rpm between idle and redline.
static func peak_power_hp(profile: Dictionary) -> float:
	var best := 0.0
	var r := float(profile["idle_rpm"])
	var top: float = float(profile["redline_rpm"])
	while r <= top + 0.01:
		best = maxf(best, power_hp_at(profile, r))
		r += 50.0
	return best


static func peak_torque_nm(profile: Dictionary) -> float:
	var best := 0.0
	for t in profile["torque_points"]:
		best = maxf(best, float(t))
	return best


## Theoretical top speed (km/h) of each forward gear at redline with the
## effective loaded radius (rear tyre).
static func gear_top_speeds_kmh(profile: Dictionary) -> Array[float]:
	var out: Array[float] = []
	var r: float = float(profile["rear_radius"])
	var fd: float = float(profile["final_drive"])
	var red: float = float(profile["redline_rpm"])
	for g in profile["gear_ratios"]:
		var wheel_omega: float = red / (fd * float(g)) * TAU / 60.0
		out.append(wheel_omega * r * 3.6)
	return out
