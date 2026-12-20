extends SceneTree
## CharacterStudio v2.9.1 专项修复回归：多页影子 / 立绘小图层与回退打包 / 角色库真校验 / 组装挂载 / 三渲二透明 / 运行时示例 / 立绘画板。
## 运行：godot --headless --path <project> --script res://addons/character_studio/tests/character_studio_v291_fix_test.gd

const CharacterShadowScript := preload("res://addons/character_studio/character_runtime/character_shadow.gd")
const CharacterRuntimeDemoScript := preload("res://addons/character_studio/character_runtime/character_runtime_demo.gd")
const PortraitSpec := preload("res://addons/character_studio/portrait2d/portrait_spec.gd")
const PortraitComposer := preload("res://addons/character_studio/portrait2d/portrait_composer.gd")
const PortraitPanelScript := preload("res://addons/character_studio/portrait2d/portrait_panel.gd")
const RoleLibrary := preload("res://addons/character_studio/bake3d/role_library.gd")
const AssemblySpec := preload("res://addons/character_studio/bake3d/assembly_spec.gd")
const AssemblyMount := preload("res://addons/character_studio/bake3d/assembly_mount.gd")
const ToonPreset := preload("res://addons/character_studio/bake3d/toon_preset.gd")

const TMP_ROOT := "user://v291_fix_test_tmp"
const EXAMPLE_DIR := "res://addons/character_studio/characters/example_lowpoly"

var passed := 0
var failed := 0
var _fails: Array = []


func _ok(cond: bool, name: String) -> void:
	if cond:
		passed += 1
		print("[v291] PASS ", name)
	else:
		failed += 1
		_fails.append(name)
		print("[v291] FAIL ", name)


func _abs(p: String) -> String:
	return ProjectSettings.globalize_path(p)


func _rmrf(path_abs: String) -> void:
	if not DirAccess.dir_exists_absolute(path_abs):
		return
	var da := DirAccess.open(path_abs)
	if da == null:
		return
	da.list_dir_begin()
	var n := da.get_next()
	while n != "":
		if da.current_is_dir():
			_rmrf(path_abs.path_join(n))
		else:
			DirAccess.remove_absolute(path_abs.path_join(n))
		n = da.get_next()
	da.list_dir_end()
	DirAccess.remove_absolute(path_abs)


func _write_png(path_abs: String, img: Image) -> bool:
	DirAccess.make_dir_recursive_absolute(path_abs.get_base_dir())
	return img.save_png(path_abs) == OK


func _make_solid(w: int, h: int, col: Color) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(col)
	return img


func _init() -> void:
	_rmrf(_abs(TMP_ROOT))
	DirAccess.make_dir_recursive_absolute(_abs(TMP_ROOT))
	_test_shadow_pages()
	_test_portrait_layers()
	_test_portrait_export_fallback()
	_test_role_library()
	_test_assembly_validate_and_mount()
	_test_toon_alpha()
	_test_runtime_demo()
	_test_portrait_panel()
	_rmrf(_abs(TMP_ROOT))
	print("[v291_fix] passed=%d failed=%d" % [passed, failed])
	if failed > 0:
		print("[v291_fix] failed_names=", _fails)
	quit(1 if failed > 0 else 0)


func _test_shadow_pages() -> void:
	var sd := TMP_ROOT.path_join("shadow")
	var p1 := sd.path_join("down.png")
	var p2 := sd.path_join("down_p02.png")
	_write_png(_abs(p1), _make_solid(8, 4, Color(0.2, 0.2, 0.2, 0.5)))
	_write_png(_abs(p2), _make_solid(8, 4, Color(0.9, 0.1, 0.1, 0.5)))
	var meta := {
		"cell": [8, 4], "anchor": [4, 4], "scale": 1.0,
		"shadow": {
			"spec": {"mode": "texture_or_ellipse", "radius_x": 24.0, "radius_y": 7.5},
			"pages": {"down": [
				{"page": 1, "file": _abs(p1), "frame_start": 0, "frame_end": 2, "regions": [[0, 0, 8, 4], [0, 0, 8, 4], [0, 0, 8, 4]]},
				{"page": 2, "file": _abs(p2), "frame_start": 3, "frame_end": 5, "regions": [[0, 0, 8, 4], [0, 0, 8, 4], [0, 0, 8, 4]]},
			]},
		},
	}
	var sh: Node2D = CharacterShadowScript.new()
	sh.call("load_from_export", meta, TMP_ROOT.path_join("shadow"))
	var a: Dictionary = sh.call("active_shadow_page", "down", 1)
	var b: Dictionary = sh.call("active_shadow_page", "down", 4)
	_ok(int(a.get("page", 0)) == 1 and a.get("tex", null) != null, "shadow_page1_has_texture")
	_ok(int(b.get("page", 0)) == 2 and b.get("tex", null) != null, "shadow_page2_has_texture")
	_ok(a.get("tex", null) != b.get("tex", null), "shadow_pages_distinct_textures")
	_ok(int(b.get("local_frame", -1)) == 1, "shadow_page2_local_frame")
	var t1: Texture2D = a.get("tex", null)
	var t2: Texture2D = b.get("tex", null)
	_ok(t1 != null and t2 != null and t1.get_image().get_pixel(0, 0).r < 0.5 and t2.get_image().get_pixel(0, 0).r > 0.5, "shadow_page_texture_content")
	sh.call("set_runtime_state", true, "walk", 4, 6, "down")
	_ok(bool(sh.get("visible")), "shadow_runtime_visible")
	_ok((sh.call("active_shadow_page", "up", 1) as Dictionary).is_empty(), "shadow_unknown_dir_empty")
	sh.free()


func _test_portrait_layers() -> void:
	var d := TMP_ROOT.path_join("portrait_a")
	DirAccess.make_dir_recursive_absolute(_abs(d.path_join("layers")))
	_write_png(_abs(d.path_join("layers/base.png")), _make_solid(64, 64, Color(0.8, 0.8, 0.8, 1.0)))
	_write_png(_abs(d.path_join("layers/eye.png")), _make_solid(8, 8, Color(0.1, 0.1, 0.1, 1.0)))
	var spec := PortraitSpec.default_spec()
	spec["character_id"] = "t_small_layer"
	spec["canvas"] = [64, 64]
	spec["anchor"] = [32, 60]
	var l0 := PortraitSpec.make_layer("base", "layers/base.png", "body", 0, [0, 0], true)
	l0["fit_canvas"] = true
	var l1 := PortraitSpec.make_layer("eye_open_L", "layers/eye.png", "eye_L", 20, [10, 12], false)
	spec["layers"] = [l0, l1]
	var raw := JSON.parse_string(JSON.stringify(spec))
	var v := PortraitSpec.validate(raw, d)
	_ok(bool(v.get("ok", false)), "portrait_spec_validate")
	var comp := PortraitComposer.compose(v["normalized"], d, "neutral", "closed", false)
	_ok(bool(comp.get("ok", false)), "portrait_compose_ok")
	var img: Image = comp["image"]
	_ok(img.get_size() == Vector2i(64, 64), "portrait_canvas_size")
	_ok(img.get_pixel(12, 14).r < 0.3, "portrait_small_layer_drawn_at_offset")
	_ok(img.get_pixel(40, 40).r > 0.7 and img.get_pixel(40, 40).a > 0.9, "portrait_small_layer_not_stretched")
	_ok(img.get_pixel(63, 63).r > 0.7, "portrait_fit_canvas_layer_covers")
	# 缺 fit_canvas 的默认值必须为 false
	var l_default := PortraitSpec.make_layer("mouth_closed", "m.png", "mouth", 1)
	_ok(bool(l_default.get("fit_canvas", true)) == false, "portrait_make_layer_fit_canvas_default_false")


func _test_portrait_export_fallback() -> void:
	var d := TMP_ROOT.path_join("portrait_fb")
	_write_png(_abs(d.path_join("fallback.png")), _make_solid(32, 32, Color(0.3, 0.5, 0.7, 1.0)))
	var spec := PortraitSpec.default_spec()
	spec["character_id"] = "t_fb"
	spec["fallback_image"] = "fallback.png"
	spec["layers"] = [PortraitSpec.make_layer("body", "layers/missing.png", "body", 0, [0, 0], true)]
	var out := TMP_ROOT.path_join("portrait_fb_out")
	var r := PortraitComposer.export_package(spec, d, out, false)
	_ok(bool(r.get("ok", false)), "portrait_export_ok")
	_ok(bool(r.get("preview_ok", false)), "portrait_export_preview_ok")
	_ok(FileAccess.file_exists(_abs(out.path_join("preview.png"))), "portrait_export_preview_file_exists")
	var mf: Dictionary = r.get("manifest", {})
	_ok(bool(mf.get("preview_saved", false)), "portrait_export_manifest_preview_saved")
	_ok(bool(mf.get("used_fallback", false)), "portrait_export_used_fallback")
	_ok(FileAccess.file_exists(_abs(out.path_join("fallback.png"))), "portrait_export_fallback_copied")
	var parsed2: Variant = JSON.parse_string(FileAccess.get_file_as_string(_abs(out.path_join("portrait.json"))))
	_ok(parsed2 is Dictionary and String((parsed2 as Dictionary).get("fallback_image", "")) == "fallback.png", "portrait_export_rewrites_fallback_rel")
	# 严格模式缺回退图应拦截
	var d2 := TMP_ROOT.path_join("portrait_fb_missing")
	var spec2 := PortraitSpec.default_spec()
	spec2["fallback_image"] = "nope.png"
	spec2["layers"] = []
	var r2 := PortraitComposer.export_package(spec2, d2, TMP_ROOT.path_join("portrait_fb_out2"), true)
	_ok(not bool(r2.get("ok", true)) and String(r2.get("error", "")).contains("回退图"), "portrait_export_strict_missing_fallback_blocks")


func _test_role_library() -> void:
	# 1) 示例低模：真实 GLB 解析
	var scan := RoleLibrary.scan(["res://addons/character_studio/characters"], false, true)
	var roles: Dictionary = scan.get("roles", {})
	_ok(roles.has("example_lowpoly"), "role_example_valid_in_scan")
	var ex: Dictionary = roles.get("example_lowpoly", {})
	_ok(float(ex.get("height_m", 0.0)) == 1.8, "role_example_height_m")
	var gi: Dictionary = ex.get("glb_info", {})
	_ok(bool(gi.get("checked", false)) and bool(gi.get("ok", false)), "role_example_glb_checked_ok")
	_ok(int(gi.get("mesh_count", 0)) >= 1 and int(gi.get("tri_count", 0)) > 0, "role_example_glb_mesh_tris")
	_ok(int(gi.get("material_count", 0)) >= 1, "role_example_glb_material")
	_ok(float(gi.get("height", 0.0)) > 1.0 and float(gi.get("height", 0.0)) < 2.5, "role_example_glb_height")
	_ok((scan.get("invalid", []) as Array).is_empty(), "role_example_no_invalid_entries")
	# 2) 骨名映射
	var mapped := RoleLibrary.map_bones(["mixamorig:Hips", "mixamorig1:Spine", "mixamorig:Head", "mixamorig:LeftArm", "Mixamo.RightUpLeg", "unknown_bone"])
	_ok(String(mapped.get("Hips", "")) == "mixamorig:Hips" and String(mapped.get("Spine", "")) == "mixamorig1:Spine", "role_bone_alias_core")
	_ok(String(mapped.get("Head", "")) == "mixamorig:Head" and String(mapped.get("LeftArm", "")) == "mixamorig:LeftArm" and String(mapped.get("RightUpLeg", "")) == "Mixamo.RightUpLeg", "role_bone_alias_limbs")
	_ok(not mapped.has("unknown_bone") and mapped.size() == 5, "role_bone_alias_unknown_skipped")
	# 3) 坏样本目录
	var rr := TMP_ROOT.path_join("role_scan")
	_write_bad_role(rr.path_join("bad_traversal"), {"id": "bad_traversal", "source_file": "../escape.glb", "rig_type": "static"})
	_write_bad_role(rr.path_join("bad_script"), {"id": "bad_script", "source_file": "x.glb", "rig_type": "static", "script": "evil.gd"})
	_write_bad_role(rr.path_join("bad_humanoid"), {"id": "bad_humanoid", "source_file": "model.glb", "rig_type": "humanoid", "actions": {"idle": {"clip": "Idle"}}})
	_write_bad_role(rr.path_join("bad_axis"), {"id": "bad_axis", "source_file": "model.glb", "rig_type": "static", "up_axis": "z"})
	DirAccess.copy_absolute(_abs(EXAMPLE_DIR.path_join("example_lowpoly.glb")), _abs(rr.path_join("bad_humanoid/model.glb")))
	DirAccess.copy_absolute(_abs(EXAMPLE_DIR.path_join("example_lowpoly.glb")), _abs(rr.path_join("bad_axis/model.glb")))
	# 好样本：static + 合法相对路径 + 无材质警告
	_write_bad_role(rr.path_join("good_static"), {"id": "good_static", "source_file": "model.glb", "rig_type": "static", "height_m": 1.6})
	DirAccess.copy_absolute(_abs(EXAMPLE_DIR.path_join("example_lowpoly.glb")), _abs(rr.path_join("good_static/model.glb")))
	var sc2 := RoleLibrary.scan([rr], false, true)
	var rl2: Dictionary = sc2.get("roles", {})
	var inv: Array = sc2.get("invalid", [])
	_ok(rl2.has("good_static"), "role_scan_good_static_ok")
	_ok(inv.size() == 4, "role_scan_four_invalid")
	var inv_map: Dictionary = {}
	for it in inv:
		inv_map[String((it as Dictionary).get("dir", "")).get_file()] = it as Dictionary
	_ok(_blocks_contain(inv_map, "bad_traversal", "相对路径"), "role_bad_traversal_blocked")
	_ok(_blocks_contain(inv_map, "bad_script", "script"), "role_bad_script_blocked")
	_ok(_blocks_contain(inv_map, "bad_humanoid", "未发现骨骼"), "role_bad_humanoid_no_bones_blocked")
	_ok(_blocks_contain(inv_map, "bad_humanoid", "骨骼"), "role_bad_humanoid_missing_bones_blocked")
	_ok(_blocks_contain(inv_map, "bad_axis", "up_axis"), "role_bad_axis_blocked")
	# 4) validate_role 深度校验也拦截
	var fake_role := {"id": "x", "source_abs": _abs(EXAMPLE_DIR.path_join("example_lowpoly.glb")), "rig_type": "humanoid", "actions": {"idle": {"clip": "Idle"}}}
	var vr := RoleLibrary.validate_role(fake_role, true)
	_ok(not bool(vr.get("ok", true)) and (vr.get("blocks", []) as Array).size() >= 2, "role_validate_role_humanoid_blocks")
	# 5) 缺动作 clip 只警告不拦静态回退
	var fake2 := {"id": "x", "source_abs": _abs(EXAMPLE_DIR.path_join("example_lowpoly.glb")), "rig_type": "static", "actions": {"walk": {"clip": "Walk"}}}
	var vr2 := RoleLibrary.validate_role(fake2, true)
	_ok(bool(vr2.get("ok", false)) and not (vr2.get("warnings", []) as Array).is_empty(), "role_validate_missing_clip_warns")


func _write_bad_role(dir_abs: String, meta: Dictionary) -> void:
	DirAccess.make_dir_recursive_absolute(dir_abs)
	var f := FileAccess.open(dir_abs.path_join("character.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta, "  ", true) + "\n")
	f.close()


func _blocks_contain(inv_map: Dictionary, dir_name: String, needle: String) -> bool:
	if not inv_map.has(dir_name):
		return false
	var blk: Array = (inv_map[dir_name] as Dictionary).get("blocks", [])
	for b in blk:
		if String(b).contains(needle):
			return true
	return false


func _test_assembly_validate_and_mount() -> void:
	# 1) fit 夹紧写 warning（不再静默）
	var asm := AssemblySpec.default_assembly("t_asm")
	asm["body"]["file"] = "example_lowpoly.glb"
	asm["body"]["fit"]["height_cm"] = 999.0
	var v := AssemblySpec.validate(asm, _abs(EXAMPLE_DIR), true)
	_ok(bool(v.get("ok", false)), "assembly_validate_base_ok")
	_ok(not (v.get("warnings", []) as Array).is_empty() and _any_contains(v.get("warnings", []), "已夹到"), "assembly_validate_clamp_warns")
	_ok(float((v["normalized"]["body"]["fit"] as Dictionary).get("height_cm", 0.0)) == 220.0, "assembly_validate_clamp_value")
	# 2) fit_range 不兼容 → block；自动缩放 → warning + fit_scale
	var asm2 := AssemblySpec.default_assembly("t_asm2")
	asm2["body"]["file"] = "example_lowpoly.glb"
	asm2["body"]["fit"]["waist"] = 0.7
	asm2["parts"]["outfit"] = AssemblySpec.make_part("coat", "outfit", "example_lowpoly.glb", {"fit": {"waist_range": [0.95, 1.2]}, "dye_channels": ["primary"]})
	var v2 := AssemblySpec.validate(asm2, _abs(EXAMPLE_DIR), true)
	_ok(not bool(v2.get("ok", true)) and _any_contains(v2.get("blocks", []), "适配范围"), "assembly_validate_incompatible_fit_blocks")
	var asm3 := AssemblySpec.default_assembly("t_asm3")
	asm3["body"]["file"] = "example_lowpoly.glb"
	asm3["body"]["fit"]["chest"] = 1.2
	asm3["parts"]["hair"] = AssemblySpec.make_part("wig", "hair", "example_lowpoly.glb", {"fit": {"scale_from": "chest"}, "dye_channels": ["accent"]})
	var v3 := AssemblySpec.validate(asm3, _abs(EXAMPLE_DIR), true)
	_ok(bool(v3.get("ok", false)), "assembly_validate_scalable_fit_ok")
	_ok(absf(float(((v3["normalized"]["parts"]["hair"] as Dictionary).get("fit_scale", 0.0))) - 1.2) < 0.001, "assembly_validate_fit_scale_recorded")
	_ok(_any_contains(v3.get("warnings", []), "自动缩放"), "assembly_validate_fit_scale_warns")
	# 3) AssemblyMount 真实加载/染色/三渲二
	var asm4 := AssemblySpec.default_assembly("t_mount")
	asm4["body"]["file"] = "example_lowpoly.glb"
	asm4["parts"]["hair"] = AssemblySpec.make_part("hair_piece", "hair", "example_lowpoly.glb", {"dye_channels": ["accent"], "scale": 0.5, "offset": [0.0, 1.2, 0.0]})
	asm4["parts"]["outfit"] = AssemblySpec.make_part("missing_piece", "outfit", "nope.glb")
	var v4 := AssemblySpec.validate(asm4, _abs(EXAMPLE_DIR), false)
	var holder := Node3D.new()
	var mr := AssemblyMount.mount_parts(holder, v4["normalized"], _abs(EXAMPLE_DIR), "guofeng_flat", Color(1, 1, 1))
	var mounted: Array = mr.get("mounted", [])
	var skipped: Array = mr.get("skipped", [])
	_ok(mounted.size() == 1 and String((mounted[0] as Dictionary).get("id", "")) == "hair_piece", "mount_parts_mounted_ok")
	_ok(skipped.size() == 1 and String((skipped[0] as Dictionary).get("id", "")) == "missing_piece", "mount_parts_missing_skipped")
	_ok(int(mr.get("colors_applied", 0)) >= 1, "mount_parts_colors_applied")
	_ok(not bool(mr.get("ok", true)) and not (mr.get("warnings", []) as Array).is_empty(), "mount_parts_not_ok_with_warning")
	_ok(holder.get_child_count() == 1, "mount_parts_child_added")
	if holder.get_child_count() == 1:
		var inst: Node = holder.get_child(0)
		_ok(inst is Node3D and absf((inst as Node3D).scale.x - 0.5) < 0.001, "mount_parts_scale_offset_applied")
		var has_shader := _tree_has_shader_mesh(inst)
		_ok(has_shader, "mount_parts_toon_applied")
	holder.free()


func _any_contains(arr: Array, needle: String) -> bool:
	for a in arr:
		if String(a).contains(needle):
			return true
	return false


func _tree_has_shader_mesh(n: Node) -> bool:
	if n is MeshInstance3D:
		var mi: MeshInstance3D = n as MeshInstance3D
		for si in range(mi.mesh.get_surface_count() if mi.mesh != null else 0):
			var m: Material = mi.get_active_material(si)
			if m is ShaderMaterial:
				return true
	for ch in n.get_children():
		if _tree_has_shader_mesh(ch):
			return true
	return false


func _test_toon_alpha() -> void:
	# 透明贴图 → use_alpha=1 且不加反壳描边
	var timg := _make_solid(8, 8, Color(0.9, 0.2, 0.2, 0.4))
	var tex := ImageTexture.create_from_image(timg)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = BoxMesh.new()
	mi.mesh.surface_set_material(0, mat)
	var holder := Node3D.new()
	holder.add_child(mi)
	var r := ToonPreset.apply(holder, "guofeng_flat")
	_ok(bool(r.get("ok", false)) and int(r.get("applied", 0)) == 1, "toon_apply_transparent_ok")
	var sm: ShaderMaterial = mi.get_surface_override_material(0) as ShaderMaterial
	_ok(sm != null and float(sm.get_shader_parameter("use_alpha")) == 1.0, "toon_transparent_sets_use_alpha")
	_ok(sm != null and sm.next_pass == null, "toon_transparent_no_outline_shell")
	_ok(ToonPreset.TOON_SHADER_CODE.contains("ALPHA = texel.a"), "toon_shader_has_alpha")
	# 不透明贴图 → use_alpha=0 且有不透明描边 next_pass
	var oimg := _make_solid(8, 8, Color(0.2, 0.5, 0.8, 1.0))
	var omat := StandardMaterial3D.new()
	omat.albedo_texture = ImageTexture.create_from_image(oimg)
	var mi2 := MeshInstance3D.new()
	mi2.mesh = BoxMesh.new()
	mi2.mesh.surface_set_material(0, omat)
	var holder2 := Node3D.new()
	holder2.add_child(mi2)
	var r2 := ToonPreset.apply(holder2, "guofeng_flat")
	_ok(bool(r2.get("ok", false)), "toon_apply_opaque_ok")
	var sm2: ShaderMaterial = mi2.get_surface_override_material(0) as ShaderMaterial
	_ok(sm2 != null and float(sm2.get_shader_parameter("use_alpha")) == 0.0, "toon_opaque_use_alpha_zero")
	_ok(sm2 != null and sm2.next_pass != null, "toon_opaque_adds_outline_shell")
	holder.free()
	holder2.free()


func _test_runtime_demo() -> void:
	# 用合成的最小导出包验证运行时示例能加载、切动作、带影子
	var dir := TMP_ROOT.path_join("rt_export")
	var meta := {
		"action": "walk", "cell": [16, 24], "anchor": [8, 22], "scale": 1.0, "frames": 2,
		"shadow": {"spec": {"mode": "vector_ellipse", "radius_x": 6.0, "radius_y": 2.0, "opacity": 0.3}, "pages": {}},
	}
	var f := FileAccess.open(_abs(dir.path_join("frames_meta.json")), FileAccess.WRITE)
	if f == null:
		DirAccess.make_dir_recursive_absolute(_abs(dir))
		f = FileAccess.open(_abs(dir.path_join("frames_meta.json")), FileAccess.WRITE)
	f.store_string(JSON.stringify(meta))
	f.close()
	# SpriteFrames .tres 以文本写出，含 walk_down 2 帧占位纹理
	var img := _make_solid(16, 24, Color(0.5, 0.5, 0.5, 1.0))
	img.save_png(_abs(dir.path_join("frame0.png")))
	var sf := SpriteFrames.new()
	if sf.has_animation("default"):
		sf.remove_animation("default")
	sf.add_animation("walk_down")
	var ftex := ImageTexture.create_from_image(img)
	sf.add_frame("walk_down", ftex)
	sf.add_frame("walk_down", ftex)
	ResourceSaver.save(sf, dir.path_join("walk.tres"))
	var meta2: Dictionary = meta.duplicate(true)
	meta2["sprite_frames"] = dir.path_join("walk.tres")
	var f2 := FileAccess.open(_abs(dir.path_join("frames_meta.json")), FileAccess.WRITE)
	f2.store_string(JSON.stringify(meta2))
	f2.close()
	var demo := CharacterRuntimeDemoScript.new()
	demo.set("auto_load", false)
	root.add_child(demo)
	var ok: bool = demo.call("load_exports", [dir])
	_ok(ok, "runtime_demo_load_exports")
	var sp: Node = demo.get("sprite")
	var sh: Node = demo.get("shadow")
	_ok(sp != null and sh != null, "runtime_demo_nodes_created")
	_ok(sp != null and bool(sp.call("has_action", "walk", "down")), "runtime_demo_walk_loaded")
	_ok(sh != null and bool(sh.get("runtime_enabled")), "runtime_demo_shadow_enabled")
	demo.call("play_action", "idle", "down")
	_ok(sp != null and String(sp.get("current_action")) == "walk", "runtime_demo_missing_action_fallback")
	demo.queue_free()


func _test_portrait_panel() -> void:
	var d := TMP_ROOT.path_join("portrait_ui")
	DirAccess.make_dir_recursive_absolute(_abs(d.path_join("layers")))
	_write_png(_abs(d.path_join("layers/body.png")), _make_solid(40, 60, Color(0.7, 0.6, 0.5, 1.0)))
	_write_png(_abs(d.path_join("layers/eye_open.png")), _make_solid(4, 4, Color(0.1, 0.1, 0.1, 1.0)))
	_write_png(_abs(d.path_join("layers/eye_closed.png")), _make_solid(4, 4, Color(0.3, 0.1, 0.1, 1.0)))
	var spec := PortraitSpec.default_spec()
	spec["enabled"] = true
	spec["character_id"] = "t_ui"
	spec["canvas"] = [40, 60]
	spec["anchor"] = [20, 55]
	spec["layers"] = [
		PortraitSpec.make_layer("body", "layers/body.png", "body", 0, [0, 0], true),
		PortraitSpec.make_layer("eye_open_L", "layers/eye_open.png", "eye_L", 10, [10, 20], true),
		PortraitSpec.make_layer("eye_closed_L", "layers/eye_closed.png", "eye_L", 11, [10, 20], false),
	]
	spec["expressions"] = {"neutral": {"show": ["eye_open_L"], "hide": ["eye_closed_L"]}}
	spec["visemes"] = {"closed": []}
	spec["blink"] = {"closed": ["eye_open_L"], "show": ["eye_closed_L"]}
	PortraitSpec.save_dir(spec, d)
	var panel: Window = PortraitPanelScript.new()
	panel.set("auto_load", false)
	root.add_child(panel)
	panel.call("_build_ui")
	var ok: bool = panel.call("load_package", d)
	_ok(ok, "portrait_panel_load_package")
	_ok(panel.get("_preview") != null and (panel.get("_preview") as TextureRect).texture != null, "portrait_panel_preview_texture")
	var ex_opt: OptionButton = panel.get("_expr_opt")
	_ok(ex_opt != null and ex_opt.item_count >= 1, "portrait_panel_expr_options")
	var pv: TextureRect = panel.get("_preview")
	var t_open: Texture2D = pv.texture
	panel.set("current_blink", true)
	panel.call("refresh_preview")
	var t_closed: Texture2D = pv.texture
	_ok(t_open != null and t_closed != null, "portrait_panel_blink_refresh")
	var comp: Dictionary = panel.call("export_layered_package", TMP_ROOT.path_join("portrait_ui_out"))
	_ok(bool(comp.get("ok", false)) and FileAccess.file_exists(_abs(TMP_ROOT.path_join("portrait_ui_out/preview.png"))), "portrait_panel_export_ok")
	root.remove_child(panel)
	panel.free()