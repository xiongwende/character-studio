@tool
extends RefCounted
class_name CsAiBackfill
## CharacterStudio v2.5 · T5 B2 回填层
## 把 AI 调用层返回的结果转成提示词工作台的结果记录（带来源链），供确认后入结果图册 / 写入资源槽。
## 不直接写磁盘：数据写入统一走 ArtPackPanel 的 programmatic_add_ai_result / programmatic_write_result_to_slot。

const Workbench := preload("res://addons/character_studio/artpack/prompt_workbench.gd")
const Prompts := preload("res://addons/character_studio/artpack/prompt_store.gd")


static func make_note(result: Dictionary, extra_note: String = "") -> String:
	var tag := "AI 模拟" if bool(result.get("simulated", false)) else "AI 生成"
	var prov := str(result.get("provider", ""))
	var model := str(result.get("model", ""))
	var txt := "[%s] %s/%s" % [tag, prov, model]
	if str(result.get("task_id", "")) != "":
		txt += " · 任务 %s" % str(result["task_id"])
	if extra_note.strip_edges() != "":
		txt += " · " + extra_note.strip_edges()
	return txt


static func result_to_record(card: Dictionary, vals: Dictionary, result: Dictionary, extra_note: String = "", target_slot: String = "") -> Dictionary:
	var image_path := str(result.get("image_path", "")).strip_edges()
	var slot := target_slot.strip_edges()
	if slot == "":
		slot = str(card.get("slot", "")).strip_edges()
	var rec: Dictionary = Workbench.make_result(card, vals, image_path, make_note(result, extra_note), slot)
	rec["ai_generated"] = true
	rec["ai_task_id"] = str(result.get("task_id", ""))
	rec["ai_provider"] = str(result.get("provider", ""))
	rec["ai_model"] = str(result.get("model", ""))
	rec["ai_task_type"] = str(result.get("task_type", ""))
	rec["ai_simulated"] = bool(result.get("simulated", false))
	rec["ai_created_at"] = str(result.get("created", ""))
	rec["ai_prompt_positive_en"] = str(result.get("prompt", rec.get("prompt_positive_en", "")))
	rec["ai_prompt_negative_en"] = str(result.get("negative_prompt", rec.get("prompt_negative_en", "")))
	rec["ai_elapsed_ms"] = int(result.get("elapsed_ms", 0))
	rec["source_chain"] = chain_text(rec)
	return rec


static func chain_text(rec: Dictionary) -> String:
	var tag := "AI 模拟" if bool(rec.get("ai_simulated", false)) else "AI 生成"
	var base := "来源：%s（%s / %s，任务 %s） → 配方卡《%s》（%s） → 结果图 %s → 资源槽 %s" % [
		tag, str(rec.get("ai_provider", "")), str(rec.get("ai_model", "")), str(rec.get("ai_task_id", "")),
		str(rec.get("card_title", "")), str(rec.get("card_id", "")), str(rec.get("image_path", "")),
		str(rec.get("target_slot", "")) if str(rec.get("target_slot", "")) != "" else "（未指定）",
	]
	if bool(rec.get("slot_written", false)):
		base += "（已写入 %s，槽内文件 %s）" % [str(rec.get("slot_written_at", "")), str(rec.get("slot_path", ""))]
	return base


## 拼装文本 → OpenAI 风格的 positive / negative（给通用生成或外部模型使用）
static func split_full_prompt(full_text: String) -> Dictionary:
	var t := full_text
	var pos := t
	var neg := ""
	var markers := ["\n\nNegative prompt:", "\n\n负向提示词：", "\n\n负向约束："]
	for mk in markers:
		var idx := t.find(mk)
		if idx >= 0:
			pos = t.substr(0, idx)
			neg = t.substr(idx + mk.length())
			break
	return {"positive": pos.strip_edges(), "negative": neg.strip_edges()}


static func placeholder_ai_record(result: Dictionary, extra_note: String = "") -> Dictionary:
	return {
		"ai_generated": true,
		"ai_task_id": str(result.get("task_id", "")),
		"ai_provider": str(result.get("provider", "")),
		"ai_model": str(result.get("model", "")),
		"ai_simulated": bool(result.get("simulated", false)),
		"note": make_note(result, extra_note),
	}