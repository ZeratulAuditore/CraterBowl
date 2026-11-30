extends "res://tests/flow/segment.gd"
## A snap straight from the huddle (Space before any call) lines the offense up and snaps in the
## same tick; a player who then stands still must face the way the sim says (downfield), not keep
## the huddle's inward facing in his view (player.gd sync: a jump to a new spot takes the facing).

func setup() -> void:
	main.opening_kickoff = false
	main.configure(7)
	main.auto_next = false
	main.ai.defense_enabled = false
	main.series.start(0, 30.0)
	main.set_controlled(main.my_id)

func steps() -> Array:
	return [
		[2, func():
			var w = main.world
			var qb = w.get_athlete(main.my_id)
			var view = main.views[main.my_id]
			var inward := atan2(-qb.facing.x, qb.facing.y)
			check(w.huddle == w.Huddle.IN and absf(angle_difference(view.rotation.y, inward)) < 0.05, "the QB's view faces into the huddle")
			flow._key(KEY_SPACE)
			check(w.phase == w.Phase.LIVE and w.huddle == w.Huddle.NONE, "Space snaps straight from the huddle")],
		[40, func():   # he turns at the view's usual rate (player.gd TURN_K): settled well within 0.6 s
			var qb = main.world.get_athlete(main.my_id)
			var view = main.views[main.my_id]
			var sim := atan2(-qb.facing.x, qb.facing.y)
			check(qb.speed() < 0.1 and absf(angle_difference(view.rotation.y, sim)) < 0.05,
				"standing in the pocket he faces the way the sim does (view %.2f, sim %.2f)" % [view.rotation.y, sim])],
	]
