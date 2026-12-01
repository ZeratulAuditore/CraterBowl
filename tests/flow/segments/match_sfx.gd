extends "res://tests/flow/segment.gd"
## #543: in-match sound cues through the real input path. Picking a card breaks the huddle with one
## clap; Space snaps without a second clap; J throws (swish), the receiver catches it (catch), and a
## dive tackles him (hit plus exactly one whistle). The next down's huddle forming is silent.
## Counts are deltas: main (and its Sfx component) lives across segments.

var sfx
var base := {}

func setup() -> void:
	main.opening_kickoff = false
	main.configure(7)
	main.auto_next = false
	main.auto_replay = false
	main.ai.defense_enabled = false
	main.ai.offense_enabled = false
	main.pov_enabled = false   # J throws at once (POV charges on hold)
	main.series.start(0, 30.0)
	main.set_controlled(main.my_id)
	sfx = main.sfx
	base = sfx.played.duplicate()

func _n(cue: String) -> int:
	return sfx.played.get(cue, 0) - base.get(cue, 0)

func _cues() -> String:
	var out := []
	for cue in sfx.CUES:
		if _n(cue) != 0:
			out.append("%s=%d" % [cue, _n(cue)])
	return ", ".join(out)

func steps() -> Array:
	return [
		[2, func():
			check(AudioServer.get_bus_index("SFX") > 0 and AudioServer.get_bus_send(AudioServer.get_bus_index("SFX")) == &"Master",
				"an SFX bus sends to Master (so the Master volume covers the cues)")
			check(sfx.players.values().all(func(p): return p.stream != null and p.bus == &"SFX"), "every cue has a stream on the SFX bus")
			var w = main.world
			check(w.huddle == w.Huddle.IN and main.picking_play(), "the down opens in the huddle (sfx)")
			check(_cues() == "", "silent before anything happens (%s)" % _cues())
			var slants: Button = null
			for b in main.pres.overlay.picker_grid.get_children():
				if b.visible and b.text == "Slants":
					slants = b
			check(slants != null, "the Slants card is on the page (sfx)")
			if slants:
				slants.pressed.emit()
			check(w.huddle == w.Huddle.BREAK and w.def_huddle == w.Huddle.BREAK, "the pick breaks both huddles (sfx)")],
		[3, func():
			check(_n("clap") == 1 and sfx.players["clap"].playing, "breaking the huddle claps once (%s)" % _cues())
			flow._key(KEY_SPACE)
			check(main.world.phase == main.World.Phase.LIVE, "Space snaps (sfx)")],
		[4, func():
			var w = main.world
			check(_n("clap") == 1, "the snap doesn't clap again")
			for a in w.athletes:   # clear the defense out of the throwing lane
				if a.team == 1:
					a.position = Vector2(w.field.width - 1.0, 5.0 + 3.0 * a.id)
			var wr = w.find_role(0, main.Athlete.Role.WR)
			for i in 60:   # the shotgun snap reaches the QB
				if w.can_throw(main.my_id):
					break
				w.step({}, 1.0 / w.Tick.HZ)
			main.aim_point = Vector2(8.0, w.los_y + 12.0)
			flow._key(KEY_J)
			check(_n("throw") == 1 and sfx.players["throw"].playing, "J throws: one swish (%s)" % _cues())
			for i in 240:
				if w.ball.state != w.Ball.State.IN_FLIGHT:
					break
				if Vector2(w.ball.position.x, w.ball.position.y).distance_to(w.throw_origin) > 5.0:
					wr.position = Vector2(w.ball.position.x, w.ball.position.y)   # under the ball
				w.step({}, 1.0 / w.Tick.HZ)
			check(w.ball.is_held_by(wr.id) and _n("catch") == 1, "the receiver catches it: one catch sound (%s)" % _cues())
			check(_n("whistle") == 0, "no whistle while the play is live")
			var lb = w.find_role(1, main.Athlete.Role.LB)
			lb.position = wr.position + Vector2(0, 1.0)
			lb.facing = Vector2(0, -1)
			wr.velocity = Vector2.ZERO
			check(w.tackle(lb.id), "the LB dives (sfx)")
			for i in 90:
				if w.phase == w.Phase.DEAD:
					break
				w.step({}, 1.0 / w.Tick.HZ)
			check(w.phase == w.Phase.DEAD and main.last_whistle == "TACKLE", "tackled (%s)" % main.last_whistle)
			check(_n("tackle") == 1 and _n("whistle") == 1 and sfx.players["whistle"].playing,
				"the tackle hits once and the whistle blows once (%s)" % _cues())],
		[5, func():
			main.next_play()
			check(main.world.huddle == main.world.Huddle.IN, "next down: back in the huddle (sfx)")],
		[7, func():
			check(_n("clap") == 1 and _n("whistle") == 1, "forming the huddle is silent (%s)" % _cues())],
	]
