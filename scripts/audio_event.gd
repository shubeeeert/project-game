extends RefCounted

## Безопасный статический вызов из любых скриптов (включая юнит-тесты без дерева).
static func sfx(node: Node, sfx_id: String, volume_offset_db: float = 0.0) -> void:
	if node == null or not node.is_inside_tree():
		return
	var tree := node.get_tree()
	if tree == null:
		return
	var sm := tree.root.get_node_or_null("SoundManager")
	if sm != null and sm.has_method("play"):
		sm.play(sfx_id, volume_offset_db)

