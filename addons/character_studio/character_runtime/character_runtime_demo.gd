extends Node2D
## CharacterStudio v3.0 · 运行时接入示例（CharacterRuntimeDemo）
## 把 AnimationExporter 导出的动作目录直接挂到场景里即可走路预览：
##   var demo := preload("res://addons/character_studio/character_runtime/character_runtime_demo.gd").new()
##   add_child(demo)
##   demo.load_exports(["res://.../animation/idle", "res://.../animation/walk", ...])
## 也支持在检查器里填 export_dirs / export_root 后直接运行本场景（方向键或 WASD 移动，Shift 小跑，空格待机）。
## 只读取导出包，不依赖编辑器、不联网；影子组件默认开启，可关。

const CharacterSpriteScript := preload("res://addons/character_studio/character_runtime/character_sprite.gd")
const CharacterShadowScript := preload("res://addons/character_studio/character_runtime/character_shadow.gd")

@export var export_root := ""
@export var export_dirs: Array[String] = []
@export var auto_load := true
@export var shadow_enabled := true
@export var move_speed := 120.0
@export var keyboard_control := true

var sprite: Node2D = null
var shadow: Node2D = null
var last_error := ""
var _default_action := "idle"


func _ready() -> void:
	_ensure_nodes()
	if auto_load:
		var dirs := _resolve_dirs()
		if not dirs.is_empty():
			load_exports(dirs)


func _ensure_nodes() -> void:
	if sprite == null:
		sprite = CharacterSpriteScript.new()
		sprite.name = "CharacterSprite"
		add_child(sprite)
	if shadow == null:
		shadow = CharacterShadowScript.new()
		shadow.name = "CharacterShadow"
		add_child(shadow)
		move_child(shadow, 0)
	if sprite.has_method("attach_shadow"):
		sprite.call("attach_shadow", shadow)


func _resolve_dirs() -> Array:
	var out: Array = []
	if not export_dirs.is_empty():
		for d in export_dirs:
			if String(d) != "":
				out.append(String(d))
		return out
	if export_root != "":
		var root := export_root
		var abs_root := ProjectSettings.globalize_path(root) if (root.begins_with("res://") or root.begins_with("user://")) else root
		var da := DirAccess.open(abs_root)
		if da != null:
			for sub in da.get_directories():
				var cand := root.path_join(sub)
				var meta_p := ProjectSettings.globalize_path(cand.path_join("frames_meta.json")) if (cand.begins_with("res://") or cand.begins_with("user://")) else cand.path_join("frames_meta.json")
				if FileAccess.file_exists(meta_p):
					out.append(cand)
	return out


func load_exports(dirs: Array) -> bool:
	## 载入一个或多个动作导出目录（可为 res:// / user:// / 绝对路径），成功返回 true。
	_ensure_nodes()
	last_error = ""
	if dirs.is_empty():
		last_error = "没有导出目录"
		return false
	var ok := bool(sprite.call("load_action_exports", dirs))
	if not ok:
		last_error = String(sprite.get("last_error"))
		return false
	var meta: Dictionary = sprite.get("meta") if sprite.get("meta") is Dictionary else {}
	# 影子跟随第一个动作目录的 frames_meta.json（各动作影子规格一致）
	var first_dir := String(dirs[0])
	var first_meta := first_dir.path_join("frames_meta.json")
	if FileAccess.file_exists(first_meta):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(first_meta))
		if parsed is Dictionary:
			shadow.call("load_from_export", parsed, first_dir)
	sprite.call("set_shadow_enabled", shadow_enabled)
	var acts: Array = sprite.call("available_actions")
	if "idle" in acts:
		_default_action = "idle"
	elif "stand" in acts:
		_default_action = "stand"
	elif not acts.is_empty():
		_default_action = String(acts[0])
	var dirs_meta: Array = sprite.call("available_directions")
	var start_dir := "down" if "down" in dirs_meta else (String(dirs_meta[0]) if not dirs_meta.is_empty() else "down")
	sprite.call("play", _default_action, start_dir, true)
	if String(meta.get("action", "")) != "" and String(meta["action"]) in acts:
		_default_action = String(meta["action"])
	return true


func set_shadow_enabled(on: bool) -> void:
	shadow_enabled = on
	_ensure_nodes()
	sprite.call("set_shadow_enabled", on)


func play_action(action: String, direction: String = "") -> bool:
	_ensure_nodes()
	return bool(sprite.call("play", action, direction, false))


func _process(delta: float) -> void:
	if not keyboard_control or sprite == null:
		return
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S):
		dir.y += 1.0
	var acts: Array = sprite.call("available_actions")
	if dir == Vector2.ZERO:
		if "idle" in acts or "stand" in acts:
			sprite.call("play", _default_action, "", false)
		return
	var facing := "down"
	if absf(dir.x) >= absf(dir.y):
		facing = "right" if dir.x > 0.0 else "left"
	else:
		facing = "down" if dir.y > 0.0 else "up"
	var moving := "run" if (Input.is_key_pressed(KEY_SHIFT) and "run" in acts) else ("walk" if "walk" in acts else _default_action)
	sprite.call("play", moving, facing, false)
	position += dir.normalized() * move_speed * (1.8 if moving == "run" else 1.0) * delta