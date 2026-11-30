extends "res://tests/test_case.gd"
## Line Play 2.0 contact read (#518, docs/design/line-play-v2.md): LinePlay.read over every
## height x side combination, the height / side inputs, and each outcome in a real World.

const World := preload("res://src/sim/world.gd")
const Athlete := preload("res://src/sim/athlete.gd")
const LinePlay := preload("res://src/sim/line_play.gd")
const P := preload("res://src/net/protocol.gd")
const T := preload("res://src/sim/tuning.gd")
const DT := 1.0 / 60.0

const L := LinePlay.Height.LOW
const M := LinePlay.Height.MID
const H := LinePlay.Height.HIGH
const SIDES := [LinePlay.Side.MIDDLE, LinePlay.Side.LEFT, LinePlay.Side.RIGHT]
const O := LinePlay.Outcome

## Height results that don't depend on side: [blocker, rusher] -> outcome. Equal heights go to sides.
const BY_HEIGHT := {
	[L, M]: O.CHOP, [M, H]: O.FLIP, [H, L]: O.WIN,      # blocker wins
	[M, L]: O.SLIP, [H, M]: O.SLIP, [L, H]: O.HURDLE,   # rusher wins
}

func _side_rule(bs: int, rs: int) -> int:
	return O.SLIP if rs != LinePlay.Side.MIDDLE and rs != bs else O.TIE

func test_read_table_every_height_and_side() -> void:
	var n := 0
	for bh in [L, M, H]:
		for rh in [L, M, H]:
			for bs in SIDES:
				for rs in SIDES:
					var want: int = BY_HEIGHT.get([bh, rh], _side_rule(bs, rs)) if bh != rh else _side_rule(bs, rs)
					assert_eq(LinePlay.read(bh, bs, rh, rs), want, "read(b %d/%d, r %d/%d)" % [bh, bs, rh, rs])
					n += 1
	assert_eq(n, 81, "every combination")

func test_side_rule_spelled_out() -> void:
	var S := LinePlay.Side
	assert_eq(LinePlay.read(M, S.MIDDLE, M, S.MIDDLE), O.TIE, "straight on: tie")
	assert_eq(LinePlay.read(M, S.LEFT, M, S.LEFT), O.TIE, "blocker mirrors the rusher: tie")
	assert_eq(LinePlay.read(M, S.LEFT, M, S.RIGHT), O.SLIP, "rusher goes where the blocker isn't")
	assert_eq(LinePlay.read(M, S.MIDDLE, M, S.RIGHT), O.SLIP, "a set blocker loses the side to a committed rusher")
	assert_eq(LinePlay.read(M, S.RIGHT, M, S.MIDDLE), O.TIE, "blocker guesses wrong, rusher straight: tie")

func test_anchor_mode_has_no_chop() -> void:
	var S := LinePlay.Side
	var A := LinePlay.Mode.ANCHOR
	assert_eq(LinePlay.read(L, S.MIDDLE, M, S.MIDDLE, A), O.TIE, "LOW reads as MID: tie, not chop")
	assert_eq(LinePlay.read(L, S.MIDDLE, H, S.MIDDLE, A), O.FLIP, "LOW-as-MID catches a jumper")
	assert_eq(LinePlay.read(L, S.MIDDLE, L, S.MIDDLE, A), O.SLIP, "LOW-as-MID loses to a dip")
	assert_eq(LinePlay.read(L, S.MIDDLE, M, S.MIDDLE), O.CHOP, "DRIVE (default) allows the chop")

func test_height_and_side_inputs() -> void:
	assert_eq(LinePlay.height(false, false), M, "neither: MID")
	assert_eq(LinePlay.height(true, false), L, "Low held: LOW")
	assert_eq(LinePlay.height(false, true), H, "jumping: HIGH")
	assert_eq(LinePlay.height(true, true), H, "in the air beats Low")
	var axis := Vector2(0, 1)   # blocker faces +y: his right is +x
	assert_eq(LinePlay.side(Vector2(1, 0), axis), LinePlay.Side.RIGHT, "+x is the blocker's right")
	assert_eq(LinePlay.side(Vector2(-1, 0), axis), LinePlay.Side.LEFT, "-x is his left")
	assert_eq(LinePlay.side(Vector2(0.3, -1).normalized(), axis), LinePlay.Side.MIDDLE, "inside the deadzone")
	assert_eq(LinePlay.side(Vector2(0.5, -1).normalized(), axis), LinePlay.Side.RIGHT, "past the deadzone")
	assert_eq(LinePlay.side(Vector2(1, 0), axis, T.ENGAGE_FOE_MOVING - 0.1), LinePlay.Side.MIDDLE, "standing rusher: MIDDLE")
	assert_eq(LinePlay.side(Vector2(1, 0), Vector2(0, -1)), LinePlay.Side.LEFT, "frame turns with the blocker")

func test_read_is_deterministic() -> void:
	var a := _pair_world()
	var b := _pair_world()
	var inp := {3: {"dir": Vector2(0.8, -0.6), "sprint": true}}
	for i in 30:
		a.step(inp, DT)
		b.step(inp, DT)
	assert_eq(a.athletes[3].last_read, b.athletes[3].last_read, "same inputs, same read")
	assert_eq(a.athletes[3].position, b.athletes[3].position, "same outcome")

# ---- World: each outcome where the engagement forms (World._step_blocks) ----

var events: Array = []

## A C with the ball's QB behind, a bot OL facing a DL 0.9 yd in front: the next step engages.
func _pair_world() -> World:
	events.clear()
	var w := World.new()
	w.add_athlete(0, Athlete.Role.C, Vector2(26, 20))
	w.add_athlete(0, Athlete.Role.QB, Vector2(26, 15))
	w.add_athlete(0, Athlete.Role.OL, Vector2(40, 24.6))
	w.add_athlete(1, Athlete.Role.DL, Vector2(40, 25.5))
	w.setup_formation(25.0)
	w.athletes[2].position = Vector2(40, 24.6)
	w.athletes[3].position = Vector2(40, 25.5)
	w.event.connect(func(n, d): events.append([n, d]))
	w.snap()
	w.athletes[2].facing = Vector2(0, 1)
	return w

func _read_event() -> Dictionary:
	for e in events:
		if e[0] == "read":
			return e[1]
	return {}

## One engage tick. ol / dl inputs; `dl_moving` gives the DL a run-up velocity along his dir.
func _contact(ol_in: Dictionary, dl_in: Dictionary, dl_jump := false) -> World:
	var w := _pair_world()
	var dl: Athlete = w.athletes[3]
	if dl_in.has("dir"):
		dl.velocity = dl_in["dir"] * 5.0
	if dl_jump:
		dl.jump_t = T.JUMP_TIME
	w.step({2: ol_in, 3: dl_in}, DT)
	return w

func test_tie_grabs_at_zero_leverage() -> void:
	var w := _contact({}, {"dir": Vector2(0, -1)})
	var dl: Athlete = w.athletes[3]
	assert_eq(_read_event().get("outcome"), O.TIE, "straight on, both MID")
	assert_eq(dl.engaged_with, 2, "grab: engaged")
	assert_eq(dl.leverage, 0.0, "tie starts the bar at 0")
	assert_eq([w.athletes[2].last_read, dl.last_read], [O.TIE, O.TIE], "both sides remember the read")

func test_blocker_win_grabs_with_leverage() -> void:
	# A dipping rusher (LOW) caught by a blocker in the air is the HIGH > LOW win.
	var w := _pair_world()
	var ol: Athlete = w.athletes[2]
	var dl: Athlete = w.athletes[3]
	ol.jump_t = T.JUMP_TIME
	dl.velocity = Vector2(0, -5)
	w.step({3: {"dir": Vector2(0, -1), "low": true}}, DT)
	assert_eq(_read_event().get("outcome"), O.WIN, "HIGH beats LOW")
	assert_eq(dl.engaged_with, 2, "grab")
	assert_near(dl.leverage, T.READ_WIN_LEVERAGE, 0.0001, "winner starts +0.4")

func test_chop_knocks_the_rusher_down() -> void:
	var w := _contact({"low": true}, {"dir": Vector2(0, -1)})
	var dl: Athlete = w.athletes[3]
	assert_eq(_read_event().get("outcome"), O.CHOP, "LOW beats MID")
	assert_eq(dl.engaged_with, -1, "no engagement")
	assert_true(dl.is_grounded() and absf(dl.recover_t - T.CHOP_DOWN) < 0.05, "rusher down for CHOP_DOWN (%.2f)" % dl.recover_t)
	assert_true(not events.any(func(e): return e[0] == "block"), "no block event")

func test_flip_catches_a_jumper() -> void:
	var w := _contact({}, {"dir": Vector2(0, -1)}, true)
	var dl: Athlete = w.athletes[3]
	assert_eq(_read_event().get("outcome"), O.FLIP, "MID beats HIGH")
	assert_eq(dl.engaged_with, -1, "no engagement")
	assert_true(dl.is_grounded() and dl.recover_t > T.CHOP_DOWN, "rusher down for FLIP_DOWN (%.2f)" % dl.recover_t)
	w.step({}, DT)
	assert_true(not dl.is_jumping(), "knocked out of the air")

func test_hurdle_frees_the_rusher_and_grounds_the_blocker() -> void:
	var w := _contact({"low": true}, {"dir": Vector2(0, -1)}, true)
	var ol: Athlete = w.athletes[2]
	var dl: Athlete = w.athletes[3]
	assert_eq(_read_event().get("outcome"), O.HURDLE, "HIGH over a chop")
	assert_eq(dl.engaged_with, -1, "rusher free")
	assert_true(dl.burst_t > 0.0 and dl.immune_t > 0.0, "burst and immunity")
	assert_true(ol.is_grounded() and absf(ol.recover_t - T.CHOP_MISS_DOWN) < 0.05, "blocker grounded CHOP_MISS_DOWN")

func test_slip_frees_the_rusher_with_a_burst() -> void:
	var w := _contact({}, {"dir": Vector2(0.8, -0.6)})   # rusher cuts to the blocker's right
	var ol: Athlete = w.athletes[2]
	var dl: Athlete = w.athletes[3]
	assert_eq(_read_event().get("outcome"), O.SLIP, "went where the blocker isn't")
	assert_eq(dl.engaged_with, -1, "no engagement")
	assert_true(absf(dl.burst_t - T.SHED_BURST_TIME) < 0.05, "SHED_BURST running (%.2f)" % dl.burst_t)
	assert_true(ol.immune_t > T.BLOCK_IMMUNITY, "blocker beaten: can't re-engage yet")
	w.step({3: {"dir": Vector2(0.8, -0.6)}}, DT)
	assert_eq(dl.engaged_with, -1, "no instant re-engage")

func test_mirrored_side_ties() -> void:
	# A human holding Grab keeps his facing while he steps across; a bot would turn and not engage.
	var w := _contact({"dir": Vector2(1, 0), "block": true, World.HUMAN: true}, {"dir": Vector2(0.8, -0.6)})   # both to his right
	assert_eq(_read_event().get("outcome"), O.TIE, "the blocker mirrored")
	assert_eq(w.athletes[3].engaged_with, 2, "grab")

func test_burst_speeds_the_rusher_up() -> void:
	var a := Athlete.new(0, 1, Athlete.Role.DL, Vector2(20, 30))
	var b := Athlete.new(1, 1, Athlete.Role.DL, Vector2(30, 30))
	b.burst_t = T.SHED_BURST_TIME
	for i in 20:
		a.step(Vector2(0, -1), true, DT)
		b.step(Vector2(0, -1), true, DT)
	assert_true(b.speed() > a.speed() * 1.2, "burst runs %.2f vs %.2f" % [b.speed(), a.speed()])
	for i in 30:
		b.step(Vector2(0, -1), true, DT)
	assert_eq(b.burst_t, 0.0, "burst runs out")

func test_read_and_burst_ride_the_snapshot() -> void:
	var w := _contact({}, {"dir": Vector2(0.8, -0.6)})
	var m := preload("res://src/sim/match.gd").new(w)
	var snap := P.encode_snapshot(m, 1)
	var copy := Athlete.new(3, 1, Athlete.Role.DL)
	P.apply_athlete_state(copy, snap, 3)
	assert_eq(copy.last_read, O.SLIP, "read outcome round-trips")
	assert_true(absf(copy.burst_t - w.athletes[3].burst_t) <= 1.0 / 60.0 + 0.0001, "burst ticks round-trip")
	for outcome in range(O.size()):
		w.athletes[3].last_read = outcome
		P.apply_athlete_state(copy, P.encode_snapshot(m, 1), 3)
		assert_eq(copy.last_read, outcome, "outcome %d fits the 3 bits" % outcome)
		assert_eq(copy.role, Athlete.Role.DL, "role untouched")
		assert_true(copy.dive_t == 0.0, "dive bits untouched")
	w.athletes[3].last_read = 0
	w.athletes[3].burst_t = 0.0
	var plain := var_to_bytes(P.encode_snapshot(m, 1)).size()
	w.athletes[3].last_read = O.SLIP
	w.athletes[3].burst_t = T.SHED_BURST_TIME
	assert_eq(var_to_bytes(P.encode_snapshot(m, 1)).size(), plain, "the read and the burst cost no snapshot bytes (#193)")
