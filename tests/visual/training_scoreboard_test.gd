extends "res://tests/visual/harness.gd"
## #147: the training ground has no match, so no match scoreboard. The jumbotron shows the
## drill's title instead of HELIOS 0 NEBULA 0 and a frozen game clock, and the scorebug hides
## the team score cells and game clock so the drill's own line (FREE ROAM, a station's
## streak or race) gets the whole row. Back in a match, both come back.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var overlay = game.pres.overlay
	game.start_practice("hub")
	await _frames(60)   # the camera settles behind the player at the spawn
	await _refresh(overlay)
	check(game.drill != null and game.drill.kind == "hub", "training ground loaded")
	_check_screens(game, "TRAINING GROUND")
	_check_drill_bug(overlay, "FREE ROAM")
	check(overlay.mode_l.text == "TRAINING GROUND", "details row names the training ground (%s)" % overlay.mode_l.text)
	await capture("training-ground-scoreboard")

	# A station: its own title on the jumbotron, its score/streak line across the bug.
	game.start_practice("blocking")
	await _refresh(overlay)
	_check_screens(game, "BLOCKING")
	_check_drill_bug(overlay, game.drill.label())

	# Back to a match: the score cells, game clock and match jumbotron return.
	game.configure(7)
	game.series.start(0, 30.0)
	await _refresh(overlay)
	check(game.drill == null, "match configured")
	for t in 2:
		check(overlay.team_score[t].is_visible_in_tree() and overlay.timeout_meters[t].is_visible_in_tree(), "match: team %d score cell is back" % t)
	check(overlay.clock_l.is_visible_in_tree() and overlay.clock_l.text == game.series.clock.label(), "match: game clock is back (%s)" % overlay.clock_l.text)
	for screen in game.pres.stadium.jumbo_labels:
		check(screen.text.begins_with("HELIOS 0   NEBULA 0\n"), "match: jumbotron shows the score (%s)" % screen.text.replace("\n", " / "))
	finish()

func _check_screens(game, expected: String) -> void:
	var screens: Array = game.pres.stadium.jumbo_labels
	check(not screens.is_empty(), "stadium has screens")
	for screen in screens:
		check(screen.text == expected, "jumbotron shows %s, no match score or clock (%s)" % [expected, screen.text.replace("\n", " / ")])

## The bug keeps its fixed width; only the drill line shows on its top row, centered.
func _check_drill_bug(overlay, line: String) -> void:
	check(overlay.bug.is_visible_in_tree() and is_equal_approx(overlay.bug.size.x, overlay.BUG_W), "scorebug keeps its fixed %d px width (%.1f)" % [overlay.BUG_W, overlay.bug.size.x])
	for t in 2:
		check(not overlay.team_score[t].is_visible_in_tree() and not overlay._abbr_l[t].is_visible_in_tree(), "drill: team %d score cell hidden" % t)
	check(not overlay.clock_l.is_visible_in_tree(), "drill: no game clock cell")
	check(overlay.down_l.is_visible_in_tree() and overlay.down_l.text == line, "drill line on the bug (%s)" % overlay.down_l.text)
	var bug: Rect2 = overlay.bug.get_global_rect()
	check(absf(overlay.down_l.get_global_rect().get_center().x - bug.get_center().x) < 2.0, "drill line spans the bug's row (centered)")

## Refresh the scorebug text now (it updates at TEXT_HZ), expire any drill banner, and let it lay out.
func _refresh(overlay) -> void:
	overlay._text_t = 0.0
	overlay.banner_t = 0.0
	for frame in 5:
		await process_frame

func _frames(n: int) -> void:
	for i in n:
		await physics_frame
