extends RefCounted
## CharacterStudio v2.9 · 2D 表情预设：把表情映射到已有脸型参数与表情符号槽，不破坏原设定单。
## 渲染时通过 options.expression 临时套用，不写回 CharacterSpec（除非调用方显式写入）。

const EXPRESSIONS := {
	"neutral": {"label": "平静", "params": {"mouth_corner": 0.0, "mouth_open": 0.0, "eye_open": 0.95, "brow_height": 0.0, "brow_tilt": 0.0, "eye_tilt": 0.0}, "slot": "fx_none"},
	"smile": {"label": "微笑", "params": {"mouth_corner": 0.018, "mouth_open": 0.0, "eye_open": 0.90, "brow_height": 0.006, "brow_tilt": 0.0, "eye_tilt": 2.0}, "slot": "fx_none"},
	"sad": {"label": "难过", "params": {"mouth_corner": -0.018, "mouth_open": 0.02, "eye_open": 0.78, "brow_height": 0.002, "brow_tilt": -8.0, "eye_tilt": -4.0}, "slot": "fx_none"},
	"angry": {"label": "生气", "params": {"mouth_corner": -0.012, "mouth_open": 0.06, "eye_open": 0.88, "brow_height": -0.008, "brow_tilt": -12.0, "eye_tilt": 4.0}, "slot": "fx_anger"},
	"surprised": {"label": "惊讶", "params": {"mouth_corner": 0.0, "mouth_open": 0.14, "eye_open": 1.06, "brow_height": 0.022, "brow_tilt": 2.0, "eye_tilt": 0.0}, "slot": "fx_none"},
	"pain": {"label": "疼痛", "params": {"mouth_corner": -0.022, "mouth_open": 0.08, "eye_open": 0.62, "brow_height": -0.004, "brow_tilt": -10.0, "eye_tilt": -5.0}, "slot": "fx_sweat"},
	"shy": {"label": "害羞", "params": {"mouth_corner": 0.010, "mouth_open": 0.0, "eye_open": 0.86, "brow_height": 0.004, "brow_tilt": -3.0, "eye_tilt": 1.0}, "slot": "fx_blush"},
}


static func expression_ids() -> Array:
	return ["neutral", "smile", "sad", "angry", "surprised", "pain", "shy"]


static func get_expression(id: String) -> Dictionary:
	if not EXPRESSIONS.has(id):
		return {}
	var e: Dictionary = (EXPRESSIONS[id] as Dictionary).duplicate(true)
	e["id"] = id
	return e


static func label(id: String) -> String:
	return String((EXPRESSIONS.get(id, {}) as Dictionary).get("label", id))


static func apply_to_spec_copy(spec: Dictionary, expression_id: String) -> Dictionary:
	## 返回套用表情后的副本；neutral 原样返回。参数仍按默认/硬区间夹紧，不制造怪脸。
	var e := get_expression(expression_id)
	if e.is_empty() or expression_id == "neutral":
		return spec.duplicate(true)
	var ParamSchema := load("res://addons/character_studio/paperdoll/spec/param_schema.gd")
	var out := spec.duplicate(true)
	if not (out.get("params", null) is Dictionary):
		out["params"] = {}
	var guard_on := bool(out.get("guard_default", true))
	var unlocked: Variant = out.get("unlocked", [])
	var pmap: Dictionary = e.get("params", {})
	for pid in pmap.keys():
		var s: Dictionary = ParamSchema.get_spec(String(pid))
		if s.is_empty():
			continue
		var v: float = float(pmap[pid])
		# 表情是人工审过的离散预设，允许用到硬区间以拉开差异（如疼痛眯眼 0.58、惊讶睁大 1.06）；
		# 仍不允许越过硬区间，且不会写回角色参数；随机/滑杆的默认区间约束不受影响。
		v = clampf(v, float(s["hard_min"]), float(s["hard_max"]))
		out["params"][String(pid)] = v
	if not (out.get("slots", null) is Dictionary):
		out["slots"] = {}
	var slot_id := String(e.get("slot", "fx_none"))
	if slot_id != "":
		out["slots"]["expression_fx"] = slot_id
	return out