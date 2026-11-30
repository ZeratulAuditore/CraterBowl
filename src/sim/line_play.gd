extends RefCounted
## Line Play 2.0 (umbrella #15, design docs/design/line-play-v2.md). Pure, deterministic.
## #518 contact read: when a block forms, both athletes' height (Low input / jumping / neither)
## and side (move dir across the blocker->rusher axis) decide the opening hit.
## World only calls in (`World._step_blocks` -> `contact`); constants live in tuning.gd.

const T := preload("res://src/sim/tuning.gd")

## Height at contact. LOW beats MID, MID beats HIGH, HIGH beats LOW.
enum Height { MID, LOW, HIGH }
## Side in the blocker's frame (his left / right as he faces the rusher).
enum Side { MIDDLE, LEFT, RIGHT }
## Read outcome. Wire value (3 bits in the snapshot): keep the order, 0 = no read yet.
enum Outcome { NONE, WIN, TIE, CHOP, FLIP, HURDLE, SLIP }
## Blocking mode from the play call (#520 wires it up). In ANCHOR a blocker's LOW reads as MID.
enum Mode { DRIVE, ANCHOR }

const LABELS := ["", "WIN", "TIE", "CHOP", "FLIP", "HURDLE", "BEAT"]   # contact cue text (#523)

## An athlete's height at contact. In the air is HIGH even with Low held: he can't chop mid-jump.
static func height(low: bool, jumping: bool) -> int:
	if jumping:
		return Height.HIGH
	return Height.LOW if low else Height.MID

## The side `move_dir` takes across the blocker->rusher `axis` (unit), in the blocker's frame.
## A rusher standing still (speed < ENGAGE_FOE_MOVING) reads MIDDLE: the side game needs commitment.
static func side(move_dir: Vector2, axis: Vector2, speed: float = INF) -> int:
	if speed < T.ENGAGE_FOE_MOVING:
		return Side.MIDDLE
	var across := move_dir.dot(Vector2(axis.y, -axis.x))   # + = the blocker's right
	if absf(across) < T.READ_SIDE_DEADZONE:
		return Side.MIDDLE
	return Side.RIGHT if across > 0.0 else Side.LEFT

static func beats(a: int, b: int) -> bool:
	return (a == Height.LOW and b == Height.MID) or (a == Height.MID and b == Height.HIGH) \
		or (a == Height.HIGH and b == Height.LOW)

## The opening hit. Height first; on equal height the rusher wins only by going to a side the
## blocker isn't on, else it's a tie.
static func read(blocker_height: int, blocker_side: int, rusher_height: int, rusher_side: int, mode: int = Mode.DRIVE) -> int:
	var bh := blocker_height
	if mode == Mode.ANCHOR and bh == Height.LOW:
		bh = Height.MID   # pass pro: no chop
	if bh != rusher_height:
		if beats(bh, rusher_height):
			if rusher_height == Height.HIGH:
				return Outcome.FLIP
			return Outcome.CHOP if bh == Height.LOW else Outcome.WIN
		return Outcome.HURDLE if rusher_height == Height.HIGH and bh == Height.LOW else Outcome.SLIP
	if rusher_side != Side.MIDDLE and rusher_side != blocker_side:
		return Outcome.SLIP
	return Outcome.TIE

## Does this outcome start an engagement (a grab)?
static func grabs(outcome: int) -> bool:
	return outcome == Outcome.WIN or outcome == Outcome.TIE

## Leverage bar at the grab: the read's winner starts ahead.
static func start_leverage(outcome: int) -> float:
	return T.READ_WIN_LEVERAGE if outcome == Outcome.WIN else 0.0

## Read blocker `b` against rusher `d` from their live state and this tick's inputs.
static func read_pair(b, d, b_input: Dictionary, d_input: Dictionary, mode: int = Mode.DRIVE) -> int:
	var axis: Vector2 = (d.position - b.position).normalized()
	var bh := height(b_input.get("low", false) == true, b.is_jumping())
	var rh := height(d_input.get("low", false) == true, d.is_jumping())
	var bs := side(b_input.get("dir", Vector2.ZERO), axis)
	var rs := side(d_input.get("dir", Vector2.ZERO), axis, d.velocity.length())
	return read(bh, bs, rh, rs, mode)

## Apply a read to the pair. Returns true when they engage (grab); the caller links them.
## Chop / flip knock the rusher down; hurdle grounds the blocker; slip and hurdle free the rusher
## with SHED_BURST and the usual immunity, and the beaten blocker can't re-engage for a while.
static func apply(outcome: int, b, d) -> bool:
	b.last_read = outcome
	d.last_read = outcome
	match outcome:
		Outcome.WIN, Outcome.TIE:
			d.leverage = start_leverage(outcome)
			return true
		Outcome.CHOP:
			d.recover_t = T.CHOP_DOWN
		Outcome.FLIP:
			d.recover_t = T.FLIP_DOWN
		Outcome.HURDLE, Outcome.SLIP:
			d.burst_t = T.SHED_BURST_TIME
			d.immune_t = T.BLOCK_IMMUNITY
			b.immune_t = T.BLOCKER_BEATEN
			if outcome == Outcome.HURDLE:
				b.recover_t = T.CHOP_MISS_DOWN
	return false
