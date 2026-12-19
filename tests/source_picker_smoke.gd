extends SceneTree

const SourcePicker = preload("res://scripts/media/source_picker.gd")

class CatalogFixture extends Node:
	var calls: Array[String] = []
	func load_items(parent: String, offset: int = 0, _include: String = "Movie,Series", _recursive: bool = true) -> Dictionary:
		calls.append("%s:%d" % [parent, offset])
		return {"ok": true, "items": [{"ratingKey": "identical-id", "title": "Movie " + parent, "type": "movie"}], "received": 1, "total": 1}


var plex_requested := 0
var dismissed := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var picker := SourcePicker.new()
	root.add_child(picker)
	picker.plex_selected.connect(func(): plex_requested += 1)
	picker.closed.connect(func(): dismissed += 1)
	picker.open("abcdef0123456789")
	assert(picker.visible and picker._screen == "sources" and picker._body.get_child(0).text.begins_with("Plex"))
	picker._body.get_child(0).pressed.emit()
	assert(plex_requested == 1 and not picker.visible)

	picker.open("abcdef0123456789")
	picker._show_form("jellyfin")
	assert(picker._screen == "form" and picker._form_fields.size() == 3)
	assert(picker._form_fields[2].secret and not picker._form_fields[2].context_menu_enabled)
	var pwd: LineEdit = picker._form_fields[2]
	picker._show_keyboard(pwd)
	picker._type_key("A")
	picker._type_key("?")
	picker._type_key("Delete")
	assert(pwd.text == "A")
	picker.go_back()
	assert(pwd.text.is_empty() and picker._screen == "sources")

	for id in ["selectedA", "selectedB", "excluded"]:
		var mock := CatalogFixture.new()
		picker.add_child(mock)
		picker._profiles[id] = {"adapter": mock, "provider": "jellyfin", "label": id, "libraries": [{"key": id, "title": id}]}
		picker._selected[id] = id != "excluded"
	await picker._browse_sources()
	assert(picker._screen == "library")
	var labels: Array[String] = []
	for child in picker._body.get_children():
		if child is Button:
			labels.append(child.text)
	assert(labels.size() == 2)
	assert(labels[0].contains("selectedA") and labels[1].contains("selectedB"))
	assert(picker._profiles["excluded"]["adapter"].calls.is_empty())
	picker.go_back()
	picker.go_back()
	assert(dismissed == 1 and not picker.visible)
	picker.queue_free()
	print("RETRO_RENTAL_SOURCE_PICKER_OK")
	quit()
