## Prints the window, viewport and HUD sizes (a dev aid for layout problems).
extends SceneTree

func _initialize() -> void:
	var main: Main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	for i in 10:
		await process_frame
	print("window ", DisplayServer.window_get_size(), " root.size ", root.size, " visible ", root.get_visible_rect(), " scale ", root.content_scale_factor, " mode ", root.content_scale_mode, " base ", root.content_scale_size)
	print("menu ", (main.screen as Control).size, " ", (main.screen as Control).get_global_rect())
	var p := main.play(Main.config_from_args({"seed": "3"}))
	for i in 10:
		await process_frame
	print("hud ", p.hud.size, " ", p.hud.get_global_rect(), " log ", p.hud.log_panel.get_global_rect(), " vis ", p.hud.log_panel.visible)
	print("cam viewport ", p.cam.camera.get_viewport().size, " focus ", p.cam.global_position)
	print("unproject focus -> ", p.cam.camera.unproject_position(p.cam.global_position + Vector3.UP * 0.3), " canvas xform ", root.get_canvas_transform(), " final ", root.get_final_transform(), " stretch ", root.get_stretch_transform())
	quit()
