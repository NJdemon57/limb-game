class_name TestCase
extends RefCounted
## Base class for tests. Methods named test_* are run by tests/run_tests.gd.

var tree: SceneTree
var failures: Array[String] = []
var _nodes: Array[Node] = []

func add_node(n: Node) -> Node:
	tree.root.add_child(n)
	_nodes.append(n)
	return n

func cleanup() -> void:
	for n in _nodes:
		if is_instance_valid(n):
			n.queue_free()
	_nodes.clear()
	for d in tree.get_nodes_in_group("debris"):
		d.queue_free()

func frames(n: int) -> void:
	for i in n:
		await tree.physics_frame

func _fail(msg: String) -> void:
	failures.append(msg)

func assert_true(c: bool, msg := "") -> void:
	if not c: _fail("expected true " + msg)

func assert_false(c: bool, msg := "") -> void:
	if c: _fail("expected false " + msg)

func assert_eq(a, b, msg := "") -> void:
	if typeof(a) != typeof(b) or a != b: _fail("expected %s == %s %s" % [str(a), str(b), msg])

func assert_near(a: float, b: float, eps := 0.001, msg := "") -> void:
	if absf(a - b) > eps: _fail("expected %f ~= %f (eps %f) %s" % [a, b, eps, msg])
