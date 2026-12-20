extends SceneTree
## 插件脚本编译自检（headless 可跑）：
## godot --headless --path <project> --script res://addons/character_studio/tests/compile_check.gd
## 逐个 load 所有 @tool 脚本，报告编译失败项；退出码 0=全部可编译。

const SCRIPTS: Array[String] = [
	"res://addons/character_studio/plugin.gd",
	"res://addons/character_studio/workshop_root.gd",
	"res://addons/character_studio/ui/cs_ui_kit.gd",
	"res://addons/character_studio/studio_panel.gd",
	"res://addons/character_studio/role3d/role_mesh_bridge.gd",
	"res://addons/character_studio/role3d/role_preview.gd",
	"res://addons/character_studio/rig3d/role_rig_bridge.gd",
	"res://addons/character_studio/core/ctex_writer.gd",
	"res://addons/character_studio/core/paths.gd",
	"res://addons/character_studio/core/result.gd",
	"res://addons/character_studio/core/manifest_io.gd",
	"res://addons/character_studio/core/process_runner.gd",
	"res://addons/character_studio/core/tool_locator.gd",
	"res://addons/character_studio/core/tool_manifest.gd",
	"res://addons/character_studio/core/tool_update_manager.gd",
	"res://addons/character_studio/core/tool_update_net.gd",
	"res://addons/character_studio/core/tool_update_dialog.gd",
	"res://addons/character_studio/core/tool_runtime.gd",
	"res://addons/character_studio/core/character_summary.gd",
	"res://addons/character_studio/core/model_history.gd",
	"res://addons/character_studio/core/job_queue.gd",
	"res://addons/character_studio/stage/module_library.gd",
	"res://addons/character_studio/stage/stage_materials.gd",
	"res://addons/character_studio/stage/stage_lighting.gd",
	"res://addons/character_studio/stage/stage_world.gd",
	"res://addons/character_studio/stage/preset_store.gd",
	"res://addons/character_studio/stage/stage_panel.gd",
	"res://addons/character_studio/artpack/asset_validate.gd",
	"res://addons/character_studio/artpack/prompt_store.gd",
	"res://addons/character_studio/artpack/prompt_workbench.gd",
	"res://addons/character_studio/artpack/pack_store.gd",
	"res://addons/character_studio/artpack/library_store.gd",
	"res://addons/character_studio/artpack/tile_preview.gd",
	"res://addons/character_studio/artpack/artpack_panel.gd",
	"res://addons/character_studio/sculta/sculta_bridge.gd",
	"res://addons/character_studio/vector3d/vector_template.gd",
	"res://addons/character_studio/vector3d/vector_check.gd",
	"res://addons/character_studio/vector3d/view_exporter.gd",
	"res://addons/character_studio/vector3d/vector_store.gd",
	"res://addons/character_studio/vector3d/vector_model_view.gd",
	"res://addons/character_studio/vector3d/vector_panel.gd",
	"res://addons/character_studio/sculta/sculta_panel.gd",
	"res://addons/character_studio/bake3d/sprite_baker.gd",
	"res://addons/character_studio/ai/ai_settings.gd",
	"res://addons/character_studio/ai/ai_provider_mock.gd",
	"res://addons/character_studio/ai/ai_provider_openai_image.gd",
	"res://addons/character_studio/ai/ai_bridge.gd",
	"res://addons/character_studio/ai/ai_backfill.gd",
	"res://addons/character_studio/ai/ai_panel.gd",
	# 随机人物工坊 R1（paperdoll）
	"res://addons/character_studio/paperdoll/library/library_data.gd",
	"res://addons/character_studio/paperdoll/spec/param_schema.gd",
	"res://addons/character_studio/paperdoll/parts/part_library.gd",
	"res://addons/character_studio/paperdoll/parts/compat_rules.gd",
	"res://addons/character_studio/paperdoll/spec/character_spec.gd",
	"res://addons/character_studio/paperdoll/formula/body_formula.gd",
	"res://addons/character_studio/paperdoll/formula/leg_formula.gd",
	"res://addons/character_studio/paperdoll/formula/face_formula.gd",
	"res://addons/character_studio/paperdoll/formula/garment_formula.gd",
	"res://addons/character_studio/paperdoll/formula/palette_formula.gd",
	"res://addons/character_studio/paperdoll/formula/guard.gd",
	"res://addons/character_studio/paperdoll/spec/character_factory.gd",
	"res://addons/character_studio/paperdoll/render/vector_canvas.gd",
	"res://addons/character_studio/paperdoll/render/character_renderer.gd",
	"res://addons/character_studio/paperdoll/ui/paperdoll_preview.gd",
	"res://addons/character_studio/paperdoll/ui/paperdoll_panel.gd",
	# 随机人物工坊 R2（脸型母版库、7 套动作姿态库、四向动画帧导出器）
	"res://addons/character_studio/paperdoll/formula/face_shapes.gd",
	"res://addons/character_studio/paperdoll/motion/pose_library.gd",
	"res://addons/character_studio/paperdoll/motion/animation_exporter.gd",
	# v2.9 统一底座（影子、风格、表情）
	"res://addons/character_studio/paperdoll/shadow/shadow_spec.gd",
	"res://addons/character_studio/paperdoll/shadow/shadow_renderer.gd",
	"res://addons/character_studio/paperdoll/style/style_preset.gd",
	"res://addons/character_studio/paperdoll/expression/expression_library.gd",
	# v2.9 3D 外部角色库与三渲二
	"res://addons/character_studio/bake3d/role_library.gd",
	"res://addons/character_studio/bake3d/toon_preset.gd",
	"res://addons/character_studio/bake3d/assembly_spec.gd",
	"res://addons/character_studio/bake3d/assembly_mount.gd",
	# v3.0 运行时组件
	"res://addons/character_studio/character_runtime/character_sprite.gd",
	"res://addons/character_studio/character_runtime/character_shadow.gd",
	"res://addons/character_studio/character_runtime/character_runtime_demo.gd",
	# v3.1 2D 立绘分层
	"res://addons/character_studio/portrait2d/portrait_spec.gd",
	"res://addons/character_studio/portrait2d/portrait_composer.gd",
	"res://addons/character_studio/portrait2d/portrait_panel.gd",
]

func _init() -> void:
	var failed := 0
	for p in SCRIPTS:
		if not ResourceLoader.exists(p):
			print("[compile_check] MISSING ", p)
			failed += 1
			continue
		var res: Resource = load(p)
		if res == null or not (res is GDScript) or not (res as GDScript).can_instantiate():
			print("[compile_check] FAILED ", p)
			failed += 1
		else:
			print("[compile_check] OK ", p)
	print("[compile_check] total=%d failed=%d" % [SCRIPTS.size(), failed])
	quit(1 if failed > 0 else 0)