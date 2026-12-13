extends Node
## Shared analog state for the on-screen mobile touch controls.

var throttle := 0.0
var brake := 0.0
var steer := 0.0        # +1 = left, -1 = right (same sign as the steering action)
var enabled := false


func reset() -> void:
	throttle = 0.0
	brake = 0.0
	steer = 0.0
