extends SkeletonModifier3D
## Stumble pose (#389): the upper body pitches forward, the head lifts back toward the field and
## the free arms fling out for balance, then it all eases back into the run. Runs after
## athlete_pose.gd (carry, catch, look), so a tucked ball stays tucked. Keyed off the sim's
## stumble tier and time left (live and online) or the replay frame's bits, never events, so
## live, online and replays look the same. View-only; inactive (no per-frame cost) when upright.

const Tick := preload("res://src/sim/tick.gd")
const Athlete := preload("res://src/sim/athlete.gd")
const Replay := preload("res://src/sim/replay.gd")

const PEAK_T := 0.1            # s after the trip at which the lean peaks
const BOBBLE_AMOUNT := 0.45    # a bobble is a smaller version of the same lurch
const SPINE_PITCH := deg_to_rad(11.0)   # per spine bone (3): about 33 deg forward at the peak
const HEAD_UP := deg_to_rad(16.0)       # the head lifts back up: eyes stay on the field
const ARMS_OUT := deg_to_rad(28.0)      # 40 read as "jazz hands" in the prototype
const ARMS_FWD := deg_to_rad(18.0)
const ANIM_DIP := 0.4          # the run clip slows by up to this at the peak
const SPINE := ["spine_01", "spine_02", "spine_03"]
const ARMS := [["upperarm_l", 1.0], ["upperarm_r", -1.0]]   # bone, side (+ = the athlete's left)
## Catch-step (#390): a STUMBLE throws the trailing foot out ahead to catch the fall. Two-bone IK
## plants it STEP_AHEAD (skeleton units) in front of its hip, on the ground; it peaks at
## STEP_PEAK s and hands back to the clip by STEP_END s.
const STEP_AHEAD := 0.42
const STEP_PEAK := 0.12
const STEP_END := 0.36
const STEP_WEIGHT := 0.8
const LEGS := {"l": ["thigh_l", "calf_l", "foot_l"], "r": ["thigh_r", "calf_r", "foot_r"]}

var weight := 0.0   # 0 = upright, 1 = peak of a STUMBLE
var free_r := 1.0   # 0 while the right arm carries the ball or reaches for a pass
var free_l := 1.0
var elapsed := 0.0  # s since the trip, as shown (display-rate clock)
var tier := 0       # Athlete.Stumble being shown (stumble_ragdoll.gd reads it)
var step := 0.0     # catch-step weight, 0..STEP_WEIGHT
var step_side := "" # the leg taking the catch-step ("l"/"r"), picked on its first frame
var _bones := {}
var _ok := false

## Lean weight `elapsed` s into a stumble of `tier`: up by PEAK_T, back to 0 at the tier's end.
static func envelope(tier: int, t: float) -> float:
	if tier == Athlete.Stumble.NONE:
		return 0.0
	var dur := Athlete.stumble_time(tier)
	var peak := minf(PEAK_T, dur * 0.4)
	var amount := BOBBLE_AMOUNT if tier == Athlete.Stumble.BOBBLE else 1.0
	return amount * smoothstep(0.0, peak, t) * (1.0 - smoothstep(peak, dur, t))

## Catch-step weight `t` s into a stumble of `tier` (bobbles take none).
static func step_envelope(tier: int, t: float) -> float:
	if tier != Athlete.Stumble.STUMBLE:
		return 0.0
	return STEP_WEIGHT * smoothstep(0.0, STEP_PEAK, t) * (1.0 - smoothstep(STEP_PEAK, STEP_END, t))

## Follow a live athlete (sim stumble state; null or a stub without it: none) or, for a replay
## view, the frame's flags.
func follow(athlete, replay_flags: int, delta: float) -> void:
	tier = 0
	var left := 0.0
	var dt := Tick.DT
	if replay_flags >= 0:
		tier = Replay.stumble_tier_of(replay_flags)
		left = Replay.stumble_left_of(replay_flags)
		dt = Replay.FRAME_EVERY * Tick.DT
	elif athlete != null and athlete.get("stumble_t") != null and athlete.stumble_t > 0.0:
		tier = athlete.stumble_tier
		left = athlete.stumble_t
	if tier == Athlete.Stumble.NONE:
		weight = 0.0
		step = 0.0
		step_side = ""
	else:
		# Our clock runs at display rate between sim ticks (or replay frames) but never leaves
		# [source, source + one step]: a new trip, a seek, a pause or slow motion stays in sync.
		var src := Athlete.stumble_time(tier) - left
		elapsed = clampf(elapsed + delta, src, src + dt)
		weight = envelope(tier, elapsed)
		step = step_envelope(tier, elapsed)
	if active != (weight > 0.0):
		active = weight > 0.0

## Multiplier for the run clip's playback speed (player.gd _play).
func anim_scale() -> float:
	return 1.0 - ANIM_DIP * weight

func _process_modification() -> void:
	apply(get_skeleton())

func apply(sk: Skeleton3D) -> void:
	if sk == null or weight <= 0.0:
		return
	if _bones.is_empty():
		for n in SPINE + ["Head", "upperarm_r", "upperarm_l"] + LEGS.l + LEGS.r:
			_bones[n] = sk.find_bone(n)
		_ok = not _bones.values().has(-1)
	if not _ok:
		return
	# Skeleton space: +Y up, +Z forward, +X the athlete's left. Spine and head turn about the
	# same X axis, so the three spine turns add up to the lean and the head undoes part of it.
	var lean := Basis(Vector3.RIGHT, SPINE_PITCH * weight)
	for n in SPINE:
		_turn(sk, _bones[n], lean)
	_turn(sk, _bones.Head, Basis(Vector3.RIGHT, -HEAD_UP * weight))
	for arm in ARMS:
		var k: float = weight * (free_l if arm[1] > 0.0 else free_r)
		if k > 0.0:
			_turn(sk, _bones[arm[0]], Basis(Vector3.BACK, ARMS_OUT * k * arm[1]) * Basis(Vector3.RIGHT, -ARMS_FWD * k))
	if step > 0.0:
		_catch_step(sk)

## Plant the trailing foot ahead of its hip on the ground (skeleton space: +Z forward, +Y up),
## knee bending forward; the foot keeps its own orientation. Blends by `step`.
func _catch_step(sk: Skeleton3D) -> void:
	if step_side == "":   # the trailing foot (further back) is the one swinging through
		step_side = "l" if _g(sk, "foot_l").origin.z < _g(sk, "foot_r").origin.z else "r"
	var leg: Array = LEGS[step_side]
	var gu := _g(sk, leg[0])
	var gl := _g(sk, leg[1])
	var gf := _g(sk, leg[2])
	var ground := sk.get_bone_global_rest(_bones[leg[2]]).origin.y
	var target := Vector3(gu.origin.x, ground, gu.origin.z + STEP_AHEAD)
	var a := gu.origin.distance_to(gl.origin)
	var b := gl.origin.distance_to(gf.origin)
	var to := target - gu.origin
	var d := clampf(to.length(), absf(a - b) + 0.001, a + b - 0.001)
	var dir := to.normalized()
	var pole := Vector3.BACK   # skeleton +Z: the knee comes forward
	var bend := (pole - dir * pole.dot(dir)).normalized()
	var cos_a := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var knee := gu.origin + dir * (a * cos_a) + bend * (a * sqrt(1.0 - cos_a * cos_a))
	var ru := Basis(Quaternion((gl.origin - gu.origin).normalized(), (knee - gu.origin).normalized()))
	var nu := ru * gu.basis
	var rl := Basis(Quaternion((ru * (gf.origin - gl.origin)).normalized(), (gu.origin + dir * d - knee).normalized()))
	var nl := rl * nu * gu.basis.inverse() * gl.basis
	var parent := sk.get_bone_parent(_bones[leg[0]])
	var pb := sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis()
	_set_local(sk, _bones[leg[0]], pb.inverse() * nu)
	_set_local(sk, _bones[leg[1]], nu.inverse() * nl)
	_set_local(sk, _bones[leg[2]], nl.inverse() * gf.basis)

func _g(sk: Skeleton3D, bone: String) -> Transform3D:
	var g := sk.get_bone_global_pose(_bones[bone])
	return Transform3D(g.basis.orthonormalized(), g.origin)

## Blend `bone`'s local rotation toward `local` by `step`.
func _set_local(sk: Skeleton3D, bone: int, local: Basis) -> void:
	var from := sk.get_bone_pose_rotation(bone)
	sk.set_bone_pose_rotation(bone, from.slerp(local.orthonormalized().get_rotation_quaternion(), step))

## Rotate `bone` by `r` (skeleton space, about the bone's own origin) on top of its pose.
func _turn(sk: Skeleton3D, bone: int, r: Basis) -> void:
	var parent := sk.get_bone_parent(bone)
	var p := sk.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis()
	var local := Basis(sk.get_bone_pose_rotation(bone))
	sk.set_bone_pose_rotation(bone, (p.inverse() * r * p * local).orthonormalized().get_rotation_quaternion())
