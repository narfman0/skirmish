## Frame rate of a full table: two gangs deployed on a layout, the camera where a battle
## starts it, nothing else moving. Run by tools/looks_perf.sh on the real GPU (gamescope's
## headless backend), once per renderer:
##   ... -s res://tools/looks_perf.gd -- map=towers budget=800 [look=open|owner]
## Prints one line: renderer, adapter, look, fps (frames over seconds), CPU and GPU frame
## times as Godot measures them, draw calls, objects, primitives, lights.
extends SceneTree

func _initialize() -> void:
	var opt := {"map": "towers", "budget": "800", "seed": "3", "secs": "5"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var main: Main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var p := main.play({"teams": ["mob", "bulwarks"], "budget": int(opt.budget), "seed": int(opt.seed), "layout": opt.map, "scenario": "scrap", "humans": [true, true], "deploy": "auto"})
	for i in 6000:
		if p._my_turn() and not p.playing:
			break
		await process_frame
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 60:
		await process_frame
	var secs := float(opt.secs)
	var t0 := Time.get_ticks_usec()
	var frames := 0
	var cpu := 0.0
	var gpu := 0.0
	while Time.get_ticks_usec() - t0 < secs * 1e6:
		await process_frame
		frames += 1
		cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var el := (Time.get_ticks_usec() - t0) / 1e6
	var models := 0
	for v in p.views.values():
		models += (v as UnitView).figures.size()
	print("PERF %s | %s | look %s | %s %s pts, %d figures | %.1f fps | cpu %.2f ms gpu %.2f ms | draws %d objects %d prims %d | lights %d" % [
		RenderingServer.get_current_rendering_method(), RenderingServer.get_video_adapter_name(), Looks.look_mode,
		opt.map, opt.budget, models, frames / el, cpu / frames, gpu / frames,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), p.table.lamps.size()])
	quit(0)
