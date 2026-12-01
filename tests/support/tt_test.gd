## Base for a test file: methods named test_* run in order, each on a fresh instance.
class_name TTTest
extends RefCounted

var checks := 0
var failures: Array[String] = []
var current := ""

func ok(cond: bool, what: String = "") -> void:
	checks += 1
	if not cond:
		failures.append("%s: %s" % [current, what if what != "" else "expected true"])

func eq(got: Variant, want: Variant, what: String = "") -> void:
	checks += 1
	if typeof(got) != typeof(want) and not (got is float and want is int) and not (got is int and want is float):
		failures.append("%s: %s: got %s (%s), want %s" % [current, what, str(got), type_string(typeof(got)), str(want)])
	elif got != want:
		failures.append("%s: %s: got %s, want %s" % [current, what, str(got), str(want)])

func near(got: float, want: float, what: String = "", eps: float = 0.01) -> void:
	checks += 1
	if absf(got - want) > eps:
		failures.append("%s: %s: got %s, want %s" % [current, what, str(got), str(want)])
