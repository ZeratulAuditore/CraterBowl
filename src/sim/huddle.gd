extends RefCounted
## The offense's huddle (classic scrimmage downs in a real match: Match.huddles). After the
## whistle the offense gathers in a ring behind the ball while the play is picked, the ball
## waiting on its spot. Calling a play breaks it (protocol.gd: play, cplay, Repeat last, a kick
## call; bots after AI_HUDDLE_TIME) and everyone jogs to his spot on the line (World.lineup).
## A snap lines up anyone still on the way first, so the clock, the bots and Space always snap,
## and the snapped state is exactly the one a down without a huddle starts from. Pure.

const T := preload("res://src/sim/tuning.gd")
enum { NONE, IN, BREAK }

## Remember each offensive athlete's spot (and facing) on the line, then stand the offense in
## a ring HUDDLE_DEPTH behind the ball, facing its middle.
static func gather(w) -> void:
	var off: Array = w.athletes.filter(func(a): return a.team == w.offense_team)
	var center := Vector2(w.field.width * 0.5, w.los_y - T.HUDDLE_DEPTH)
	var radius := 1.1 + 0.15 * off.size()
	w.lineup = {}
	for i in off.size():
		var a = off[i]
		w.lineup[a.id] = [a.position, a.facing]
		var ang := PI * 0.5 + TAU * float(i) / off.size()
		a.position = center + Vector2(cos(ang), sin(ang)) * radius
		a.velocity = Vector2.ZERO
		a.facing = (center - a.position).normalized()
	w.huddle = IN
	w._sync_ball()

## Break: everyone jogs to the line (step()).
static func break_up(w) -> void:
	if w.huddle == IN:
		w.huddle = BREAK
		w.huddle_t = 0.0

static func step(w, dt: float) -> void:
	w.huddle_t += dt
	if w.huddle_t >= T.HUDDLE_BREAK_MAX:
		line_up_now(w)
		return
	var done := true
	for id in w.lineup:
		var a = w.get_athlete(id)
		var to: Vector2 = w.lineup[id][0] - a.position
		var d := to.length()
		if d <= T.HUDDLE_JOG_SPEED * dt:
			a.position = w.lineup[id][0]
			a.velocity = Vector2.ZERO
			a.facing = w.lineup[id][1]
		else:
			a.velocity = to / d * T.HUDDLE_JOG_SPEED
			a.position += a.velocity * dt
			a.facing = to / d
			done = false
	if done:
		_finish(w)

## Everyone to his spot at once (the snap).
static func line_up_now(w) -> void:
	for id in w.lineup:
		var a = w.get_athlete(id)
		a.position = w.lineup[id][0]
		a.velocity = Vector2.ZERO
		a.facing = w.lineup[id][1]
	_finish(w)

static func _finish(w) -> void:
	w.huddle = NONE
	w.lineup = {}
	w._sync_ball()
