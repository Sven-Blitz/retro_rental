extends SceneTree

const Stage := preload("res://quest/launch.gd")
const FullStore := preload("res://scripts/full_store.gd")

func _initialize() -> void:
	call_deferred("_check")

func _check() -> void:
	var centered := Stage.panel_hit(Transform3D.IDENTITY, Vector3(0, 0, 2), Vector3.FORWARD)
	assert(centered.get("pixel") == Vector2(640, 360), "Controller misses center of the shared app")
	var angled := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(5, 2, -3))
	var world := angled * Vector3(0.7, 0.39375, 3.0)
	var hit := Stage.panel_hit(angled, world, -angled.basis.z)
	assert(Vector2(hit.get("pixel", Vector2.ZERO)).is_equal_approx(Vector2(960, 180)), "Rotated panel coordinates are incorrect")
	assert(Stage.panel_hit(Transform3D.IDENTITY, Vector3(0, 0, -2), Vector3.BACK).is_empty(), "Do not click the panel through the back")
	assert(Stage.panel_hit(Transform3D.IDENTITY, Vector3(4, 0, 2), Vector3.FORWARD).is_empty(), "Do not click outside app bounds")

	var store = FullStore.new()
	root.add_child(store)
	var movie := {"ratingKey": "quest-test", "title": "Quest Test", "type": "movie"}
	store.show_catalog([{"title": "Test", "items": [movie]}])
	var slot: Vector3 = store._case_position(0, 0)
	var outward := Basis(Vector3.UP, float(store.bays[0]["yaw"])).z
	var picked: Dictionary = store.ray_target(slot + outward * 2.0, -outward)
	assert(picked.get("item", {}).get("ratingKey") == "quest-test", "Controller ray must use the shared store's title metadata")
	var emitted: Array = []
	store.inspect_requested.connect(func(item: Dictionary): emitted.append(item))
	store.select_ray(slot + outward * 2.0, -outward)
	assert(emitted == [movie], "Controller selection did not use the shared detail signal")
	print("RETRO_RENTAL_QUEST_SMOKE_OK")
	quit()
