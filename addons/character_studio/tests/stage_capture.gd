extends Node
## 舞台离线截图/自检脚本（编辑器外运行）：
## godot --path <project> res://addons/character_studio/tests/stage_capture.tscn -- --outdir build/stage_studio/stage_shots --presets morning,dusk,rain_night

const StageWorldScript := preload("res://addons/character_studio/stage/stage_world.gd")

func _arg(args: Array, key: String, fallback: String) -> String:
	for i in range(args.size()):
		if str(args[i]) == key and i + 1 < args.size():
			return str(args[i + 1])
	return fallback

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var outdir := _arg(args, "--outdir", "build/stage_studio/stage_shots")
	var presets := _arg(args, "--presets", "morning,dusk,rain_night").split(",")
	var w := int(_arg(args, "--width", "1920"))
	var h := int(_arg(args, "--height", "1080"))
	var yaw := float(_arg(args, "--yaw", "45"))
	var pitch := float(_arg(args, "--pitch", "35"))
	var ortho := float(_arg(args, "--ortho", "13.6"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + outdir))
	var vp := SubViewport.new()
	vp.size = Vector2i(w, h)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var t0 := Time.get_ticks_msec()
	var world = StageWorldScript.new()
	vp.add_child(world)
	await get_tree().process_frame
	for p in presets:
		var pid := p.strip_edges()
		if pid.is_empty():
			continue
		world.apply_camera(ortho, yaw, pitch)
		var stats: Dictionary = world.build(pid, 20261219)
		if yaw != 45.0 or pitch != 35.0 or ortho != 13.6:
			world.apply_camera(ortho, yaw, pitch)
		for i in range(10):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		var path := outdir.path_join("stage_%s.png" % pid)
		var err := img.save_png(ProjectSettings.globalize_path("res://" + path))
		print("[stage_capture] saved=%s err=%d stats=%s" % [path, err, JSON.stringify(stats)])
	await get_tree().process_frame
	get_tree().quit(0)