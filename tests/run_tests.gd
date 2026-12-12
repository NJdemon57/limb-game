extends SceneTree
## Headless test runner: godot --headless --script res://tests/run_tests.gd [filter]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var filter := ""
	for a in OS.get_cmdline_user_args():
		filter = a
	var logger = load("res://tests/error_logger.gd").new()
	OS.add_logger(logger)
	var failed := 0
	var passed := 0
	var files: Array[String] = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd":
			files.append(f)
	files.sort()
	for f in files:
		var script: GDScript = load("res://tests/" + f)
		if script == null or not script.can_instantiate():
			print("FAIL %s (script failed to load)" % f)
			failed += 1
			continue
		for m in script.get_script_method_list():
			var name: String = m.name
			if not name.begins_with("test_"):
				continue
			if filter != "" and not (f + "::" + name).contains(filter):
				continue
			var t: TestCase = script.new()
			t.tree = self
			await t.call(name)
			t.cleanup()
			await physics_frame
			for e in logger.take():
				t.failures.append("engine error: " + e)
			if t.failures.is_empty():
				passed += 1
				print("PASS %s::%s" % [f, name])
			else:
				failed += 1
				print("FAIL %s::%s\n    %s" % [f, name, "\n    ".join(t.failures)])
	if failed == 0:
		print("%d passed\nALL TESTS PASSED" % passed)
		quit(0)
	else:
		print("%d passed\n%d FAILED" % [passed, failed])
		quit(1)
