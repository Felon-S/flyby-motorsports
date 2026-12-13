extends Node
## Registers empty input actions at runtime (no desktop keyboard or joypad
## bindings) so scripted autotests via Input.action_press() work cleanly on a
## 100% mobile-only build without triggering missing-action warnings.

const ACTIONS := [
	"throttle",
	"brake",
	"steer_left",
	"steer_right",
	"handbrake",
	"toggle_tc",
	"toggle_abs",
	"camera_view",
]


func _ready() -> void:
	for action: String in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		else:
			InputMap.action_erase_events(action)
