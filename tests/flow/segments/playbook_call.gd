extends "res://tests/flow/segment.gd"
## Custom playbooks in a live match, through the real input path: with an offense playbook
## picked, the QB (the play caller) opens the down on its first play; the menu's RUN tab and a
## card switch to a pitch; Space snaps; G tosses it to the back, who runs it.

const BOOK := {"id": "pb1", "name": "Flow Book", "side": "offense", "size": 7, "plays": [
	{"name": "Spot", "kind": "pass", "formation": 0, "routes": {1: "CURL", 2: "OUT", 3: "FLAT"}, "blocks": {}},
	{"name": "Toss", "kind": "run", "formation": 0, "exchange": "pitch",
		"run": [Vector2(8, -5), Vector2(13, 0), Vector2(13, 14)], "blocks": {5: "pull_right", 6: "drive_right"}},
]}

func steps() -> Array:
	return [
		[1, func():
			main.opening_kickoff = false
			main.configure(7)
			main.auto_next = false
			main.pov_enabled = false
			main.ai.defense_enabled = false
			main.playbooks.use_book("offense", BOOK)
			main.series.start(0, 30.0)
			main.set_controlled(main.my_id)],
		[4, func():
			var w = main.world
			check(w.play_name == "Spot" and not w.custom_play.is_empty(), "the down opens on the playbook's first play (%s)" % w.play_name)
			check(main.pres.overlay.picker.visible and main.pres.overlay.picker.book_l.text == "FLOW BOOK", "the menu shows the picked playbook")
			main.pres.overlay.picker.tabs[2].pressed.emit()],   # RUN
		[6, func():
			var toss: Button = null
			for b in main.pres.overlay.picker_grid.get_children():
				if b.visible and b.text == "Toss":
					toss = b
			check(toss != null and not main.pres.overlay.picker_grid.get_children().any(func(b): return b.visible and b.text == "Spot"),
				"the RUN tab shows the run and hides the pass")
			if toss:
				toss.pressed.emit()
			check(main.world.is_pitch(), "the card calls the pitch")
			flow._key(KEY_SPACE)],
		[8, func(): check(main.world.phase == main.World.Phase.LIVE, "Space snaps the custom play")],
		[34, func():
			check(main.world.ball.is_held_by(main.my_id) and main.world.handoff_receiver(main.my_id) != null,
				"the back is in pitch range when the snap arrives")
			flow._key(KEY_G)],
		[60, func():
			var back = main.world.find_role(main.world.offense_team, main.Athlete.Role.RB)
			check(main.world.ball.is_held_by(back.id), "G pitched it to the back")
			check(main.world.athlete_at_slot(0, 5).position.x > main.world.field.width * 0.5 + 1.0, "the left guard pulled right")],
	]
