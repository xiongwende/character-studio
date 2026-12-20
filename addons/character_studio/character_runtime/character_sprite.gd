extends Node2D
## CharacterStudio v3.0 · 可直接放进游戏的轻量角色播放组件（CharacterSprite）
## 节点结构：CharacterSprite(Node2D) └─ AnimatedSprite2D
## 读取 AnimationExporter 导出的 frames_meta.json + SpriteFrames(.tres)，提供 play(action,direction,restart)、
## set_direction、set_speed_scale、set_shadow_enabled；缺动作发 action_missing 并显式回退 idle。

signal character_animation_finished(action: String, direction: String)
signal character_frame_changed(frame_index: int, action: String, direction: String)
signal action_missing(action_id: String, direction: String)

const RUNTIME_VERSION := "1.0.0"

var meta: Dictionary = {}
var current_action := "idle"
var current_direction := "down"
var speed_scale_factor := 1.0
var shadow_enabled := true
var export_dir := ""
var last_error := ""
var _sprite: AnimatedSprite2D = null
var _shadow_node: Node = null
var _fallback_action := "idle"
var _last_frame := -1
var _last_anim := ""
var _available_actions: Array = []
var _available_directions: Array = []
var _ready_connected := false


func _init() -> void:
	_sprite = AnimatedSprite2D.new()
	_sprite.name = "AnimatedSprite2D"
	_sprite.centered = false
	add_child(_sprite)


func _ready() -> void:
	_ensure_signals()


func _ensure_signals() -> void:
	if _sprite != null and not _sprite.animation_finished.is_connected(_on_anim_finished):
		_sprite.animation_finished.connect(_on_anim_finished)
	if _sprite != null and not _sprite.frame_changed.is_connected(_on_frame_changed):
		_sprite.frame_changed.connect(_on_frame_changed)


func get_sprite() -> AnimatedSprite2D:
	return _sprite


func load_from_export(dir_res: String) -> bool:
	## 从单个动作导出目录加载 frames_meta.json 和 SpriteFrames；成功返回 true。
	return load_action_exports([dir_res])


func load_action_exports(dirs: Array) -> bool:
	## 从多个动作导出目录合并动画（例如 CharacterStudio 根/animation/walk + /stand + ...）。
	## 支持 res:// / user:// / 绝对路径（运行期外部导出包）；失败返回 false 且 last_error 给出原因。
	_ensure_signals()
	last_error = ""
	if dirs.is_empty():
		last_error = "没有提供动作导出目录"
		return false
	var merged := SpriteFrames.new()
	# 空 SpriteFrames 默认带 default 动画；合并时清掉
	if merged.has_animation("default"):
		merged.remove_animation("default")
	var first_meta: Dictionary = {}
	var first_dir := String(dirs[0])
	var added := 0
	for di in dirs:
		var dir_res := String(di)
		var meta_abs := dir_res.path_join("frames_meta.json")
		if not FileAccess.file_exists(meta_abs):
			last_error = "找不到 frames_meta.json：%s" % meta_abs
			return false
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(meta_abs))
		if not (parsed is Dictionary):
			last_error = "frames_meta.json 不是合法 JSON 对象：%s" % meta_abs
			return false
		var m: Dictionary = parsed as Dictionary
		var sf: SpriteFrames = null
		var sf_path := String(m.get("sprite_frames", ""))
		if sf_path != "" and ResourceLoader.exists(sf_path):
			sf = ResourceLoader.load(sf_path, "", ResourceLoader.CACHE_MODE_IGNORE) as SpriteFrames
		if sf == null:
			var aid0 := String(m.get("action", ""))
			var alt := dir_res.path_join("%s.tres" % aid0) if aid0 != "" else ""
			if alt != "" and ResourceLoader.exists(alt):
				sf = ResourceLoader.load(alt, "", ResourceLoader.CACHE_MODE_IGNORE) as SpriteFrames
		if sf == null:
			last_error = "无法加载 SpriteFrames：%s" % sf_path
			return false
		for an_v in sf.get_animation_names():
			var an := String(an_v)
			if an == "default":
				continue
			if not merged.has_animation(an):
				merged.add_animation(an)
			merged.set_animation_speed(an, sf.get_animation_speed(an))
			merged.set_animation_loop(an, sf.get_animation_loop(an))
			for fi in range(sf.get_frame_count(an)):
				var tex := sf.get_frame_texture(an, fi)
				if tex != null:
					merged.add_frame(an, tex, sf.get_frame_duration(an, fi))
			added += 1
		if first_meta.is_empty():
			first_meta = m
		if export_dir == "" or dir_res == first_dir:
			export_dir = dir_res
	if added == 0:
		last_error = "动作导出目录里没有可用动画"
		return false
	meta = first_meta
	_sprite.sprite_frames = merged
	_sprite.centered = false
	var anchor := _meta_num_arr("anchor", [96, 270])
	# 脚底锚点对齐到父节点原点（与导出的 preview.tscn 一致）
	_sprite.position = Vector2(-float(anchor[0]), -float(anchor[1]))
	if meta.get("shadow", {}) is Dictionary:
		shadow_enabled = bool((meta["shadow"] as Dictionary).get("enabled", shadow_enabled))
	_available_actions.clear()
	_available_directions.clear()
	for nm in merged.get_animation_names():
		var an2 := String(nm)
		var cut := an2.rfind("_")
		if cut > 0:
			var aid2 := an2.substr(0, cut)
			var did := an2.substr(cut + 1)
			if not (aid2 in _available_actions):
				_available_actions.append(aid2)
			if not (did in _available_directions):
				_available_directions.append(did)
	if not _available_directions.is_empty() and not (current_direction in _available_directions):
		current_direction = String(_available_directions[0])
	if "idle" in _available_actions:
		_fallback_action = "idle"
	elif "stand" in _available_actions:
		_fallback_action = "stand"
	elif not _available_actions.is_empty():
		_fallback_action = String(_available_actions[0])
	return true


func available_actions() -> Array:
	return _available_actions.duplicate()


func available_directions() -> Array:
	return _available_directions.duplicate()


func has_action(action_id: String, direction: String = "") -> bool:
	var d := direction if direction != "" else current_direction
	return _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation("%s_%s" % [action_id, d])


func play(action: String = "idle", direction: String = "", restart: bool = false) -> bool:
	## 统一播放入口。缺动作时发 action_missing 并显式回退 idle，不静默假播。
	if _sprite == null or _sprite.sprite_frames == null:
		last_error = "尚未加载 SpriteFrames"
		return false
	if direction != "":
		current_direction = direction
	var sf: SpriteFrames = _sprite.sprite_frames
	var want := "%s_%s" % [action, current_direction]
	var use_action := action
	if not sf.has_animation(want):
		action_missing.emit(action, current_direction)
		use_action = _fallback_action
		want = "%s_%s" % [use_action, current_direction]
		if not sf.has_animation(want):
			last_error = "缺少动作 %s（方向 %s），且没有可回退的 idle" % [action, current_direction]
			return false
	current_action = use_action
	var was_playing := _sprite.is_playing()
	if restart or _sprite.animation != want or not was_playing:
		_sprite.animation = want
		_sprite.frame = 0
		_sprite.speed_scale = speed_scale_factor
		_sprite.play(want)
	else:
		_sprite.speed_scale = speed_scale_factor
	_sync_shadow()
	return true


func stop() -> void:
	if _sprite != null:
		_sprite.stop()


func is_playing() -> bool:
	return _sprite != null and _sprite.is_playing()


func set_direction(direction: String) -> bool:
	if direction == current_direction:
		return true
	var was_playing := is_playing()
	current_direction = direction
	var want := "%s_%s" % [current_action, current_direction]
	if _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation(want):
		_sprite.animation = want
		if was_playing:
			_sprite.play(want)
		_sync_shadow()
		return true
	action_missing.emit(current_action, direction)
	return false


func set_speed_scale(scale_factor: float) -> void:
	speed_scale_factor = clampf(scale_factor, 0.05, 8.0)
	if _sprite != null:
		_sprite.speed_scale = speed_scale_factor


func set_shadow_enabled(on: bool) -> void:
	shadow_enabled = on
	_sync_shadow()


func attach_shadow(shadow_node: Node) -> void:
	_shadow_node = shadow_node
	_sync_shadow()


func current_frame_index() -> int:
	return int(_sprite.frame) if _sprite != null else 0


func current_frames() -> int:
	if _sprite != null and _sprite.sprite_frames != null and _sprite.animation != StringName("") and _sprite.sprite_frames.has_animation(_sprite.animation):
		return _sprite.sprite_frames.get_frame_count(_sprite.animation)
	return int(meta.get("frames", 6))


func world_meta() -> Dictionary:
	return meta.get("world_meta", {}) if meta.get("world_meta", {}) is Dictionary else {}


func _sync_shadow() -> void:
	if _shadow_node != null and _shadow_node.has_method("set_runtime_state"):
		_shadow_node.call("set_runtime_state", shadow_enabled, current_action, current_frame_index(), current_frames(), current_direction)


func _on_frame_changed() -> void:
	var fi := current_frame_index()
	var an := String(_sprite.animation) if _sprite != null else ""
	if fi != _last_frame or an != _last_anim:
		_last_frame = fi
		_last_anim = an
		character_frame_changed.emit(fi, current_action, current_direction)
		_sync_shadow()


func _on_anim_finished() -> void:
	character_animation_finished.emit(current_action, current_direction)


func _meta_num_arr(key: String, fallback: Array) -> Array:
	var v: Variant = meta.get(key, fallback)
	if v is Array and (v as Array).size() >= 2:
		return [float((v as Array)[0]), float((v as Array)[1])]
	return fallback.duplicate()