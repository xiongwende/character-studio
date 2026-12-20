extends Node
## CharacterStudio v2.0 · 独立 1080p 舞台预览性能基准（窗口模式运行）
## godot --path <工程目录> --resolution 640x360 res://addons/character_studio/tests/stage_perf.tscn
## 独立 SubViewport 1920×1080（MSAA 4X + FXAA + Forward+）只渲染 StageWorld；关闭垂直同步后统计 4 秒平均帧率，
## 写入 build/stage_studio/perf_1080p.txt。与面板截图/逻辑测试互不复用数字。

const WorldScript := preload("res://addons/character_studio/stage/stage_world.gd")
const PACKS := preload("res://addons/character_studio/artpack/pack_store.gd")
const PRESETS := ["morning", "dusk", "rain_night"]
const SEED := 20261219
const MEASURE_SECONDS := 4.0

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var vp := SubViewport.new()
	vp.name = "PerfViewport1080p"
	vp.size = Vector2i(1920, 1080)
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var world: Node3D = WorldScript.new()
	world.name = "StageWorld"
	vp.add_child(world)
	for i in range(20):
		await get_tree().process_frame
	var lines: Array[String] = []
	lines.append("CharacterStudio v2.0 · 独立 1920×1080 舞台预览性能基准")
	lines.append("时间：%s" % Time.get_datetime_string_from_system())
	lines.append("引擎：%s" % Engine.get_version_info().get("string", ""))
	lines.append("渲染后端：%s · 设备：%s · 驱动：%s" % [str(ProjectSettings.get_setting("rendering/renderer/rendering_method")), str(RenderingServer.get_video_adapter_name()), str(RenderingServer.get_video_adapter_api_version())])
	lines.append("视口：1920×1080 · MSAA 4X · FXAA · Forward+ · V-Sync 关闭 · 测量 %.1f 秒/预设 · 种子 %d" % [MEASURE_SECONDS, SEED])
	lines.append("说明：只渲染 StageWorld（含体积雾/Glow/SSAO/DOF/灯笼点光/粒子/纸片人）；不含编辑器面板与角色 3D 预览。")
	lines.append("")
	var summary: Array[String] = []
	for preset in PRESETS:
		var stats: Dictionary = world.call("build", preset, SEED)
		for i in range(30):
			await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		var frames := 0
		while float(Time.get_ticks_usec() - t0) / 1000000.0 < MEASURE_SECONDS:
			await get_tree().process_frame
			frames += 1
		var elapsed := float(Time.get_ticks_usec() - t0) / 1000000.0
		var fps := float(frames) / elapsed
		var dc := RenderingServer.viewport_get_render_info(vp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)
		var line := "预设 %s：平均 %.1f FPS · 帧数 %d / %.2f s · 三角面 %d · 网格实例 %d · 节点 %d · 灯笼点光 %d · 绘制调用 %d · 构建 %d ms" % [preset, fps, frames, elapsed, int(stats.get("triangles", 0)), int(stats.get("mesh_instances", 0)), int(stats.get("nodes", 0)), int(stats.get("lantern_lights", 0)), dc, int(stats.get("build_ms", 0))]
		lines.append(line)
		summary.append("%s=%.1f FPS" % [preset, fps])
		print("[stage_perf] " + line)
	lines.append("")
	var ok := true
	for s in summary:
		if float(s.split("=")[1].split(" ")[0]) < 30.0:
			ok = false
	lines.append("")
	lines.append("结论：目标 ≥30 FPS（1080p 预览） → " + ("通过" if ok else "未通过") + "（" + " · ".join(summary) + "）")
	PACKS.write_bytes("res://build/stage_studio/perf_1080p.txt", ("\n".join(lines) + "\n").to_utf8_buffer())
	get_tree().quit(0 if ok else 2)