extends "res://src/game/component.gd"
## Playbook practice (#544): menu → PLAYBOOKS → PRACTICE, or `-- --practice=plays --size=N --book=ID`.
## Your offense playbook (Default when there's none) against a bot defense running its normal
## calls, from a line you pick. Every rep starts 1st and 10 from that line (main.next_play calls
## respot()): no clock, score, downs or flags carry over. A rep lines up on the play called (its
## current version), else the playbook's first, so Space re-runs it; Repeat last still works.
## While the play-call menu is up, a bar at the top left moves the line and opens the playbook
## editor (src/ui/playbook_editor.gd) over the paused field. Closing it (BACK TO PRACTICE or Esc)
## reloads the saved playbook and lines the rep up again, so the edited play is in the menu at once.

const UITheme := preload("res://src/ui/ui_theme.gd")
const Store := preload("res://src/ui/playbook_store.gd")
const Editor := preload("res://src/ui/playbook_editor.gd")
const PlayCallMenu := preload("res://src/game/play_call_menu.gd")
const Caller := preload("res://src/game/components/playbook_caller.gd")
const Drills := preload("res://src/sim/drills.gd")
const STEPS := {"LineDown10": -10, "LineDown1": -1, "LineUp1": 1, "LineUp10": 10}

var los := Drills.LOS     # the line every rep starts from, in yards from our goal line
var book_id := ""         # the playbook practiced, "" = Default
var store_path := Store.DEFAULT_PATH
var bar: PanelContainer   # the line picker + EDIT PLAYBOOK (tests press its buttons)
var line_l: Label
var editor: Editor        # the in-game editor while it is open
var _layer: CanvasLayer
var _editor_root: Control

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # the editor runs (and Esc closes it) while the field is paused
	_layer = CanvasLayer.new()
	_layer.layer = 45   # over the match HUD (5), under the post-game show (60) and the Esc menu (90)
	add_child(_layer)
	bar = PanelContainer.new()
	bar.name = "PracticeBar"
	bar.theme = PlayCallMenu.menu_theme()
	var pst := UITheme.box(Color(0.055, 0.078, 0.14, 0.92), Color(0.36, 0.88, 1.0).darkened(0.5), 1, 8)
	pst.set_content_margin_all(10)
	bar.add_theme_stylebox_override("panel", pst)
	bar.position = Vector2(16, 16)
	bar.visible = false
	_layer.add_child(bar)
	var col := VBoxContainer.new()
	bar.add_child(col)
	col.add_child(UITheme.heading("LINE OF SCRIMMAGE", 15, UITheme.CYAN))
	var row := HBoxContainer.new()
	col.add_child(row)
	for n in STEPS:
		if STEPS[n] == 1:
			line_l = UITheme.heading("", 20)
			line_l.custom_minimum_size.x = 110
			line_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(line_l)
		_button(row, n, "%+d" % STEPS[n], move_line.bind(STEPS[n]))
	_button(col, "EditPlaybook", "EDIT PLAYBOOK", open_editor)
	on_configure()   # added after main's first configure()

func _button(parent: Node, n: String, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.name = n
	b.text = text
	b.focus_mode = Control.FOCUS_NONE   # Space snaps; it must never press a focused button
	b.pressed.connect(cb)
	parent.add_child(b)

func active() -> bool:
	return ctx.practice_kind() == "plays"

func _size() -> int:
	return ctx.world.athletes.size() / 2

func on_configure() -> void:
	bar.visible = false
	if not active():
		return
	book_id = ctx.arg("book")
	_use_book()
	respot(false, false)   # a new session opens on the playbook's first play, as a match does

func on_render() -> void:
	bar.visible = active() and editor == null and ctx.picking_play()

## The playbook practiced, read back from disk (it may just have been edited).
func _use_book() -> void:
	var book := {}
	for b in Store.load_books(store_path):
		if b["id"] == book_id and b["side"] == "offense" and b["size"] == _size():
			book = b
	ctx.playbooks.use_book("offense", book)

## Line up a rep: 1st and 10 from the chosen line, nothing carried over but the call (Repeat last's
## too unless `keep_last` is off).
func respot(keep_last := true, keep_call := true) -> void:
	var w = ctx.world
	los = clampf(los, 1.0, ctx.field.length - 1.0)
	var last: Array = w.last_offensive_calls.duplicate()
	var called: String = w.play_name if keep_call else ""   # the play just run, or the one picked since
	ctx.series.start(0, los)   # also calls the built-in default (Mesh), which may not be in the playbook
	w.flags = []
	var plays: Array = ctx.playbooks.plays("offense")
	var i: int = plays.map(func(p): return p["name"]).find(called)
	if not plays.is_empty():
		ctx.do_action(Caller.action_for(plays[maxi(i, 0)], "offense"))   # by name: an edited play's new version
	if keep_last:
		w.last_offensive_calls = last
	line_l.text = line_text()

func move_line(yards: int) -> void:
	los += yards
	respot()

## "OWN 30", "MIDFIELD", "OPP 20".
func line_text() -> String:
	var y := roundi(los)
	var length := roundi(ctx.field.length)
	return "MIDFIELD" if y * 2 == length else ("OWN %d" if y * 2 < length else "OPP %d") % mini(y, length - y)

func open_editor() -> void:
	if editor != null:
		return
	_editor_root = Control.new()
	_editor_root.name = "PracticeEditor"
	_editor_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_editor_root.theme = UITheme.build()
	var dim := ColorRect.new()
	dim.color = Color(UITheme.SPACE, 0.8)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_editor_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_editor_root.add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var col := VBoxContainer.new()
	panel.add_child(col)
	var head := HBoxContainer.new()
	col.add_child(head)
	var title := UITheme.heading("Edit playbook", 26, UITheme.CYAN)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_button(head, "BackToPractice", "BACK TO PRACTICE", close_editor)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(620, 560)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	editor = Editor.new()
	editor.store_path = store_path
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(editor)
	bar.visible = false
	_layer.add_child(_editor_root)
	editor.open_book(book_id, _size(), ctx.world.play_name)   # Default: a new offense playbook copied from it
	get_tree().paused = true

## Back to practice on the same line with the saved playbook. An offense playbook of this size
## left open in the editor becomes the one practiced.
func close_editor() -> void:
	if editor == null:
		return
	var b: Dictionary = editor.book
	if b.get("side") == "offense" and b.get("size") == _size():
		book_id = b["id"]
	_editor_root.queue_free()
	editor = null
	get_tree().paused = false
	_use_book()
	respot(false)   # Repeat last would run the play as it was before the edit

func _input(e: InputEvent) -> void:
	if editor != null and e is InputEventKey and e.pressed and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()   # before Launch's Esc menu, which would unpause the field
		close_editor()
