extends SceneTree

func _initialize() -> void:
	var actions := OpenXRActionMap.new()
	actions.create_default_action_sets()
	var profile := actions.find_interaction_profile("/interaction_profiles/oculus/touch_controller")
	if profile == null or ResourceSaver.save(actions, "res://quest/actions.tres") != OK:
		push_error("Could not generate the Godot OpenXR controller action map")
		quit(1)
		return
	print("RETRO_RENTAL_QUEST_ACTIONS_OK")
	quit()
