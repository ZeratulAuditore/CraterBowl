extends "res://tests/visual/harness.gd"
## #543: the moments the in-match sound cues fire, from one real play. A card pick breaks the huddle
## (clap), J throws (swish) and the receiver catches it (catch), and a dive tackles him (hit plus
## whistle). Each capture shows the tick its cue fired on; the checks read the Sfx component's counts.

var game

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.opening_kickoff = false
	game.configure(7)
	game.auto_next = false
	game.auto_replay = false
	game.pov_enabled = false
	game.ai.defense_enabled = false
	game.ai.offense_enabled = false
	game.set_physics_process(false)
	game.set_process(false)
	game.series.start(0, 30.0)
	game.set_controlled(game.my_id)
	var sfx = game.sfx
	var w = game.world
	var overlay = game.pres.overlay
	overlay._refresh_picker(game, false)
	_show()
	await process_frame
	await process_frame
	var slants := _card(overlay, "Slants")
	check(slants != null and w.huddle == w.Huddle.IN and sfx.played.is_empty(), "huddled with Slants on the menu, no sound yet")
	if slants == null:
		finish()
		return
	slants.pressed.emit()   # the card's own press (a pushed click needs a focused window)
	_show()
	check(sfx.played.get("clap", 0) == 1, "the pick breaks the huddle with one clap")
	await capture("sfx-1-huddle-break-clap")

	_key(KEY_SPACE)
	for i in 60:   # the shotgun snap reaches the QB
		if w.can_throw(game.my_id):
			break
		w.step({}, 1.0 / w.Tick.HZ)
	for a in w.athletes:   # clear the defense out of the throwing lane
		if a.team == 1:
			a.position = Vector2(w.field.width - 1.0, 20.0 + 3.0 * a.id)
	var wr = w.find_role(0, game.Athlete.Role.WR)
	game.aim_point = Vector2(8.0, w.los_y + 12.0)
	_key(KEY_J)
	for i in 240:
		if w.ball.state != w.Ball.State.IN_FLIGHT:
			break
		if Vector2(w.ball.position.x, w.ball.position.y).distance_to(w.throw_origin) > 5.0:
			wr.position = Vector2(w.ball.position.x, w.ball.position.y)   # under the ball
		w.step({}, 1.0 / w.Tick.HZ)
	_show()
	check(w.ball.is_held_by(wr.id) and sfx.played.get("throw", 0) == 1 and sfx.played.get("catch", 0) == 1,
		"J throws (one swish) and the receiver catches it (one catch)")
	await capture("sfx-2-catch")

	var lb = w.find_role(1, game.Athlete.Role.LB)
	lb.position = wr.position + Vector2(0, 1.0)
	lb.facing = Vector2(0, -1)
	wr.velocity = Vector2.ZERO
	check(w.tackle(lb.id), "the LB dives")
	for i in 90:
		if w.phase == w.Phase.DEAD:
			break
		w.step({}, 1.0 / w.Tick.HZ)
	_show()
	check(w.phase == w.Phase.DEAD and sfx.played.get("tackle", 0) == 1 and sfx.played.get("whistle", 0) == 1,
		"the tackle hits once and the whistle blows once")
	await capture("sfx-3-tackle-whistle")
	finish()

## Views on the sim state, camera on the ball (no easing: process is off).
func _show() -> void:
	game._render()
	for view in game.views:
		view.interpolate(1.0)
		view.set_process(false)
		view.anim.pause()
	var b: Vector3 = game.world.ball.position
	var at := Vector3(b.x, 0.0, -b.y)
	game.camera.global_position = at + Vector3(0.0, 13.0, 14.0)
	game.camera.look_at(at)

func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._unhandled_key_input(ev)

func _card(overlay, text: String) -> Button:
	for button in overlay.picker_grid.get_children():
		if button.visible and button.text == text:
			return button
	return null
