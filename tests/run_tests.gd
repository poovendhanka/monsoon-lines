extends SceneTree
## Zero-dependency headless GDScript test runner for Monsoon Lines.
##
## Usage:
##   godot --headless --path /home/antigravity/monsoon_lines -s tests/run_tests.gd
##   godot --headless --path /home/antigravity/monsoon_lines -s tests/run_tests.gd -- --dir=tests/unit
##   godot --headless --path /home/antigravity/monsoon_lines -s tests/run_tests.gd -gdir=res://tests/unit
##   godot --headless --path /home/antigravity/monsoon_lines -s tests/run_tests.gd -- --filter=test_flow


class TestContext:
	extends RefCounted
	var current_test: String = ""
	var assertions: int = 0
	var failures: Array[String] = []

	func assert_true(cond: bool, msg: String = "expected true") -> void:
		assertions += 1
		if not cond:
			failures.append("[%s] %s" % [current_test, msg])

	func assert_false(cond: bool, msg: String = "expected false") -> void:
		assertions += 1
		if cond:
			failures.append("[%s] %s" % [current_test, msg])

	func assert_eq(actual: Variant, expected: Variant, msg: String = "") -> void:
		assertions += 1
		if actual != expected:
			var detail: String = "expected %s, got %s" % [str(expected), str(actual)]
			if msg != "":
				detail = "%s (%s)" % [msg, detail]
			failures.append("[%s] %s" % [current_test, detail])

	func assert_ne(actual: Variant, not_expected: Variant, msg: String = "") -> void:
		assertions += 1
		if actual == not_expected:
			var detail: String = "did not expect %s" % str(not_expected)
			if msg != "":
				detail = "%s (%s)" % [msg, detail]
			failures.append("[%s] %s" % [current_test, detail])

	func assert_gt(actual: float, threshold: float, msg: String = "") -> void:
		assertions += 1
		if not (actual > threshold):
			var detail: String = "expected %s > %s" % [str(actual), str(threshold)]
			if msg != "":
				detail = "%s (%s)" % [msg, detail]
			failures.append("[%s] %s" % [current_test, detail])

	func assert_lte(actual: float, threshold: float, msg: String = "") -> void:
		assertions += 1
		if not (actual <= threshold):
			var detail: String = "expected %s <= %s" % [str(actual), str(threshold)]
			if msg != "":
				detail = "%s (%s)" % [msg, detail]
			failures.append("[%s] %s" % [current_test, detail])


func _init() -> void:
	var args: PackedStringArray = OS.get_cmdline_args()
	args.append_array(OS.get_cmdline_user_args())

	var target_dir: String = "res://tests/unit"
	var filter_str: String = ""
	var found_dir_flag: bool = false
	for arg: String in args:
		if arg.begins_with("-gdir=") or arg.begins_with("--dir="):
			var eq_idx: int = arg.find("=")
			target_dir = _normalize_res_path(arg.substr(eq_idx + 1))
			found_dir_flag = true
		elif arg.begins_with("--filter=") or arg.begins_with("-gfilter="):
			var eq_idx: int = arg.find("=")
			filter_str = arg.substr(eq_idx + 1)

	var test_files: Array[String] = []
	if found_dir_flag:
		_collect_test_files(target_dir, test_files)
	else:
		_collect_test_files("res://tests", test_files)
	test_files.sort()

	if test_files.is_empty():
		printerr("No test_*.gd files found under %s" % target_dir)
		quit(1)
		return

	var total_tests: int = 0
	var passed_tests: int = 0
	var failed_tests: int = 0
	var total_assertions: int = 0
	var start_us: int = Time.get_ticks_usec()

	for path: String in test_files:
		if filter_str != "" and not path.contains(filter_str):
			continue
		var script_res: Variant = load(path)
		if not (script_res is GDScript):
			printerr("FAIL load %s" % path)
			failed_tests += 1
			continue
		var gd: GDScript = script_res
		var inst: Variant = gd.new()
		if inst == null:
			printerr("FAIL instantiate %s" % path)
			failed_tests += 1
			continue

		var methods: Array[Dictionary] = inst.get_method_list()
		var test_methods: Array[Dictionary] = []
		for m: Dictionary in methods:
			var m_name: String = str(m.get("name", ""))
			if m_name.begins_with("test_"):
				test_methods.append(m)
		test_methods.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return str(a["name"]) < str(b["name"])
		)

		for m: Dictionary in test_methods:
			var m_name: String = str(m["name"])
			if filter_str != "" and not path.contains(filter_str) and not m_name.contains(filter_str):
				continue
			var ctx := TestContext.new()
			ctx.current_test = "%s::%s" % [path.get_file(), m_name]
			var arg_list: Array = m.get("args", [])
			total_tests += 1
			if arg_list.size() == 1:
				inst.call(m_name, ctx)
			else:
				var ret: Variant = inst.call(m_name)
				ctx.assertions += 1
				if ret is bool and not ret:
					ctx.failures.append("[%s] returned false" % ctx.current_test)
				elif ret is String and ret != "":
					ctx.failures.append("[%s] %s" % [ctx.current_test, ret])
			total_assertions += ctx.assertions
			if ctx.failures.is_empty():
				passed_tests += 1
				print("PASS  %s (%d asserts)" % [ctx.current_test, ctx.assertions])
			else:
				failed_tests += 1
				print("FAIL  %s" % ctx.current_test)
				for f: String in ctx.failures:
					print("      -> %s" % f)

	var elapsed_ms: float = float(Time.get_ticks_usec() - start_us) / 1000.0
	print("------------------------------------------------------------")
	print("TESTS: %d total | %d passed | %d failed | %d assertions | %.2f ms" % [
		total_tests,
		passed_tests,
		failed_tests,
		total_assertions,
		elapsed_ms,
	])
	quit(1 if failed_tests > 0 or total_tests == 0 else 0)


func _normalize_res_path(p: String) -> String:
	if p.begins_with("res://"):
		return p
	return "res://" + p.trim_prefix("/")


func _collect_test_files(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if fname.begins_with("."):
			fname = dir.get_next()
			continue
		var full_path: String = dir_path.path_join(fname)
		if dir.current_is_dir():
			_collect_test_files(full_path, out)
		elif fname.begins_with("test_") and fname.ends_with(".gd"):
			out.append(full_path)
		fname = dir.get_next()
	dir.list_dir_end()
