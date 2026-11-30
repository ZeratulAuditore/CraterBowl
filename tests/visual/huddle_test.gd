extends "res://tests/visual/harness.gd"
## The offense's huddle (src/sim/huddle.gd): a 7v7 down opens with the offense in a ring behind
## the ball, the ball on its spot, the play-call menu up and the called play's routes drawn from
## the line; a card click breaks it and they jog out; then they're set on the line. The world is
## stepped by hand (no process) so every capture is the same frame every run.

const DT := 1.0 / 60.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.opening_kickoff = false
	game.configure(7)
	game.auto_next = false
	game.set_physics_process(false)
	game.set_process(false)
	game.series.start(0, 30.0)
	game.set_controlled(game.my_id)
	var w = game.world
	var overlay = game.pres.overlay
	await _settle(game)
	var middle := Vector2(w.field.width * 0.5, w.los_y - game.T.HUDDLE_DEPTH)
	var off: Array = w.athletes.filter(func(a): return a.team == w.offense_team)
	check(w.huddle == w.Huddle.IN and off.all(func(a): return a.position.distance_to(middle) < 2.5), "the offense is in its huddle")
	check(w.def_huddle == w.Huddle.IN, "and so is the defense, past the ball")
	check(overlay.picker.visible and game.picking_play(), "the play-call menu is up and owns the mouse")
	check(game.route_mesh.get_surface_count() > 0, "the call's routes are drawn from the line")
	await capture("huddle-play-call")

	var card: Button = null
	for b in overlay.picker_grid.get_children():
		if b.visible and b.text == "Flood":
			card = b
	check(card != null, "the Flood card is on the page")
	var at := card.get_global_rect().get_center()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at
		ev.global_position = at
		root.push_input(ev)
	await process_frame
	check(w.play_name == "Flood" and w.huddle == w.Huddle.BREAK and w.def_huddle == w.Huddle.BREAK, "a click calls Flood and breaks both huddles")
	check(not game.play_picker_open, "the menu goes away once the play is picked")
	for i in 45:
		w.step({}, DT)
	await _settle(game)
	check(w.huddle == w.Huddle.BREAK and off.any(func(a): return a.velocity.length() > 1.0), "0.75 s later they're jogging out")
	await capture("huddle-break")

	for i in 240:
		if w.huddle == w.Huddle.NONE and w.def_huddle == w.Huddle.NONE:
			break
		w.step({}, DT)
	await _settle(game)
	check(w.huddle == w.Huddle.NONE and off.all(func(a): return a.position.distance_to(w.alignment(a)) < 0.05), "set on the line")
	await capture("huddle-lined-up")
	finish()

## Render the current sim state with a fixed camera behind the offense.
func _settle(game) -> void:
	var cx: float = game.world.field.width / 2.0
	game._render()
	game.pres.overlay._refresh_picker(game, false)
	for view in game.views:
		view.interpolate(1.0)
		view.set_process(false)   # no idle-animation drift between runs
		view.anim.pause()
	game.camera.global_position = Vector3(cx, 17, -(game.world.los_y - 19.0))
	game.camera.look_at(Vector3(cx, 0, -(game.world.los_y + 4.0)))
	await process_frame
	await process_frame
	game._render()
	await process_frame
