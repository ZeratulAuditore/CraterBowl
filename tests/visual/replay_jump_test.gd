extends "res://tests/visual/harness.gd"
## #380: the instant replay shows a jump. The controlled QB jumps with the real Space key in live
## play (as jump_test.gd), lands and steps out of bounds to end the play. The play is replayed
## with V, paused and set to the frame of the jump's peak: the replayed view is airborne in the
## looping Jump clip. Frames are counted from the key press, not the wall clock; the camera
## settles before the jump (#124).

const T := preload("res://src/sim/tuning.gd")
const PEAK_TICKS := 18   # JUMP_TIME / 2 at 60 Hz

var game

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	game.auto_next = false
	game.opening_kickoff = false
	game.configure(7)
	game.ai.defense_enabled = false
	game.pov_enabled = false
	var w = game.world
	game.series.start(0, 30.0)
	game.set_controlled(game.my_id)
	await _frames(5)
	_key(KEY_SPACE)
	check(w.phase == game.World.Phase.LIVE, "Space snaps")
	var me = w.get_athlete(game.controlled_id)
	me.position = Vector2(40.0, 22.0)
	me.velocity = Vector2.ZERO
	me.facing = Vector2(0, 1)
	for i in 120:
		if w.ball.is_held_by(me.id):
			break
		await physics_frame
	check(w.ball.is_held_by(me.id), "QB holds the snap")
	await _settle()
	_key(KEY_SPACE)
	check(me.is_jumping(), "Space jumps in live play")
	var jump_frame: int = game.replay.frames.size()
	var view = game.views[me.id]
	var live_lift := 0.0
	await _frames(PEAK_TICKS)
	live_lift = view.body.position.y
	await capture("replay-jump-live")
	await _frames(30)   # the whole hop is on tape
	check(not me.is_jumping(), "landed before the replay")
	me.position.x = -0.5   # out of bounds: whistle, so V opens the replay
	for i in 30:
		if w.phase == game.World.Phase.DEAD:
			break
		await physics_frame
	check(w.phase == game.World.Phase.DEAD, "play whistled dead")

	_key(KEY_V)
	check(game.replay_active, "V opens the instant replay")
	_key(KEY_SPACE)   # pause
	check(game.replay.paused, "replay paused")
	var peak: int = jump_frame + PEAK_TICKS / game.Replay.FRAME_EVERY
	game.replay.time = float(peak)
	for i in 3:
		_key(KEY_C)   # Broadcast -> End zone -> Sky -> Player: close on the jumper
	check(game.REPLAY_CAMS[game.replay_cam] == "Player", "player replay camera (%s)" % game.REPLAY_CAMS[game.replay_cam])
	await _frames(45)   # the ball hug eases in
	await _settle()   # the paused replay redraws the same frame while the camera eases in
	await RenderingServer.frame_post_draw
	var smp: Dictionary = game.replay.sample()
	var left: float = smp["jump"][me.id] if smp.has("jump") else 0.0
	check(live_lift > T.JUMP_HEIGHT * 0.8, "live peak: body lifted (%.2f)" % live_lift)
	check(left > 0.0, "the recording has the jump at the peak frame (%.3f s left)" % left)
	check(view.replay_flags >= 0, "the view is showing the replay")
	check(view._cur == "Jump", "replayed peak: looping Jump clip (%s)" % view._cur)
	check(view.body.position.y > T.JUMP_HEIGHT * 0.8, "replayed peak: body lifted (%.2f)" % view.body.position.y)
	check(view.ball_node == game.ball_view and game.ball_view.global_position.y > T.BALL_CARRY_HEIGHT + T.JUMP_HEIGHT * 0.5,
		"the ball rides the jump in his hands (%.2f)" % game.ball_view.global_position.y)
	check(view.pose.secure > 0.9, "he hugs it as live (%.2f)" % view.pose.secure)
	await capture("replay-jump-peak")
	game.replay.time = float(jump_frame - 3)   # back before the takeoff
	await _frames(3)
	await process_frame
	check(view.jump_pose.land_t == 0.0 and view._cur != "Jump_Land", "a step back out of the air doesn't land him (%s)" % view._cur)
	game.replay.time = float(jump_frame + T.JUMP_TIME * game.Replay.FPS + 2.0)   # just landed, standing
	await _frames(20)   # longer than the landing pose: a pause must hold it
	await process_frame
	check(view._cur == "Jump_Land", "paused just after the landing, he holds the landing pose (%s)" % view._cur)
	game.replay.time = float(peak)
	await _frames(3)
	_key(KEY_V)
	check(not game.replay_active, "V closes the replay mid-jump")
	await physics_frame
	await physics_frame
	await process_frame
	await process_frame
	check(view.replay_flags < 0 and view.jump_pose.vis_t == 0.0 and view.jump_pose.land_t == 0.0 and view._cur != "Jump_Land",
		"back live, the replayed jump doesn't land (%s)" % view._cur)
	finish()

func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._unhandled_key_input(ev)

## Run frames until the camera has stopped moving, so captures don't depend on frame counts.
func _settle() -> void:
	var last: Transform3D = game.camera.global_transform
	var still := 0
	for frame in 400:
		await process_frame
		var t: Transform3D = game.camera.global_transform
		still = 0 if t.origin.distance_to(last.origin) > 0.0001 or not t.basis.is_equal_approx(last.basis) else still + 1
		last = t
		if still >= 3:
			print("VISUAL INFO camera settled after %d frames" % frame)
			break

func _frames(n: int) -> void:
	for i in n:
		await physics_frame
