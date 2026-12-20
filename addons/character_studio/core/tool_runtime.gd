@tool
extends RefCounted
class_name CsToolRuntime
## CharacterStudio v2.3 · 外部工具统一适配 / 任务配方（P2 起步，纯整合不重写旧桥）
## 目标：把 Node / Sculta / Hullyeah / BoneDry 的定位、描述、任务入口收拢到一个模块；
##       旧桥（ScultaBridge / RoleRigBridge / CsToolLocator）仍保留为具体实现，面板无需改动。
## 每个工具仍是独立进程，不并入插件；本模块只做白名单调用与参数契约校验。

const CsToolManifest := preload("res://addons/character_studio/core/tool_manifest.gd")
const CsToolLocator := preload("res://addons/character_studio/core/tool_locator.gd")
const CsToolUpdateManager := preload("res://addons/character_studio/core/tool_update_manager.gd")
const ScultaBridge := preload("res://addons/character_studio/sculta/sculta_bridge.gd")
const CsPaths := preload("res://addons/character_studio/core/paths.gd")

const STAGE_LABELS := {
	"node": "运行环境（运行 Sculta CLI）",
	"sculta": "建模内核（脚本 / GLB / PNG）",
	"hullyeah": "网格处理 / 碰撞壳",
	"bonedry": "真骨骼绑定 / 动画样张",
}


static func manifest() -> Dictionary:
	return CsToolManifest.load_manifest()


static func tool_ids() -> Array[String]:
	return CsToolManifest.tool_ids(manifest(), true)


## 统一解析当前可用二进制（优先 current/，再回退 legacy/系统）
static func binary_path(tool_id: String) -> String:
	if tool_id == "node":
		return CsToolLocator.find_node_executable()
	var m := manifest()
	var tools_v: Variant = m.get("tools", {})
	if typeof(tools_v) != TYPE_DICTIONARY:
		return ""
	var tv: Variant = (tools_v as Dictionary).get(tool_id, null)
	if typeof(tv) != TYPE_DICTIONARY:
		return ""
	var u: Dictionary = (tv as Dictionary).get("update", {}) if typeof((tv as Dictionary).get("update", {})) == TYPE_DICTIONARY else {}
	var b_rel := str(u.get("binary_rel", ""))
	if b_rel == "":
		return ""
	var candidates: Array[String] = [str(u.get("install_dir", ""))]
	var lv: Variant = u.get("legacy_dirs", [])
	if typeof(lv) == TYPE_ARRAY:
		for l in lv:
			candidates.append(str(l))
	for c in candidates:
		var abs_p := CsPaths.abs_path(c).path_join(b_rel)
		if FileAccess.file_exists(abs_p):
			return abs_p
	return ""


static func contract(tool_id: String) -> Dictionary:
	var m := manifest()
	var tools_v: Variant = m.get("tools", {})
	var cfg: Dictionary = {}
	if typeof(tools_v) == TYPE_DICTIONARY and typeof((tools_v as Dictionary).get(tool_id, null)) == TYPE_DICTIONARY:
		cfg = (tools_v as Dictionary)[tool_id]
	var u: Dictionary = cfg.get("update", {}) if typeof(cfg.get("update", {})) == TYPE_DICTIONARY else {}
	var bin := binary_path(tool_id)
	return {
		"id": tool_id, "label": str(cfg.get("label", tool_id)), "stage": str(STAGE_LABELS.get(tool_id, "外部工具")),
		"license": str(cfg.get("license", "")), "source": str(cfg.get("source", "")),
		"required_version": str(cfg.get("required_version", "")),
		"update_kind": CsToolManifest.update_kind(cfg), "updateable": CsToolManifest.is_updateable(cfg),
		"update_url": CsToolManifest.update_url(cfg),
		"binary_rel": str(u.get("binary_rel", "")), "archive_type": str(u.get("archive_type", "")),
		"smoke_kind": str(u.get("smoke_kind", "")),
		"binary_path": bin, "exists": bin != "" and FileAccess.file_exists(bin),
	}


static func contracts() -> Array:
	var out: Array = []
	for tid in tool_ids():
		out.append(contract(tid))
	return out


## 任务配方表（给后续“一键任务 / 队列模板”用；不新增魔法步骤，全部映射到现有桥）
static func task_recipes() -> Array:
	return [
		{
			"id": "sculta_eval", "title": "Sculta：脚本 → GLB / PNG", "tools": ["node", "sculta"],
			"adapter": "ScultaBridge.run_sculta_script",
			"params": ["script_text*", "template_id", "out_dir_res", "view", "size", "render"],
		},
		{
			"id": "hullyeah_process", "title": "Hullyeah：网格处理 / 碰撞壳", "tools": ["hullyeah"],
			"adapter": "ScultaBridge.run_hullyeah",
			"params": ["in_glb_res*", "out_base_res*", "pipeline"],
		},
		{
			"id": "bonedry_rig", "title": "BoneDry：真骨骼绑定 / 样张", "tools": ["bonedry"],
			"adapter": "ScultaBridge.run_bonedry_sample",
			"params": ["script_text*", "template_id", "out_dir_res"],
		},
		{
			"id": "smoke_all", "title": "三工具冒烟自检", "tools": ["sculta", "hullyeah", "bonedry"],
			"adapter": "CsToolRuntime.smoke_all", "params": ["work_dir_abs*"],
		},
		{
			"id": "diagnostics", "title": "工具自检 + 更新摘要", "tools": ["node", "sculta", "hullyeah", "bonedry"],
			"adapter": "CsToolRuntime.diagnostics_text", "params": [],
		},
	]


static func diagnostics_text() -> String:
	var mgr := CsToolUpdateManager.new()
	return CsToolLocator.diagnosis_text() + "\n\n" + mgr.summary_text()


static func smoke_all(work_dir_abs: String) -> Dictionary:
	var base_abs := CsPaths.abs_path(work_dir_abs)
	var mgr := CsToolUpdateManager.new()
	var results: Dictionary = {}
	var all_ok := true
	var n := 0
	for tid in ["sculta", "hullyeah", "bonedry"]:
		var bin := binary_path(tid)
		var sm := mgr.smoke_test(tid, bin, base_abs.path_join(tid))
		var ok := bool(sm.get("ok", false))
		results[tid] = {"ok": ok, "exit_code": int(sm.get("exit_code", -1)), "error": str(sm.get("error", ""))}
		all_ok = all_ok and ok
		n += 1
	return {"ok": all_ok, "count": n, "results": results}


## 统一任务入口：成功返回 {ok:true, recipe, result}，参数/工具缺失返回 {ok:false, error}
static func run_recipe(recipe_id: String, params: Dictionary = {}) -> Dictionary:
	var known: Array[String] = []
	for r in task_recipes():
		known.append(str((r as Dictionary).get("id", "")))
	if not known.has(recipe_id):
		return {"ok": false, "recipe": recipe_id, "error": "未知任务配方：%s（可用：%s）" % [recipe_id, ", ".join(known)], "result": {}}
	match recipe_id:
		"diagnostics":
			return {"ok": true, "recipe": recipe_id, "error": "", "result": {"text": diagnostics_text()}}
		"smoke_all":
			var wd := str(params.get("work_dir_abs", "user://cs_tool_smoke"))
			if wd == "":
				return {"ok": false, "recipe": recipe_id, "error": "smoke_all 缺少 work_dir_abs", "result": {}}
			var sr := smoke_all(wd)
			return {"ok": bool(sr.get("ok", false)), "recipe": recipe_id, "error": "" if bool(sr.get("ok", false)) else "有工具冒烟未通过", "result": sr}
		"sculta_eval":
			var script_text := str(params.get("script_text", ""))
			if script_text.strip_edges() == "":
				return {"ok": false, "recipe": recipe_id, "error": "sculta_eval 缺少 script_text", "result": {}}
			var res := ScultaBridge.run_sculta_script(
				script_text, str(params.get("template_id", "box")),
				str(params.get("out_dir_res", ScultaBridge.EXPORT_DIR)),
				str(params.get("view", "iso")), int(params.get("size", 768)), bool(params.get("render", true)))
			return {"ok": bool(res.get("ok", false)), "recipe": recipe_id, "error": "" if bool(res.get("ok", false)) else str(res.get("error", "Sculta 执行失败")), "result": res}
		"hullyeah_process":
			var in_glb := str(params.get("in_glb_res", ""))
			var out_base := str(params.get("out_base_res", ""))
			if in_glb == "" or out_base == "":
				return {"ok": false, "recipe": recipe_id, "error": "hullyeah_process 需要 in_glb_res 与 out_base_res", "result": {}}
			var pipeline := str(params.get("pipeline", ScultaBridge.HULLYEAH_PIPELINE))
			var res2 := ScultaBridge.run_hullyeah(in_glb, out_base, pipeline)
			return {"ok": bool(res2.get("ok", false)), "recipe": recipe_id, "error": "" if bool(res2.get("ok", false)) else str(res2.get("error", "Hullyeah 执行失败")), "result": res2}
		"bonedry_rig":
			var script2 := str(params.get("script_text", ""))
			if script2.strip_edges() == "":
				return {"ok": false, "recipe": recipe_id, "error": "bonedry_rig 缺少 script_text", "result": {}}
			var out_dir := str(params.get("out_dir_res", "res://build/stage_studio/bone_dry"))
			var res3 := ScultaBridge.run_bonedry_sample(script2, str(params.get("template_id", "biped_walk")), out_dir)
			return {"ok": bool(res3.get("ok", false)), "recipe": recipe_id, "error": "" if bool(res3.get("ok", false)) else str(res3.get("error", "BoneDry 执行失败")), "result": res3}
	return {"ok": false, "recipe": recipe_id, "error": "未实现的任务配方", "result": {}}