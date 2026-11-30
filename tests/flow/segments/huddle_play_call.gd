extends "res://tests/flow/segment.gd"
## The huddle and the play-call menu through the real input path: the offense opens each down in a
## huddle with the menu up; the mouse belongs to the menu (moving it neither aims nor turns the
## camera, a click never starts a throw); picking a card breaks the huddle and they jog to the
## line; Q closes the menu and the mouse aims again; Space snaps.

func setup() -> void:
	main.opening_kickoff = false
	main.configure(7)
	main.auto_next = false
	main.ai.defense_enabled = false
	main.pov_enabled = true
	main.mouse_captured_override = true   # headless can't capture: pretend, as the aim tests do
	main.series.start(0, 30.0)
	main.set_controlled(main.my_id)

func steps() -> Array:
	return [
		[2, func():
			var w = main.world
			check(w.huddle == w.Huddle.IN and main.pres.overlay.picker.visible and main.picking_play(),
				"the down opens in the huddle with the play-call menu up")
			var qb = w.get_athlete(main.my_id)
			check(qb.position.distance_to(Vector2(w.field.width * 0.5, w.los_y - main.T.HUDDLE_DEPTH)) < 3.0, "the QB is in the huddle, behind the ball")
			main.reset_aim()
			flow._mouse(Vector2(80, 30))
			check(main.aim_yaw == 0.0 and main.camera_orbit == 0.0, "moving the mouse while picking a play doesn't aim or turn the camera")
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.pressed = true
			main._unhandled_input(click)
			check(not main.charging, "a click while picking a play never starts a throw")
			var slants: Button = null
			for b in main.pres.overlay.picker_grid.get_children():
				if b.visible and b.text == "Slants":
					slants = b
			check(slants != null, "the Slants card is on the page")
			if slants:
				slants.pressed.emit()
			check(w.play_name == "Slants" and w.huddle == w.Huddle.BREAK and w.def_huddle == w.Huddle.BREAK,
				"picking a card calls it and breaks both huddles")
			check(not main.play_picker_open, "the menu goes away once the play is picked")],
		[4, func():
			var wr = main.world.receivers_in_order()[0]
			check(wr.velocity.length() > 1.0, "they jog to the line")
			check(not main.pres.overlay.picker.visible, "the menu stays gone")],
		[200, func():   # the farthest wideout needs ~2.4 s
			var w = main.world
			check(w.huddle == w.Huddle.NONE and w.def_huddle == w.Huddle.NONE, "everyone is set, both sides")
			check(w.athletes.all(func(a): return a.position.distance_to(w.alignment(a)) < 0.05), "each on his spot on the line")
			check(main.route_mesh.get_surface_count() > 0, "the routes show from the line")
			flow._key(KEY_Q)
			check(main.play_picker_open, "Q brings the menu back to audible")
			flow._key(KEY_Q)
			check(not main.play_picker_open, "and Q closes it")
			main.reset_aim()
			flow._mouse(Vector2(40, 0))
			check(main.aim_yaw > 0.0, "with the menu closed the mouse aims again")
			flow._key(KEY_SPACE)
			check(w.phase == w.Phase.LIVE, "Space snaps")],
	]
