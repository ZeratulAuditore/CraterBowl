extends "res://tests/visual/harness.gd"
## Playbook practice (#544, src/game/components/play_practice.gd): the PRACTICE button on menu →
## PLAYBOOKS, clicked for real, launches the game in practice with the playbook open in the editor.
## Then the practice HUD (the line-of-scrimmage bar top left, the play-call menu with the practiced
## playbook top right) after real clicks move the line to the opponent 40 and call a custom play;
## EDIT PLAYBOOK opens the editor on that playbook and play over the paused field, and BACK TO
## PRACTICE closes it.

const Store := preload("res://src/ui/playbook_store.gd")

func _book() -> Dictionary:
	return {"id": "pb1", "name": "Red Zone", "side": "offense", "size": 7, "plays": [
		{"name": "Smash", "kind": "pass", "formation": 0, "routes": {1: "CURL", 2: "CORNER", 3: "FLAT"}, "blocks": {}},
		{"name": "Hook Go", "kind": "pass", "formation": 0,
			"routes": {1: PackedVector2Array([Vector2(0, 7), Vector2(-3, 6)]), 2: "GO", 3: "WHEEL"}, "blocks": {}},
		{"name": "Toss Crack", "kind": "run", "formation": 0, "exchange": "pitch",
			"run": PackedVector2Array([Vector2(8, -5), Vector2(13, 0), Vector2(13, 14)]), "blocks": {5: "pull_right"}},
	]}

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	check(Store.save_books([_book()]), "a saved 7v7 offense playbook")
	var launch = root.get_node("Launch")
	launch.settings.player_name = "Ace"
	launch.settings.upnp = false
	var menu = preload("res://scenes/menu.tscn").instantiate()
	menu.set_meta("force_menu", true)
	root.add_child(menu)
	current_scene = menu
	for i in 3:
		await process_frame
	menu.show_screen("playbooks")
	for i in 2:
		await process_frame
	var practice: Button = menu.content.find_child("PracticePlays", true, false)
	check(practice != null and practice.text == "PRACTICE" and menu.content.get_node("PlaybookEditor").book.get("name") == "Red Zone",
		"PLAYBOOKS shows PRACTICE above the editor, Red Zone open")
	await capture("playbooks-practice-button")
	_click(practice)   # Launch.start_game: the game scene boots with these options as its args
	var game = null
	for i in 120:
		await process_frame
		if current_scene != null and current_scene != menu and current_scene.get("drill") != null:
			game = current_scene
			break
	check(game != null and launch.options.get("practice") == "plays" and launch.options.get("book") == "pb1",
		"PRACTICE launches play practice with Red Zone %s" % str(launch.options))
	if game == null:
		finish()
		return
	game.set_physics_process(false)
	game.set_process(false)
	await _settle(game)
	var bar = game.play_practice.bar
	check(game.drill.kind == "plays" and game.pres.overlay.picker.book_l.text == "RED ZONE", "practicing Red Zone")
	check(bar.visible and game.play_practice.line_l.text == "OWN 30", "the line bar starts on the own 30")
	for i in 3:
		_click(bar.find_child("LineUp10", true, false))
		await process_frame
	check(game.world.los_y == 60.0 and game.play_practice.line_l.text == "OPP 40", "three +10 clicks spot the ball on the opponent 40")
	_click(_card(game, "Hook Go"))
	await _settle(game)
	check(game.world.play_name == "Hook Go" and not game.world.custom_play.is_empty(), "a click calls the custom play")
	await capture("practice-plays-hud")

	_click(bar.find_child("EditPlaybook", true, false))
	await process_frame
	await process_frame
	var ed = game.play_practice.editor
	check(ed != null and ed.book.get("id") == "pb1" and paused, "EDIT PLAYBOOK opens Red Zone over the paused field")
	check(ed != null and ed._play().get("name") == "Hook Go", "on the called play")
	await capture("practice-plays-editor")
	_click(game.play_practice.find_child("BackToPractice", true, false))
	await process_frame
	check(game.play_practice.editor == null and not paused and game.world.los_y == 60.0, "BACK TO PRACTICE: same line, field running")
	check(game.world.play_name == "Hook Go" and not game.world.custom_play.is_empty(), "Hook Go is still the call")
	finish()

func _settle(game) -> void:
	game.play_picker_open = true
	var cx: float = game.world.field.width / 2.0   # frame the line the same way every time (no process)
	game.camera.global_position = Vector3(cx, 24, -(game.world.los_y - 14.0))
	game.camera.look_at(Vector3(cx, 0, -(game.world.los_y + 13.0)))
	for i in 2:
		game._render()
		game.pres.overlay._refresh_picker(game, false)
		game._render()   # the bar follows the menu (on_render)
		for view in game.views:
			view.interpolate(1.0)
			view.set_process(false)   # no idle-animation drift between runs
			view.anim.pause()
		await process_frame

func _card(game, text: String) -> Button:
	for button in game.pres.overlay.picker_grid.get_children():
		if button.visible and button.text == text:
			return button
	return null

func _click(button: Button) -> void:
	if button == null:
		check(false, "missing button")
		return
	var at := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = at
		event.global_position = at
		root.push_input(event)
