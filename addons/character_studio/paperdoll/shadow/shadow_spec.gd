extends RefCounted
## CharacterStudio v2.9 · 影子规格解析（ShadowSpec）
## 影子独立于角色身体：默认软椭圆贴地影，可覆写动作、单独导出，不在角色图里烘死。

const CharacterSpec := preload("res://addons/character_studio/paperdoll/spec/character_spec.gd")
const MODES: Array[String] = ["vector_ellipse", "runtime_decal", "baked_layer", "none"]


static func resolve(spec: Dictionary, action_id: String = "", frame: int = 0, frame_count: int = 6) -> Dictionary:
	var raw: Variant = spec.get("shadow", {})
	var base := CharacterSpec.default_shadow()
	if raw is Dictionary:
		for k in (raw as Dictionary).keys():
			base[String(k)] = CharacterSpec.deep_copy((raw as Dictionary)[k])
	if not bool(base.get("enabled", true)) or String(base.get("mode", "vector_ellipse")) == "none":
		return {"enabled": false, "mode": "none"}
	if action_id != "":
		var pa: Variant = base.get("per_action", {})
		if pa is Dictionary and (pa as Dictionary).get(action_id) is Dictionary:
			for k2 in ((pa as Dictionary)[action_id] as Dictionary).keys():
				base[String(k2)] = CharacterSpec.deep_copy(((pa as Dictionary)[action_id] as Dictionary)[k2])
		# 动作语义默认修正：拄拐/受伤略收窄，背负重物略宽，行走有轻微呼吸式收缩
		var rx: float = float(base.get("radius_x", 24.0))
		var ry: float = float(base.get("radius_y", 7.5))
		var op: float = float(base.get("opacity", 0.30))
		var ph := TAU * float(frame) / float(maxi(frame_count, 1))
		match action_id:
			"carry":
				rx *= 1.08
			"injured_walk", "injured_hold":
				rx *= 0.94
				op *= 0.94
			"cane":
				rx *= 0.90
			"walk", "injured_walk", "carry", "cane":
				rx *= 1.0 + 0.035 * cos(2.0 * ph)
				ry *= 1.0 + 0.025 * cos(2.0 * ph)
				op *= 0.94 + 0.06 * cos(2.0 * ph)
			"raise":
				op *= 1.03
		base["radius_x"] = rx
		base["radius_y"] = ry
		base["opacity"] = op
	base["enabled"] = true
	return base


static func is_valid_mode(mode: String) -> bool:
	return mode in MODES