extends Node
## Registers all input actions at runtime so the project does not depend on
## version-specific serialized InputEvent blobs in project.godot.

const KEY_ACTIONS := {
	"throttle": [KEY_W, KEY_UP],
	"brake": [KEY_S, KEY_DOWN],
	"steer_left": [KEY_A, KEY_LEFT],
	"steer_right": [KEY_D, KEY_RIGHT],
	"handbrake": [KEY_SPACE],
	"shift_up": [KEY_E],
	"shift_down": [KEY_Q],
	"toggle_auto": [KEY_M],
	"toggle_tc": [KEY_T],
	"toggle_abs": [KEY_B],
	"reset_car": [KEY_R],
	"camera_view": [KEY_C],
	"telemetry": [KEY_F3],
	"pause_game": [KEY_ESCAPE, KEY_P],
	"pit_tire_soft": [KEY_1, KEY_KP_1],
	"pit_tire_medium": [KEY_2, KEY_KP_2],
	"pit_tire_hard": [KEY_3, KEY_KP_3],
	"pit_confirm": [KEY_ENTER, KEY_KP_ENTER, KEY_F],
}

const PAD_ACTIONS := {
	"handbrake": [JOY_BUTTON_A],
	"shift_up": [JOY_BUTTON_RIGHT_SHOULDER],
	"shift_down": [JOY_BUTTON_LEFT_SHOULDER],
	"reset_car": [JOY_BUTTON_Y],
	"camera_view": [JOY_BUTTON_BACK],
	"pause_game": [JOY_BUTTON_START],
	"pit_tire_soft": [JOY_BUTTON_DPAD_LEFT],
	"pit_tire_medium": [JOY_BUTTON_DPAD_UP],
	"pit_tire_hard": [JOY_BUTTON_DPAD_RIGHT],
}


func _ready() -> void:
	for action: String in KEY_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for key: Key in KEY_ACTIONS[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)
	for action: String in PAD_ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		for button: JoyButton in PAD_ACTIONS[action]:
			var ev := InputEventJoypadButton.new()
			ev.button_index = button
			InputMap.action_add_event(action, ev)
