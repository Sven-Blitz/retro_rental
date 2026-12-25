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

	assert(is_equal_approx(Stage.eye_lift(3.15) + 3.15, 6.30), "Eye height should roughly double")
	assert(is_equal_approx(Stage.eye_lift(3.9) + 3.9, Stage.MAX_SPAWN_EYE_Y), "Tall players need ceiling clearance")
	assert(is_equal_approx(Stage.eye_lift(0.0), 6.4), "A local tracking origin still needs a usable eye level")
	assert(is_equal_approx(Stage.view_yaw(Vector3.LEFT, 0.0), PI * 0.5), "Walking must follow the headset yaw")
	assert(is_equal_approx(Stage.view_yaw(Vector3.UP, 0.5), 0.5), "Looking straight up should not disrupt walking heading")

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
	var book := {"ratingKey": "quest-book", "title": "Quest Book", "type": "album", "_library_type":"audiobook"}
	store.show_catalog([{"title": "BOOKS ON TAPE", "items": [book], "kind":"audiobook"}])
	var book_slot: Vector3 = store._case_position(0, 0)
	var book_ray := Basis(Vector3.UP, float(store.bays[0]["yaw"])).z
	assert(store.ray_target(book_slot + book_ray * 2.0, -book_ray).get("item", {}) == book, "Controller must target the square audiobook cases")
	store.queue_free()
	_check_direct_entry(movie)
	print("RETRO_RENTAL_QUEST_SMOKE_OK")
	quit()


func _check_direct_entry(movie: Dictionary) -> void:
	# Exercise the same scene/script and shared store UI; inject only the pose and
	# catalog, which normally require a headset and a linked Plex account.
	var stage := SimulatedStage.new()
	root.add_child(stage)
	assert(stage.app.quest_direct_store and stage.panel.visible)
	stage.head.position = Vector3(0.22, 3.15, 0.08)
	stage._sync_view(true)
	assert(not stage.immersive and stage.panel.visible, "Setup and loading should stay on the panel")
	stage.app.beta_libraries = [{"key":"1", "title":"Movies", "type":"movie"}, {"key":"2", "title":"Books", "type":"artist"}]
	stage.app.library_modes = {"1":"movie", "2":"audiobook"}
	stage.app._render_library_selection()
	assert(stage.app.plex_actions.visible and stage.app.library_submit.visible and not stage.app.library_submit.disabled)
	assert(stage.app.library_rows.size() == 2 and stage.app.library_rows[0].get_node(stage.app.library_rows[0].focus_neighbor_right) == stage.app.library_submit)
	stage._sync_view(true)
	assert(stage.panel.visible and not stage.immersive, "Library selection stays on the Quest panel")
	stage.app.plex_panel.hide()
	stage.app._clear_plex_list()
	var shared_store: Node3D = stage.app.full_store
	shared_store.show_catalog([{"title": "Test", "items": [movie]}])
	stage.app._open_store_overview()
	assert(not stage.app.store_overview.visible and shared_store.interaction_enabled, "Quest must skip the welcome step")
	stage._sync_view(false)
	assert(not stage.immersive, "Do not switch views while the runtime is not visible")
	stage._sync_view(true)
	assert(stage.immersive and not stage.panel.visible, "Ready store should enter VR without a button")
	assert(is_equal_approx(stage.head.global_position.y, 6.3), "The standing height was not raised")
	var pivot: Vector3 = stage.head.global_position
	stage._snap_turn(30.0)
	assert(pivot.is_equal_approx(stage.head.global_position), "Snap turning must not move the player's head")
	var snap_yaw: float = stage.origin.rotation.y
	stage.head.rotation.y += 0.3
	stage._move_in_store(0.0)
	assert(is_equal_approx(shared_store.camera.rotation.y, Stage.view_yaw(-stage.head.global_basis.z, 0.0)))
	assert(is_equal_approx(stage.origin.rotation.y, snap_yaw), "Head tracking must not write back to the rig")
	stage._draw_pointer(2.0, true)
	assert(stage.beam.visible and stage.dot.visible and stage.pointer_ink.albedo_color == Stage.POINTER_HIT)
	assert(stage.dot.global_position.is_equal_approx(stage.right.to_global(Vector3(0, 0, -1.965))))
	stage._draw_pointer(1.1, false)
	assert(stage.beam.visible and not stage.dot.visible and stage.pointer_ink.albedo_color == Stage.POINTER_IDLE)
	shared_store.pause_room()
	stage._sync_view(true)
	assert(not stage.immersive and stage.panel.visible, "Details need the shared app panel")
	shared_store.resume_room()
	stage._sync_view(true)
	assert(stage.immersive and is_equal_approx(stage.origin.rotation.y, snap_yaw), "Closing details must return to walking without resetting the view")
	stage.queue_free()


class SimulatedStage extends "res://quest/launch.gd":
	func _ready() -> void:
		_build_stage(false)
		set_process(false)
