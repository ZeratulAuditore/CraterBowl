extends "res://tests/test_case.gd"
## The offense's huddle (src/sim/huddle.gd, Match.huddles): the ring behind the ball while the
## play is picked, breaking on a call and jogging to the line, a snap from the huddle that lines
## everyone up first (same snapped state as a down without a huddle), the automatic playbook call
## that keeps it, bots huddling before their call, and the snapshot bits a client reads.

const World := preload("res://src/sim/world.gd")
const Match := preload("res://src/sim/match.gd")
const Roster := preload("res://src/sim/roster.gd")
const Athlete := preload("res://src/sim/athlete.gd")
const AI := preload("res://src/sim/ai.gd")
const Huddle := preload("res://src/sim/huddle.gd")
const Protocol := preload("res://src/net/protocol.gd")
const T := preload("res://src/sim/tuning.gd")
const R := Athlete.Role
const DT := 1.0 / 60.0

func _match(huddles := true, size := 7) -> Match:
	var w := World.new()
	Roster.new().build(w, size)
	var m := Match.new(w)
	m.huddles = huddles
	m.start(0, 30.0)
	return m

func _offense(w: World) -> Array:
	return w.athletes.filter(func(a): return a.team == w.offense_team)

func test_the_offense_gathers_behind_the_ball() -> void:
	var w := _match().world
	assert_eq(w.huddle, Huddle.IN)
	var middle := Vector2(w.field.width * 0.5, w.los_y - T.HUDDLE_DEPTH)
	for a in w.athletes:
		if a.team == w.offense_team:
			assert_true(a.position.distance_to(middle) < 2.5, "%d stands in the ring" % a.id)
			assert_true(w.spot(a).distance_to(w.alignment(a)) < 0.01, "his spot is where he lines up")
		else:
			assert_true(a.position.distance_to(w.alignment(a)) < 0.01, "the defense lines up as usual")
	assert_true(Vector2(w.ball.position.x, w.ball.position.y).distance_to(Vector2(w.field.width * 0.5, w.los_y)) < 0.01,
		"the ball waits on its spot")
	var qb := w.find_role(0, R.QB)
	var at := qb.position
	w.step({qb.id: {"dir": Vector2(1, 0), "sprint": true}}, DT)
	assert_eq(qb.position, at, "nobody walks out of the huddle on his own")

func test_a_call_breaks_it_and_they_jog_to_the_line() -> void:
	var m := _match()
	var w := m.world
	var qb := w.find_role(0, R.QB)
	var spots := {}
	for a in _offense(w):
		spots[a.id] = w.spot(a)
	assert_true(Protocol.apply_action(m, qb.id, {"a": "play", "p": "Slants"}))
	assert_eq(w.huddle, Huddle.BREAK)
	w.step({}, DT)
	var wr: Athlete = w.receivers_in_order()[0]
	assert_near(wr.velocity.length(), T.HUDDLE_JOG_SPEED, 0.01, "breaking: they jog")
	for i in 60 * 6:
		if w.huddle == Huddle.NONE:
			break
		w.step({}, DT)
	assert_eq(w.huddle, Huddle.NONE)
	assert_eq(w.phase, World.Phase.PRESNAP, "still before the snap")
	for a in _offense(w):
		assert_true(a.position.distance_to(spots[a.id]) < 0.01 and a.velocity == Vector2.ZERO, "%d set on his spot" % a.id)

func test_a_formation_pick_in_the_huddle_moves_their_spots() -> void:
	var m := _match()
	var w := m.world
	var qb := w.find_role(0, R.QB)
	var rx := w.receivers_in_order()
	var in_ring: Vector2 = rx[0].position
	assert_true(Protocol.apply_action(m, qb.id, {"a": "formation", "f": World.Formation.TWINS_RIGHT}))
	assert_eq(w.huddle, Huddle.IN, "picking a formation is still picking: they stay in")
	assert_eq(rx[0].position, in_ring)
	assert_true(w.spot(rx[0]).x > w.field.width * 0.5, "his spot moved right")
	assert_eq(w.offensive_formation(), World.Formation.TWINS_RIGHT)

func test_a_snap_from_the_huddle_is_a_snap_from_the_line() -> void:
	var a := _match(true)
	var b := _match(false)
	a.start(0, 30.0)   # a new down while still huddled hands every facing back (no leak)
	b.start(0, 30.0)
	assert_true(Protocol.apply_action(a, a.world.find_role(0, R.QB).id, {"a": "snap"}), "Space snaps from the huddle")
	b.world.snap()
	for i in 90:
		a.world.step({}, DT)
		b.world.step({}, DT)
	for i in a.world.athletes.size():
		var x: Athlete = a.world.athletes[i]
		var y: Athlete = b.world.athletes[i]
		assert_true(x.position.distance_to(y.position) < 0.0001 and x.facing.distance_to(y.facing) < 0.0001,
			"athlete %d plays out the same as without a huddle" % i)
	assert_eq(a.world.ball.position, b.world.ball.position)

func test_the_automatic_playbook_call_keeps_the_huddle() -> void:
	var m := _match()
	var w := m.world
	var qb := w.find_role(0, R.QB)
	var play := {"name": "Quick", "kind": "pass", "formation": 0, "routes": {1: "SLANT"}}
	assert_true(Protocol.apply_action(m, qb.id, {"a": "cplay", "d": play, "h": true}))
	assert_eq(w.huddle, Huddle.IN, "the down opens on the playbook's play, still huddled")
	assert_true(Protocol.apply_action(m, qb.id, {"a": "cplay", "d": play}))
	assert_eq(w.huddle, Huddle.BREAK, "a player's pick breaks it")

func test_bots_huddle_before_they_call() -> void:
	var m := _match()
	var w := m.world
	var ai := AI.new()
	var t := 0.0
	while t < T.AI_HUDDLE_TIME - 2.0 * DT:
		ai.presnap_tick(w, [], DT, m.downs.down, m.downs.distance())
		t += DT
	assert_eq(w.huddle, Huddle.IN, "the bots talk it over first")
	for i in 4:
		ai.presnap_tick(w, [], DT, m.downs.down, m.downs.distance())
	assert_eq(w.huddle, Huddle.BREAK, "then call it and break")

func test_no_huddle_without_scrimmage_or_in_chaosball() -> void:
	var w := World.new()
	w.set_ruleset("chaosball")
	Roster.new().build(w, 3)
	var m := Match.new(w)
	m.huddles = true
	m.start(0, 30.0)
	assert_eq(w.huddle, Huddle.NONE, "Chaosball lines up as before")
	var plain := _match(false)
	assert_eq(plain.world.huddle, Huddle.NONE, "no huddle unless the match asks for it")

func test_snapshots_tell_clients_about_the_huddle() -> void:
	var host := _match()
	var w := host.world
	assert_true(Protocol.apply_action(host, w.find_role(0, R.QB).id, {"a": "formation", "f": World.Formation.TWINS_RIGHT}))
	var client := _match(false)
	Protocol.apply_snapshot(client, bytes_to_var(var_to_bytes(Protocol.encode_snapshot(host, 3))))
	var cw := client.world
	assert_eq(cw.huddle, Huddle.IN)
	assert_eq(cw.offensive_formation(), World.Formation.TWINS_RIGHT, "the formation the huddle hides")
	for i in w.athletes.size():
		if w.athletes[i].team == w.offense_team:
			assert_true(cw.spot(cw.athletes[i]).distance_to(w.spot(w.athletes[i])) < 0.01, "client knows where %d lines up" % i)
	w.snap()
	Protocol.apply_snapshot(client, bytes_to_var(var_to_bytes(Protocol.encode_snapshot(host, 4))))
	assert_eq(cw.huddle, Huddle.NONE)
