extends Logger
## Collects engine/script errors so the test runner can fail the test that caused them.

var errors: Array[String] = []
var _mutex := Mutex.new()

func _log_error(function: String, file: String, line: int, code: String, rationale: String, editor_notify: bool, error_type: int, script_backtrace: Array[ScriptBacktrace]) -> void:
	_mutex.lock()
	errors.append("%s (%s:%d) %s" % [rationale if rationale != "" else code, file, line, function])
	_mutex.unlock()

func take() -> Array[String]:
	_mutex.lock()
	var e := errors.duplicate()
	errors.clear()
	_mutex.unlock()
	return e
