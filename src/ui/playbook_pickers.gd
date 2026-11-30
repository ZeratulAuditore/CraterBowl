extends RefCounted
## Pre-match playbook pickers (main menu VS BOTS / ONLINE): "Offense playbook" and "Defense playbook"
## for the selected match size, Default plus your playbooks of that size (src/ui/playbook_store.gd).

const UITheme := preload("res://src/ui/ui_theme.gd")
const Store := preload("res://src/ui/playbook_store.gd")

## "Offense playbook" / "Defense playbook" for a match of `size`: Default plus that size's
## playbooks. A choice writes settings.playbook_pick and calls `save`.
static func build(parent: Node, settings, size: int, save: Callable, path: String = Store.DEFAULT_PATH) -> void:
	var books := Store.load_books(path)
	for side in ["offense", "defense"]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		parent.add_child(h)
		var l := Label.new()
		l.text = "%s playbook" % side.capitalize()
		l.custom_minimum_size.x = 200
		l.add_theme_font_override("font", UITheme.body_font())
		l.add_theme_font_size_override("font_size", 18)
		h.add_child(l)
		var ob := OptionButton.new()
		ob.name = "Playbook_" + side
		ob.custom_minimum_size.x = 260
		ob.add_item("Default")
		var ids := [""]
		for b in Store.books_for(books, side, size):
			ob.add_item(b["name"])
			ids.append(b["id"])
		var key := Store.pick_key(side, size)
		ob.select(maxi(0, ids.find(settings.playbook_pick.get(key, ""))))
		ob.item_selected.connect(func(i):
			settings.playbook_pick[key] = ids[i]
			save.call())
		h.add_child(ob)
