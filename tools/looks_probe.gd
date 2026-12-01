## Probe: what the renderer is and whether per-instance shader uniforms draw (both renderers).
##   xvfb-run ... tools/client_godot.sh -s res://tools/looks_probe.gd -- out=<dir>
extends SceneTree

func _initialize() -> void:
	var out := "user://probe"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
	print("adapter: ", RenderingServer.get_video_adapter_name(), " / ", RenderingServer.get_video_adapter_vendor(), " / ", RenderingServer.get_current_rendering_method())
	var sh := Shader.new()
	sh.code = "shader_type spatial;\ninstance uniform vec4 tint : source_color = vec4(1.0);\nvoid fragment() { ALBEDO = tint.rgb; }\n"
	var m := ShaderMaterial.new()
	m.shader = sh
	var cam := Camera3D.new()
	cam.position = Vector3(0, 0, 6)
	root.add_child(cam)
	var l := DirectionalLight3D.new()
	root.add_child(l)
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = BoxMesh.new()
		mi.material_override = m
		mi.position.x = (i - 1) * 1.6
		root.add_child(mi)
		mi.set_instance_shader_parameter("tint", [Color.RED, Color.GREEN, Color.BLUE][i])
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var w := img.get_width()
	var h := img.get_height()
	print("pixels: ", img.get_pixel(w / 2 - int(w * 0.16), h / 2), " ", img.get_pixel(w / 2, h / 2), " ", img.get_pixel(w / 2 + int(w * 0.16), h / 2))
	DirAccess.make_dir_recursive_absolute(out)
	img.save_png(out.path_join("probe_%s.png" % RenderingServer.get_current_rendering_method()))
	quit(0)
