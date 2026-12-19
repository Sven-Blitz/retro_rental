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
	assert(picker.visible and picker._screen == "providers" and picker._body.get_child(0).text == "Plex")
	picker._body.get_child(0).pressed.emit()
	assert(plex_requested == 1 and not picker.visible)

	picker.open("abcdef0123456789")
	picker._body.get_child(1).pressed.emit()
	assert(picker._screen == "form" and picker._form_fields.size() == 3)
	assert(picker._form_fields[2].secret and not picker._form_fields[2].context_menu_enabled)
	var pwd: LineEdit = picker._form_fields[2]
	picker._show_keyboard(pwd)
	picker._type_key("A")
	picker._type_key("?")
	picker._type_key("Delete")
	assert(pwd.text == "A")
	picker.go_back()
	assert(pwd.text.is_empty() and picker._screen == "providers")

	for id in ["selectedA", "selectedB", "excluded", "embyOnly"]:
		var mock := CatalogFixture.new()
		picker.add_child(mock)
		picker._profiles[id] = {"adapter": mock, "provider": "emby" if id == "embyOnly" else "jellyfin", "label": id, "libraries": [{"key": id, "title": id}]}
		picker._selected[id] = id != "excluded"
	picker._body.get_child(1).pressed.emit()
	assert(picker._screen == "sources" and picker._provider_ids().size() == 3)
	assert(picker._body.get_child(0).text == "Add Jellyfin server")
	await picker._browse_sources()
	assert(picker._screen == "library" and picker._heading.text.begins_with("Selected Jellyfin"))
	var labels: Array[String] = []
	for child in picker._body.get_children():
		if child is Button:
			labels.append(child.text)
	assert(labels.size() == 2)
	assert(labels[0].contains("selectedA") and labels[1].contains("selectedB"))
	assert(picker._profiles["excluded"]["adapter"].calls.is_empty())
	assert(picker._profiles["embyOnly"]["adapter"].calls.is_empty(), "Selected Emby server must never be queried in Jellyfin mode")
	picker.go_back()
	picker.go_back()
	assert(picker._screen == "providers")
	picker._body.get_child(2).pressed.emit()
	assert(picker._screen == "sources" and picker._provider_ids() == ["embyOnly"])
	assert(picker._body.get_child(0).text == "Add Emby server")
	await picker._browse_sources()
	assert(picker._screen == "library" and picker._heading.text.begins_with("Selected Emby"))
	assert(picker._body.get_child(0).text.contains("embyOnly"))
	assert(picker._profiles["selectedA"]["adapter"].calls.size() == 1, "Emby mode must never query selected Jellyfin servers")
	picker.go_back()
	picker.go_back()
	picker.go_back()
	assert(dismissed == 1 and not picker.visible)
	picker.queue_free()
	print("RETRO_RENTAL_SOURCE_PICKER_OK")
	quit()
