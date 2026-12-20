@tool
extends EditorPlugin

## CharacterStudio v2.0 · 国风 2.5D 工坊：Godot 4.8 编辑器插件入口。
## 主屏入口【国风 2.5D 工坊】+ 工具菜单（项目 → 工具 → 国风 2.5D 工坊）。
## 面板自包含，只读写 addons/character_studio 与 build/ 下的构建/导出目录；不改主工程 src/scenes/project.godot。

const PANEL_TITLE := "国风 2.5D 工坊"
const PLUGIN_DIR := "res://addons/character_studio"
var _panel: Control


func _enter_tree() -> void:
	_panel = preload("res://addons/character_studio/workshop_root.gd").new()
	_panel.name = "CharacterStudio"
	_panel.set("plugin_dir", PLUGIN_DIR)
	EditorInterface.get_editor_main_screen().add_child(_panel)
	_panel.hide()
	_make_visible(true)
	add_tool_menu_item(PANEL_TITLE, _toggle_panel)


func _exit_tree() -> void:
	remove_tool_menu_item(PANEL_TITLE)
	if is_instance_valid(_panel):
		_panel.queue_free()
		_panel = null


func _make_visible(visible: bool) -> void:
	if _panel:
		_panel.visible = visible


func _has_main_screen() -> bool:
	return true


func _get_plugin_name() -> String:
	return PANEL_TITLE


func _get_plugin_icon() -> Texture2D:
	return EditorInterface.get_editor_theme().get_icon("Sprite2D", "EditorIcons")


func _toggle_panel() -> void:
	if _panel:
		_panel.visible = not _panel.visible
		_make_visible(_panel.visible)