extends RefCounted
## Bot steering primitives (#410): one athlete's input {"dir", "sprint"} toward a spot, a carrier
## or a block. Stateless and deterministic; ai.gd decides who does what and calls these.

const T := preload("res://src/sim/tuning.gd")

## Steering that arrives at p without overshooting (sprinting overshoots ~2 yd).
static func arrive(a, p: Vector2) -> Dictionary:
	var to: Vector2 = p - a.position
	var d := to.length()
	if d < 0.25:
		return {"dir": Vector2.ZERO, "sprint": false}
	var stop_d: float = a.velocity.length_squared() / (2.0 * T.DECEL)
	var throttle := clampf(d / maxf(stop_d + 0.5, 1.0), 0.15, 1.0)
	return {"dir": to.normalized() * throttle, "sprint": d > 4.0}

## QB spy: shadow the QB AI_SPY_DEPTH off, attack when he runs or holds it too long.
static func spy(world, a, qb) -> Dictionary:
	var spot: Vector2 = qb.position + Vector2(0, T.AI_SPY_DEPTH)
	if qb.position.y > world.los_y or world.play_time >= T.AI_SPY_BLITZ_TIME:
		return pursue(world, a, qb)
	var tl: Vector2 = spot - a.position
	return {"dir": tl.normalized() if tl.length() > 0.5 else Vector2.ZERO, "sprint": false}

## QB holding the ball: drift away from the nearest rusher inside the pocket.
static func qb_pocket(world, qb) -> Dictionary:
	var near = null
	var nd := INF
	for d in world.athletes:
		if d.team != qb.team and not d.is_grounded():
			var dist: float = d.position.distance_to(qb.position)
			if dist < nd:
				nd = dist
				near = d
	if near == null or nd > 4.0:
		return {"dir": Vector2.ZERO, "sprint": false}
	var away: Vector2 = (qb.position - near.position).normalized()
	away.y = minf(away.y, 0.0)   # never drift past the LOS while looking to throw
	return {"dir": away.normalized() if away.length() > 0.01 else Vector2(1, 0), "sprint": false}

## Ball carrier: head for the scoring end zone, juke defenders in the lane, and
## protect the ball (no sprint) when someone is closing from behind.
static func run_ball(world, c) -> Dictionary:
	var goal := Vector2(0, 1) if c.team == world.offense_team else Vector2(0, -1)
	var dir := goal
	var threat_behind := false
	for o in world.athletes:
		if o.team == c.team or o.is_grounded():
			continue
		var rel: Vector2 = o.position - c.position
		var ahead := rel.dot(goal)
		var side := rel.dot(Vector2(goal.y, -goal.x))
		if ahead > -0.5 and ahead < 5.0 and absf(side) < 2.5:
			var away := -signf(side) if absf(side) > 0.05 else (1.0 if c.position.x < world.field.width / 2.0 else -1.0)
			dir = (goal + Vector2(goal.y, -goal.x) * away * 1.3).normalized()
		# Ball security matches the strip rule (any pursuer closing in): don't sprint near defenders.
		if rel.length() < T.AI_PROTECT_BALL_RANGE:
			threat_behind = true
	# stay in bounds
	if c.position.x < 2.0:
		dir.x = maxf(dir.x, 0.3)
	elif c.position.x > world.field.width - 2.0:
		dir.x = minf(dir.x, -0.3)
	return {"dir": dir.normalized(), "sprint": not threat_behind}

static func pursue(world, a, c) -> Dictionary:
	var to: Vector2 = c.position - a.position
	to += c.velocity * clampf(to.length() / T.SPRINT_SPEED, 0.0, 0.6)  # lead the carrier
	if to.length() <= T.AI_DIVE_RANGE and a.can_act():
		a.facing = (c.position - a.position).normalized()
		world.tackle(a.id)
	return {"dir": to.normalized(), "sprint": true}

## Carrier's teammates: get in front of the nearest pursuer.
static func escort(world, a, c) -> Dictionary:
	if a.id == c.id:
		return run_ball(world, c)
	var best = null
	var best_d := INF
	for o in world.athletes:
		if o.team == a.team or o.is_grounded():
			continue
		var d: float = o.position.distance_to(c.position)
		if d < best_d:
			best_d = d
			best = o
	if best == null:
		return {"dir": Vector2(0, 1) if a.team == world.offense_team else Vector2(0, -1), "sprint": true}
	var spot: Vector2 = best.position + (c.position - best.position).normalized() * 0.9
	return {"dir": (spot - a.position).normalized(), "sprint": true}

## Steer around an opponent standing directly in the running lane.
static func avoid(world, a, dir: Vector2) -> Vector2:
	for o in world.athletes:
		if o.team == a.team or o.is_grounded():
			continue
		var rel: Vector2 = o.position - a.position
		var ahead := rel.dot(dir)
		var side := rel.dot(Vector2(dir.y, -dir.x))
		if ahead > 0.0 and ahead < 2.5 and absf(side) < 1.2:
			var away := -signf(side) if absf(side) > 0.05 else (1.0 if a.position.x < world.field.width / 2.0 else -1.0)
			return (dir + Vector2(dir.y, -dir.x) * away * 1.2).normalized()
	return dir

## Pass protection: get between the nearest free rusher and the carrier, face him.
static func protect(world, a, carrier) -> Dictionary:
	return approach_block(world, a, world.protection_target(a), carrier.position)

static func approach_block(world, a, target, lane: Vector2) -> Dictionary:
	if a.engaged_with >= 0:
		var held = world.get_athlete(a.engaged_with)
		return {"dir": (held.position - a.position).normalized(), "sprint": false}
	if target == null:
		return {"dir": Vector2.ZERO, "sprint": false}
	var spot: Vector2 = target.position + (lane - target.position).normalized() * 0.9
	var to: Vector2 = spot - a.position
	if to.length() < 0.2:
		to = target.position - a.position  # in position: face the defender
	return {"dir": to.normalized(), "sprint": false}
