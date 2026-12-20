@tool
extends RefCounted
class_name CsProcessRunner
const CsPaths := preload("res://addons/character_studio/core/paths.gd")
## CharacterStudio v2.2 · 统一子进程执行器（参数数组、退出码、日志、stdout/stderr）
## - run_sync：同步执行（短任务，例如 --version / BoneDry 绑定 1–2 秒）
## - start_async：把 OS.execute 放到 Thread 里跑，主线程轮询；任务队列用它避免长时间卡编辑器
## 如实边界：未实现进程级强杀（Godot OS.execute 不暴露 PID），队列取消语义=当前项结束后停止。

class Handle extends RefCounted:
	var exe := ""
	var args: PackedStringArray
	var output: Array = []
	var exit_code := -1
	var elapsed_ms := 0
	var done := false
	var _thread: Thread = null

	func start(p_exe: String, p_args: PackedStringArray) -> void:
		exe = p_exe
		args = p_args
		_thread = Thread.new()
		_thread.start(_worker)

	func _worker() -> void:
		var t0 := Time.get_ticks_msec()
		var out: Array = []
		var code := OS.execute(exe, args, out, true)
		output = out
		exit_code = code
		elapsed_ms = Time.get_ticks_msec() - t0
		done = true

	func is_done() -> bool:
		return done

	func finish() -> Dictionary:
		if _thread != null:
			_thread.wait_to_finish()
			_thread = null
		var text := ""
		for line in output:
			text += str(line) + "\n"
		return {
			"ok": exit_code == 0,
			"exit_code": exit_code,
			"log": text.strip_edges(),
			"output": text,
			"elapsed_ms": elapsed_ms,
		}


static func run_sync(exe: String, args: Array, opts: Dictionary = {}) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	if exe == "" or not FileAccess.file_exists(CsPaths.abs(exe)):
		return {"ok": false, "exit_code": -1, "log": "可执行文件不存在：%s" % exe, "output": "", "elapsed_ms": 0}
	var ps := PackedStringArray()
	for a in args:
		ps.append(str(a))
	var out: Array = []
	var code := OS.execute(CsPaths.abs(exe), ps, out, true)
	var text := ""
	for line in out:
		text += str(line) + "\n"
	return {"ok": code == 0, "exit_code": code, "log": text.strip_edges(), "output": text, "elapsed_ms": Time.get_ticks_msec() - t0}


static func start_async(exe: String, args: Array) -> Handle:
	var ps := PackedStringArray()
	for a in args:
		ps.append(str(a))
	var h := Handle.new()
	h.start(CsPaths.abs(exe), ps)
	return h