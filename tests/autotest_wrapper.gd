extends Node
## QA-only wrapper: exercises scripts/main.gd's --autotest branch logic headlessly
## without editing production code or passing CLI flags (godot_run_headless has
## no user-args parameter). After main._ready() has built the scene in menu mode,
## this sets the same private fields and calls the same methods the --autotest
## branch in _ready() does; main._process() then runs _process_autotest() and
## _finish_autotest() unmodified and quits with its own exit code.

func _ready() -> void:
	var packed: PackedScene = load("res://scenes/main.tscn")
	var m: Node = packed.instantiate()
	add_child(m)
	await get_tree().process_frame
	print("AUTOTEST_WRAPPER: main._autotest initially=", m._autotest, " phase=", m._phase)
	m._autotest = true
	m._start_session()
	m._begin_race()
	m._test_start_pos = m._car.global_position
	m._test_time = 0.0
	m._test_stage = -1
	m._test_done = false
	print("AUTOTEST_WRAPPER: ayni _process_autotest/_finish_autotest mantigi baslatildi (uretim main.gd degismedi)")
