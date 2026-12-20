@tool
extends RefCounted
class_name CsPaths
## CharacterStudio v2.9.1 · 单一路径源（core/paths.gd）
## 规范：运行中间文件在 build/stage_studio/{import,rig,sprite_bake,sculta,history,jobs,tmp,vector3d}；
##       用户导出统一在 build/stage_studio/exports/{stage,sculta,artpack,prompts,vector3d}；
##       发布包统一在 dist/releases/；旧测试保留自声明常量以兼容旧断言。

const ADDON_ROOT := "res://addons/character_studio"
const BUILD_ROOT := "res://build/stage_studio"
const IMPORT_ROOT := "res://build/stage_studio/import"
const EXPORTS_ROOT := "res://build/stage_studio/exports"
const EXPORTS_STAGE_DIR := "res://build/stage_studio/exports/stage"
const EXPORTS_SCULTA_DIR := "res://build/stage_studio/exports/sculta"
const EXPORTS_ART_PACK_DIR := "res://build/stage_studio/exports/artpack"
const EXPORTS_PROMPT_DIR := "res://build/stage_studio/exports/prompts"
const EXPORTS_VECTOR3D_DIR := "res://build/stage_studio/exports/vector3d"
const PAPERDOLL_ROOT := "res://build/stage_studio/paperdoll"
const PAPERDOLL_EXPORTS_DIR := "res://build/stage_studio/exports/paperdoll"
const PAPERDOLL_TEST_DIR := "res://build/stage_studio/paperdoll_test"
const VECTOR3D_ROOT := "res://build/stage_studio/vector3d"
const SPRITE_BAKE_DIR := "res://build/stage_studio/sprite_bake"
const GODOT_BAKE_ASSET_ROOT := "res://assets/art/character_studio_bake"
const RIG_SOURCE_DIR := "res://build/stage_studio/import/rig_source"
const RIG_DIR := "res://build/stage_studio/rig"
const JOBS_DIR := "res://build/stage_studio/jobs"
const MODEL_HISTORY_DIR := "res://build/stage_studio/model_history"
const BAKE_HISTORY_DIR := "res://build/stage_studio/bake_history"
const TMP_DIR := "res://build/stage_studio/tmp"
const SCULTA_EXPORT_DIR := "res://build/stage_studio/exports/sculta"
const STAGE_MODELS_DIR := "res://assets/art/stage/models"
const STAGE_MANIFEST := "res://assets/art/stage/manifest.json"
const ARTPACK_LIBRARY_INDEX := "res://build/stage_studio/artpack/library.json"
const ARTPACK_LIBRARY_PACKS := "res://build/stage_studio/artpack/library/packs"
const ARTPACK_CURRENT_DIR := "res://build/stage_studio/artpack/current_pack"
const MODULE_PRESET := "res://addons/character_studio/stage/presets/modules_default.json"
const PLUGIN_CFG := "res://addons/character_studio/plugin.cfg"
const NOTICES := "res://addons/character_studio/THIRD_PARTY_NOTICES.md"


static func abs(res_path: String) -> String:
	if res_path.begins_with("res://") or res_path.begins_with("user://"):
		return ProjectSettings.globalize_path(res_path)
	return res_path


static func ensure_dir(res_dir: String) -> String:
	var a := abs_path(res_dir)
	DirAccess.make_dir_recursive_absolute(a)
	return a


## 内部别名：避免在本脚本内 abs() 与全局数学函数 abs() 同名冲突（GDScript 里本类静态方法会遮蔽内建 abs）
static func abs_path(res_path: String) -> String:
	if res_path.begins_with("res://") or res_path.begins_with("user://"):
		return ProjectSettings.globalize_path(res_path)
	return res_path


static func role_bake_dir(role_id: String) -> String:
	return SPRITE_BAKE_DIR.path_join(role_id)


static func paperdoll_export_dir(role_name: String) -> String:
	return PAPERDOLL_EXPORTS_DIR.path_join(role_name)


static func role_godot_asset_dir(role_id: String) -> String:
	return GODOT_BAKE_ASSET_ROOT.path_join(role_id)


static func role_rig_dir(role_id: String) -> String:
	return RIG_DIR.path_join(role_id)


static func rig_source_glb(role_id: String) -> String:
	return RIG_SOURCE_DIR.path_join("%s.glb" % role_id)


static func rigged_glb(role_id: String) -> String:
	return role_rig_dir(role_id).path_join("%s_rigged.godot.glb" % role_id)


static func stage_model(model_name: String) -> String:
	return STAGE_MODELS_DIR.path_join("%s.glb" % model_name)


static func job_report_path() -> String:
	return JOBS_DIR.path_join("jobs_%s.json" % Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace(" ", "_"))


## 读 plugin.cfg 的 version（版本单一源）
static func plugin_version() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(PLUGIN_CFG) == OK:
		return str(cfg.get_value("plugin", "version", "0.0.0"))
	return "0.0.0"


## 读 plugin.cfg 的 name
static func plugin_name() -> String:
	var cfg := ConfigFile.new()
	if cfg.load(PLUGIN_CFG) == OK:
		return str(cfg.get_value("plugin", "name", "CharacterStudio"))
	return "CharacterStudio"
