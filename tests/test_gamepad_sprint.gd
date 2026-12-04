extends "res://tests/test_case.gd"
## #404: Gamepad state is idempotent across repeated trigger and button events.
## #517: LT is Grab now (it used to be a second sprint); L3 still sprints and LB holds Low.

const Controls := preload("res://src/ui/controls.gd")

class MatchLaunch extends "res://src/ui/launch.gd":
	func in_game() -> bool:
		return true

func test_duplicate_pad_samples_keep_grab_held_once() -> void:
	var launch := MatchLaunch.new()
	var grab_key: int = Controls.PAD_ONLY_KEYS["grab"]
	var trigger := InputEventJoypadMotion.new()
	trigger.axis = JOY_AXIS_TRIGGER_LEFT
	trigger.axis_value = 0.9
	_send(launch, trigger)
	_send(launch, trigger)
	assert_true(Input.is_key_pressed(grab_key), "repeated LT press keeps Grab held")
	assert_true(not Input.is_key_pressed(KEY_SHIFT), "LT no longer sprints")
	trigger.axis_value = 0.0
	_send(launch, trigger)
	_send(launch, trigger)
	assert_true(not Input.is_key_pressed(grab_key), "Grab releases with LT")
	launch.free()

func test_l3_sprints_and_lb_holds_low() -> void:
	var launch := MatchLaunch.new()
	var button := InputEventJoypadButton.new()
	button.button_index = JOY_BUTTON_LEFT_STICK
	button.pressed = true
	_send(launch, button)
	assert_true(Input.is_key_pressed(KEY_SHIFT), "L3 sprints")
	button.pressed = false
	_send(launch, button)
	assert_true(not Input.is_key_pressed(KEY_SHIFT), "sprint releases with L3")
	var lb := InputEventJoypadButton.new()
	lb.button_index = JOY_BUTTON_LEFT_SHOULDER
	lb.pressed = true
	_send(launch, lb)
	assert_true(Input.is_key_pressed(KEY_C), "LB holds Low (C)")
	lb.pressed = false
	_send(launch, lb)
	assert_true(not Input.is_key_pressed(KEY_C), "Low releases with LB")
	launch.free()

## #309: Launch remembers whether the last press came from the pad, and Controls.hint names the
## pad input then (fair catch / roam: A, kick: RT) or the key again after a key press or click.
## Releases and stick drift don't flip it; an action with no pad input keeps its key name.
func test_pad_press_flips_hints_to_the_pad_button() -> void:
	var launch := MatchLaunch.new()
	assert_true(not launch.pad_last, "keyboard hints until the pad is used")
	var a := InputEventJoypadButton.new()
	a.button_index = JOY_BUTTON_A
	a.pressed = true
	_send(launch, a)
	assert_true(launch.pad_last, "A press: pad hints")
	assert_eq(Controls.hint("snap", {}, launch.pad_last), "A", "fair catch / roam name A")
	assert_eq(Controls.hint("throw", {}, true), "RT", "kick names RT")
	assert_eq(Controls.hint("pitch", {"pitch": KEY_Y}, true), "Y", "no pad input: the bound key")
	assert_eq(Controls.fill("PRESS {snap}", {"snap": KEY_B}, true), "PRESS A", "sim text names the pad button")
	a.pressed = false
	_send(launch, a)
	assert_true(launch.pad_last, "a release doesn't flip back")
	var key := InputEventKey.new()
	key.keycode = KEY_SHIFT
	key.pressed = true
	_send(launch, key)
	assert_true(not launch.pad_last, "a key press: keyboard hints again")
	assert_eq(Controls.hint("snap", {}, launch.pad_last), "Space", "back to the key")
	key.pressed = false
	_send(launch, key)
	var drift := InputEventJoypadMotion.new()
	drift.axis = JOY_AXIS_LEFT_X
	drift.axis_value = 0.2
	_send(launch, drift)
	assert_true(not launch.pad_last, "stick drift doesn't count")
	drift.axis = JOY_AXIS_TRIGGER_RIGHT
	drift.axis_value = 0.9
	_send(launch, drift)
	assert_true(launch.pad_last, "RT pulled: pad")
	drift.axis_value = 0.0
	_send(launch, drift)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	_send(launch, click)
	assert_true(not launch.pad_last, "a mouse click: keyboard hints again")
	launch.free()

func _send(launch: MatchLaunch, event: InputEvent) -> void:
	launch._input(event)
	Input.flush_buffered_events()
