extends RefCounted
## Custom playbooks on disk (user://playbooks.cfg, one ConfigFile section per playbook) and the
## player's pick per side and match size (Settings.playbook_pick: "offense7" -> playbook id,
## missing or "" = the default playbook). Everything read back goes through Playbook.sanitize_book.

const Playbook := preload("res://src/sim/playbook.gd")
const DEFAULT_PATH := "user://playbooks.cfg"

static func load_books(path: String = DEFAULT_PATH) -> Array:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return []
	var out := []
	for section in cf.get_sections():
		var b := Playbook.sanitize_book(cf.get_value(section, "book", {}))
		if not b.is_empty():
			out.append(b)
	return out

static func save_books(books: Array, path: String = DEFAULT_PATH) -> bool:
	var cf := ConfigFile.new()
	for b in books:
		cf.set_value(b["id"], "book", b)
	return cf.save(path) == OK

static func pick_key(side: String, size: int) -> String:
	return "%s%d" % [side, size]

## The playbook picked for `side` at `size`, or {} for the default one.
static func picked(books: Array, picks: Dictionary, side: String, size: int) -> Dictionary:
	var id = picks.get(pick_key(side, size), "")
	for b in books:
		if b["id"] == id and b["side"] == side and b["size"] == size:
			return b
	return {}

static func books_for(books: Array, side: String, size: int) -> Array:
	return books.filter(func(b): return b["side"] == side and b["size"] == size)

static func new_id(books: Array) -> String:
	var n := books.size() + 1
	while books.any(func(b): return b["id"] == "pb%d" % n):
		n += 1
	return "pb%d" % n
