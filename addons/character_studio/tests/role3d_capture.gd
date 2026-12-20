extends Node
## 角色 3D 预览离线截图/自检：
## godot --path <project> res://addons/character_studio/tests/role3d_capture.tscn -- --outdir build/mesh3d/shots --roles ahe,res_gu

const RolePreview := preload("res://addons/character_studio/role3d/role_preview.gd")

func _arg(args: Array, key: String, fallback: String) -> String:
	for i in range(args.size()):
		if str(args[i]) == key and i + 1 < args.size():
			return str(args[i + 1])
	return fallback

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var outdir := _arg(args, "--outdir", "build/mesh3d/shots")
	var roles := _arg(args, "--roles", "ahe,res_gu").split(",")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + outdir))
	var vp = RolePreview.new()
	vp.size = Vector2i(720, 900)
	add_child(vp)
	await get_tree().process_frame
	var jobs := [
		["studio", "paper", 0.0],
		["dusk", "grey", 28.0],
		["rain", "dark", -24.0],
	]
	for r in roles:
		var rid := r.strip_edges()
		if rid.is_empty():
			continue
		for j in jobs:
			vp.set_lighting(j[0])
			vp.set_background(j[1])
			vp.set_yaw(j[2])
			vp.set_zoom(1.0)
			var info: Dictionary = vp.load_role(rid)
			for i in range(8):
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img: Image = vp.get_texture().get_image()
			var path := outdir.path_join("role_%s_%s_%s.png" % [rid, j[0], j[1]])
			var err := img.save_png(ProjectSettings.globalize_path("res://" + path))
			print("[role3d_capture] saved=%s err=%d info=%s status=%s" % [path, err, JSON.stringify(info), vp.status_text()])
	await get_tree().process_frame
	get_tree().quit(0)