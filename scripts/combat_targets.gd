class_name CombatTargets
extends RefCounted

## Общие правила выбора цели для врагов и боссов.
##
## В кооперативе в группе "player" находятся оба игрока, поэтому «первый
## игрок» больше не подходит: каждый враг должен атаковать ближайшего живого
## игрока. Мёртвые и падающие в яму игроки пропускаются, но если живых нет,
## цель всё равно выбирается — иначе враги просто замрут.

static func players(tree: SceneTree) -> Array:
	if tree == null:
		return []
	return tree.get_nodes_in_group("player")


## Ближайший к from живой игрок. Если живых нет — ближайший из оставшихся.
static func nearest_player(tree: SceneTree, from: Vector2) -> Node2D:
	var all := players(tree)
	var best: Node2D = null
	var best_distance := INF
	var fallback: Node2D = null
	var fallback_distance := INF
	for node in all:
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var candidate := node as Node2D
		var distance := from.distance_squared_to(candidate.global_position)
		if distance < fallback_distance:
			fallback = candidate
			fallback_distance = distance
		if _flag(candidate, "is_dead") or _flag(candidate, "is_falling"):
			continue
		if distance < best_distance:
			best = candidate
			best_distance = distance
	return best if best != null else fallback


## Живой игрок рядом с точкой. Используется снарядами и эффектами,
## которым нужен именно достижимый участник кооператива.
static func nearest_alive_player(tree: SceneTree, from: Vector2) -> Node2D:
	var all := players(tree)
	var best: Node2D = null
	var best_distance := INF
	for node in all:
		if not is_instance_valid(node) or not (node is Node2D):
			continue
		var candidate := node as Node2D
		if _flag(candidate, "is_dead") or _flag(candidate, "is_falling"):
			continue
		var distance := from.distance_squared_to(candidate.global_position)
		if distance < best_distance:
			best = candidate
			best_distance = distance
	return best


## Безопасное чтение булева свойства: тестовые заглушки и не-игроки могут
## не иметь is_dead/is_falling, и bool(null) в GDScript недопустим.
static func _flag(node: Node, property: String) -> bool:
	var value: Variant = node.get(property)
	return value is bool and bool(value)
