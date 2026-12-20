extends SceneTree
## CharacterStudio v3.0 · 3D 组装规范 / 适配 / 穿模预警 / 随机配色测试（声明式，不依赖真实 3D 美术包）

const AssemblySpec := preload("res://addons/character_studio/bake3d/assembly_spec.gd")

var _pass := 0
var _fail := 0
var _fails: Array = []


func _initialize() -> void:
	var catalog := {
		"bodies": [
			AssemblySpec.make_part("body_slim", "body", "bodies/slim.glb", {"fit": {"height_cm": 168.0, "shoulder": 0.9, "chest": 0.9, "waist": 0.86, "hip": 0.92, "head_ratio": 0.13, "leg_ratio": 0.49}}),
			AssemblySpec.make_part("body_round", "body", "bodies/round.glb", {"fit": {"height_cm": 162.0, "shoulder": 1.04, "chest": 1.22, "waist": 1.28, "hip": 1.2, "head_ratio": 0.135, "leg_ratio": 0.46}}),
		],
		"hair": [
			AssemblySpec.make_part("hair_short", "hair", "hair/short.glb", {"tags": ["everyday"], "fit": {"volume": 1.0}, "dye_channels": ["primary"]}),
			AssemblySpec.make_part("hair_long", "hair", "hair/long.glb", {"tags": ["everyday"], "fit": {"volume": 1.15, "covers_shoulders": true}, "dye_channels": ["primary"]}),
			AssemblySpec.make_part("hair_bun", "hair", "hair/bun.glb", {"tags": ["scholar"], "fit": {"volume": 0.95}, "dye_channels": ["primary"]}),
		],
		"outfit": [
			AssemblySpec.make_part("outfit_vest", "outfit", "outfit/vest.glb", {"tags": ["everyday"], "fit": {"chest_range": [0.8, 1.18], "waist_range": [0.8, 1.2], "chest_margin": 0.08, "waist_margin": 0.06}}),
			AssemblySpec.make_part("outfit_robe", "outfit", "outfit/robe.glb", {"tags": ["everyday", "scholar"], "fit": {"chest_range": [0.8, 1.3], "waist_range": [0.8, 1.32], "chest_margin": 0.1, "waist_margin": 0.08, "long_hem": true}, "conflicts": ["hair_long"], "dye_channels": ["primary", "secondary"]}),
			AssemblySpec.make_part("outfit_tight", "outfit", "outfit/tight.glb", {"tags": ["everyday"], "fit": {"chest_margin": 0.01, "waist_margin": 0.04, "long_hem": true, "tight_legs": true}}),
		],
		"shoes": [
			AssemblySpec.make_part("shoes_cloth", "shoes", "shoes/cloth.glb", {"tags": ["everyday"], "fit": {"sole_height": 0.02}}),
			AssemblySpec.make_part("shoes_boots", "shoes", "shoes/boots.glb", {"tags": ["everyday", "scholar"], "fit": {"sole_height": 0.05}}),
		],
		"accessory": [
			AssemblySpec.make_part("acc_pin", "accessory", "acc/pin.glb", {"tags": ["everyday", "scholar"], "mount_bone": "Head", "offset": [0.05, 0.02, 0.0], "scale": 0.8, "requires": [], "fit": {}}),
			AssemblySpec.make_part("acc_hat", "accessory", "acc/hat.glb", {"tags": ["everyday"], "mount_bone": "Head", "conflicts": ["hair_bun"], "offset": [0.0, 0.08, 0.0], "fit": {}}),
			AssemblySpec.make_part("acc_bag", "accessory", "acc/bag.glb", {"tags": ["everyday"], "mount_bone": "Spine", "requires": ["outfit_robe"], "offset": [0.0, -0.1, 0.08], "fit": {}}),
		],
	}
	_log("=== A. 清单校验 ===")
	var asm := {
		"character_id": "demo_guard", "palette": {"primary": "#3f6f8f", "secondary": "#e8dcc0", "accent": "#c9a04a"},
		"body": {"id": "body_slim", "file": "bodies/slim.glb", "fit": {"height_cm": 170.0, "shoulder": 0.9, "chest": 0.9, "waist": 0.86, "hip": 0.92, "head_ratio": 0.13, "leg_ratio": 0.49}},
		"parts": {
			"hair": AssemblySpec.make_part("hair_short", "hair", "hair/short.glb", {"mount_bone": "Head", "dye_channels": ["primary"], "fit": {"volume": 1.0}}),
			"outfit": AssemblySpec.make_part("outfit_vest", "outfit", "outfit/vest.glb", {"mount_bone": "Spine", "dye_channels": ["primary", "secondary"], "fit": {"chest_margin": 0.08, "waist_margin": 0.06}}),
			"shoes": AssemblySpec.make_part("shoes_boots", "shoes", "shoes/boots.glb", {"mount_bone": "LowerLeg_L", "fit": {"sole_height": 0.05}}),
		},
	}
	var v := AssemblySpec.validate(asm)
	_check(bool(v.get("ok", false)), "合法 3D 组装清单校验通过", str(v.get("blocks", [])))
	var norm: Dictionary = v["normalized"]
	_check(String(norm["body"]["id"]) == "body_slim" and String((norm["parts"]["outfit"] as Dictionary)["id"]) == "outfit_vest", "归一化保留 body 与各槽部件")
	_check((norm["parts"] as Dictionary).has("accessory") and ((norm["parts"]["accessory"]) as Dictionary).is_empty(), "未选配饰槽保持空对象（不是 null/报错）")
	# body.fit 越界夹紧
	var asm_clamp := asm.duplicate(true)
	asm_clamp["body"]["fit"]["waist"] = 9.0
	asm_clamp["body"]["fit"]["height_cm"] = 10.0
	var vc := AssemblySpec.validate(asm_clamp)
	_check(absf(float(vc["normalized"]["body"]["fit"]["waist"]) - 1.45) < 0.001 and absf(float(vc["normalized"]["body"]["fit"]["height_cm"]) - 120.0) < 0.001, "body.fit 超出范围夹紧到安全区间（waist→1.45, height→120）")
	# 结构错误
	var b1 := asm.duplicate(true); b1["body"]["file"] = "bodies/slim.fbx"
	_check(not bool(AssemblySpec.validate(b1).get("ok", true)), "body 非 GLB 被拒")
	var b2 := asm.duplicate(true); b2.erase("body")
	_check(not bool(AssemblySpec.validate(b2).get("ok", true)), "缺 body 被拒")
	var b3 := asm.duplicate(true); b3["parts"]["outfit"] = AssemblySpec.make_part("o", "hair", "hair/x.glb")
	_check(not bool(AssemblySpec.validate(b3).get("ok", true)), "部件 slot 与槽位不一致被拒")
	var b4 := asm.duplicate(true); (b4["parts"] as Dictionary)["accessory"] = [AssemblySpec.make_part("a", "accessory", "a.glb")]
	_check(not bool(AssemblySpec.validate(b4).get("ok", true)), "槽位填数组（多选一）被拒，提示先用 random_assembly/choose_part")
	var b5 := asm.duplicate(true); (b5["parts"] as Dictionary)["hair"] = AssemblySpec.make_part("hair_short", "hair", "hair/short.glb", {"scale": 5.0})
	_check(not bool(AssemblySpec.validate(b5).get("ok", true)), "部件 scale 超 0.2–3 被拒")
	var b6 := asm.duplicate(true); b6["palette"] = {"primary": "not_a_color"}
	var v6 := AssemblySpec.validate(b6)
	_check(bool(v6.get("ok", false)) and String(v6["normalized"]["palette"]["primary"]) == "#b24a3a" and String(v6["normalized"]["palette"]["accent"]) == "#c9a04a", "坏颜色文本回退默认调色板（primary→#b24a3a）不崩")
	# 严格文件模式
	_check(not bool(AssemblySpec.validate(asm, "res://build/stage_studio/character_studio_v3/no_such_dir", true).get("ok", true)), "strict_files 模式缺模型文件被拒")
	# 写模板
	var td := "res://build/stage_studio/character_studio_v3/v30_assembly_test/template"
	var tw := AssemblySpec.write_assembly_template(td, "tpl_demo")
	_check(bool(tw.get("ok", false)) and FileAccess.file_exists(ProjectSettings.globalize_path(td.path_join("assembly.json"))), "写出 assembly.json 模板")

	_log("=== B. 冲突 / 依赖 / 适配 / 穿模预警 ===")
	var conflict := asm.duplicate(true)
	(conflict["parts"] as Dictionary)["hair"] = AssemblySpec.make_part("hair_long", "hair", "hair/long.glb", {"mount_bone": "Head"})
	(conflict["parts"] as Dictionary)["outfit"] = AssemblySpec.make_part("outfit_robe", "outfit", "outfit/robe.glb", {"conflicts": ["hair_long"], "mount_bone": "Spine"})
	var vcf := AssemblySpec.validate(conflict)
	_check(not bool(vcf.get("ok", true)) and str(vcf.get("blocks", [])).find("冲突") >= 0, "冲突部件（长发+长袍）被拒并点名冲突件")
	var req := asm.duplicate(true)
	(req["parts"] as Dictionary)["accessory"] = AssemblySpec.make_part("acc_bag", "accessory", "acc/bag.glb", {"requires": ["outfit_robe"], "mount_bone": "Spine"})
	var vrq := AssemblySpec.validate(req)
	_check(not bool(vrq.get("ok", true)) and str(vrq.get("blocks", [])).find("依赖") >= 0, "未满足依赖（包 requires 长袍）被拒")
	var req_ok := asm.duplicate(true)
	(req_ok["parts"] as Dictionary)["outfit"] = AssemblySpec.make_part("outfit_robe", "outfit", "outfit/robe.glb", {"mount_bone": "Spine"})
	(req_ok["parts"] as Dictionary)["accessory"] = AssemblySpec.make_part("acc_bag", "accessory", "acc/bag.glb", {"requires": ["outfit_robe"], "mount_bone": "Spine"})
	_check(bool(AssemblySpec.validate(req_ok).get("ok", false)), "依赖满足时（包+长袍）通过")
	# 适配
	var round_body := {"height_cm": 162.0, "shoulder": 1.04, "chest": 1.22, "waist": 1.28, "hip": 1.2}
	var vest_fit := AssemblySpec.fit_compatible(round_body, {"id": "outfit_vest", "fit": {"chest_range": [0.8, 1.18], "waist_range": [0.8, 1.2], "chest_margin": 0.08, "waist_margin": 0.06}})
	_check(not bool(vest_fit.get("ok", true)) and (vest_fit["reasons"] as Array).size() >= 2, "胖体型（chest 1.22/waist 1.28）不适配小码马甲：两条超范围原因", str(vest_fit.get("reasons", [])))
	var robe_fit := AssemblySpec.fit_compatible(round_body, {"id": "outfit_robe", "fit": {"chest_range": [0.8, 1.3], "waist_range": [0.8, 1.32], "chest_margin": 0.1, "waist_margin": 0.08}})
	_check(bool(robe_fit.get("ok", false)), "同一胖体型适配宽松长袍")
	var scale_from := AssemblySpec.fit_compatible({"shoulder": 1.2}, {"id": "hood", "fit": {"scale_from": "shoulder"}})
	_check(absf(float(scale_from.get("fit_scale", 0.0)) - 1.2) < 0.001, "scale_from=shoulder 自动放大肩部挂件至 1.2×")
	# 穿模启发式
	var clip_bad := asm.duplicate(true)
	(clip_bad["parts"] as Dictionary)["outfit"] = AssemblySpec.make_part("outfit_tight", "outfit", "outfit/tight.glb", {"fit": {"chest_margin": -0.02}})
	var vclip := AssemblySpec.validate(clip_bad)
	_check(not bool(vclip.get("ok", true)) and str(vclip.get("blocks", [])).find("margin") >= 0, "负余量衣料直接拦截（必然穿模）")
	var clip_warn := asm.duplicate(true)
	(clip_warn["body"]["fit"] as Dictionary)["chest"] = 1.3
	(clip_warn["parts"] as Dictionary)["outfit"] = AssemblySpec.make_part("outfit_vest", "outfit", "outfit/vest.glb", {"fit": {"chest_margin": 0.01, "waist_margin": 0.06}})
	var vcw := AssemblySpec.validate(clip_warn)
	_check(bool(vcw.get("ok", false)) and str(vcw.get("warnings", [])).find("余量") >= 0, "偏紧余量在超大胸围上给穿模 warning（不误杀）")
	var clip_hair := asm.duplicate(true)
	(clip_hair["parts"] as Dictionary)["hair"] = AssemblySpec.make_part("hair_long", "hair", "hair/long.glb", {"fit": {"volume": 1.8, "covers_shoulders": true}})
	var vch := AssemblySpec.validate(clip_hair)
	_check(bool(vch.get("ok", false)) and str(vch.get("warnings", [])).find("穿") >= 0, "头发体积过大/盖肩给抬臂穿发 warning")
	var clip_outfit := asm.duplicate(true)
	(clip_outfit["parts"] as Dictionary)["outfit"] = AssemblySpec.make_part("outfit_tight", "outfit", "outfit/tight.glb", {"fit": {"chest_margin": 0.08, "waist_margin": 0.08, "long_hem": true, "tight_legs": true}})
	var vco := AssemblySpec.validate(clip_outfit)
	_check(bool(vco.get("ok", false)) and str(vco.get("warnings", [])).find("下摆") >= 0, "长下摆+紧腿裤给步态穿模 warning")

	_log("=== C. 确定性随机组装 / 配色不重烘 / 挂载计划 ===")
	var c1 := AssemblySpec.random_assembly(20261221, catalog, {"allowed_tags": ["everyday"]})
	var c2 := AssemblySpec.random_assembly(20261221, catalog, {"allowed_tags": ["everyday"]})
	_check(JSON.stringify(c1) == JSON.stringify(c2), "同种子 20261221 随机组装完全一致（确定性）")
	var v_r1 := AssemblySpec.validate(c1)
	_check(bool(v_r1.get("ok", false)), "随机组装结果通过校验（无冲突/无依赖缺失/适配通过/无负余量）", str(v_r1.get("blocks", [])))
	_check((c1["parts"] as Dictionary).has("outfit") and ((c1["parts"] as Dictionary)["outfit"] as Dictionary).size() > 0, "随机组装必选 outfit（不裸奔）")
	var diffs := 0
	var prev_sig := ""
	var ids_seen: Dictionary = {}
	for sd in range(1, 51):
		var ra := AssemblySpec.random_assembly(sd, catalog, {"allowed_tags": ["everyday"]})
		var va := AssemblySpec.validate(ra)
		if not bool(va.get("ok", false)):
			diffs = -999
			break
		var sig := "%s/%s/%s/%s/%s" % [String(ra["body"]["id"]), String((ra["parts"]["hair"] as Dictionary).get("id", "")), String((ra["parts"]["outfit"] as Dictionary).get("id", "")), String((ra["parts"]["shoes"] as Dictionary).get("id", "")), String((ra["parts"]["accessory"] as Dictionary).get("id", ""))]
		ids_seen[String(ra["body"]["id"])] = true
		if sig != prev_sig:
			diffs += 1
		prev_sig = sig
	_check(diffs > 5 and diffs != -999, "50 个种子均通过校验且有多种组合（不是固定一套）", "组合数=%d" % diffs)
	_check(ids_seen.size() >= 2, "50 个种子能抽到多个不同底模体型", str(ids_seen.keys()))
	# 限制标签：scholar 只出书生向（长袍/发髻/书生靴）
	var sch := AssemblySpec.random_assembly(77, catalog, {"allowed_tags": ["scholar"]})
	var vs := AssemblySpec.validate(sch)
	_check(bool(vs.get("ok", false)) and String((sch["parts"]["hair"] as Dictionary)["id"]) == "hair_bun" and String((sch["parts"]["outfit"] as Dictionary)["id"]) == "outfit_robe", "allowed_tags=scholar 只抽书生向部件（发髻+长袍）", str(sch["parts"]["hair"].get("id", "")) + "/" + str(sch["parts"]["outfit"].get("id", "")))
	# 排除标签
	var ex := AssemblySpec.random_assembly(88, catalog, {"exclude_tags": ["scholar"]})
	_check(bool(AssemblySpec.validate(ex).get("ok", false)) and String((ex["parts"]["hair"] as Dictionary)["id"]) != "hair_bun", "exclude_tags=scholar 不再出现发髻/书生袍")
	# 配色只改清单不重烘：原清单不被改，新清单 resolved_colors 生效
	var rec := AssemblySpec.clone_with_palette(norm, {"primary": "#8a3b2e", "secondary": "#f0e0c0"})
	_check(String((norm["parts"]["outfit"] as Dictionary).get("resolved_colors", {}).get("primary", "")) == "", "clone_with_palette 不改原清单（无 resolved_colors）")
	_check(String(((rec["parts"]["outfit"] as Dictionary)["resolved_colors"] as Dictionary).get("primary", "")) == "#8a3b2e" and String((rec["palette"] as Dictionary)["primary"]) == "#8a3b2e", "clone_with_palette 生成新清单并解析主色/副色")
	_check(String((rec["parts"]["hair"] as Dictionary).get("file", "")) == String((norm["parts"]["hair"] as Dictionary).get("file", "")) and JSON.stringify(rec["body"]) == JSON.stringify(norm["body"]), "换色不改模型文件/底模，无需重烘")
	# 挂载计划排序与 fit_scale
	var plan_asm := norm.duplicate(true)
	(plan_asm["parts"] as Dictionary)["accessory"] = AssemblySpec.make_part("acc_pin", "accessory", "acc/pin.glb", {"mount_bone": "Head", "offset": [0.05, 0.02, 0.0], "scale": 0.8, "dye_channels": ["accent"], "z_layer": 2})
	(plan_asm["parts"] as Dictionary)["hair"] = AssemblySpec.make_part("hair_short", "hair", "hair/short.glb", {"mount_bone": "Head", "fit": {"volume": 1.0}, "z_layer": 1})
	var plan := AssemblySpec.build_attach_plan(plan_asm)
	var slots_order: Array = []
	for it in plan:
		slots_order.append(String((it as Dictionary)["slot"]))
	_check(plan.size() == 4 and slots_order == ["outfit", "shoes", "hair", "accessory"], "挂载计划按 z_layer 排序（outfit/shoes=0 → hair=1 → accessory=2）", str(slots_order))
	var pin_item: Dictionary = plan[3] as Dictionary
	_check(String(pin_item["mount_bone"]) == "Head" and absf(float(pin_item["scale"]) - 0.8) < 0.001 and String((pin_item["colors"] as Dictionary).get("accent", "")) == "#c9a04a", "配饰挂载计划含骨骼、偏移缩放与染色映射（accent=#c9a04a）", str(pin_item))

	_log("SUMMARY character_studio_v30_assembly_test: PASS=%d FAIL=%d" % [_pass, _fail])
	if _fail > 0:
		_log("FAILED: " + ", ".join(_fails))
	quit(0 if _fail == 0 else 1)


func _log(s: String) -> void:
	print("[v30a] " + s)


func _check(cond: bool, name: String, detail: String = "") -> void:
	if cond:
		_pass += 1
		_log("PASS " + name + (" ; " + detail if detail != "" else ""))
	else:
		_fail += 1
		_fails.append(name)
		_log("FAIL " + name + (" ; " + detail if detail != "" else ""))