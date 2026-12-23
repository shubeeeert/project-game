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
	return _nearest(tree,from,true)

## Живой игрок рядом с точкой. Используется снарядами и эффектами,
## которым нужен именно достижимый участник кооператива.
static func nearest_alive_player(tree: SceneTree, from: Vector2) -> Node2D:
	return _nearest(tree,from,false)

static func local_player(tree: SceneTree) -> Node2D:
	for unit in players(tree):
		if unit is Node2D and not unit.is_queued_for_deletion() and not _flag(unit,"network_remote"):
			return unit
	return null

static func _nearest(tree: SceneTree, origin: Vector2, allow_fallback: bool) -> Node2D:
	var best: Node2D
	var closest := INF
	var backup: Node2D
	var fallback := INF
	for node in players(tree):
		var player := node as Node2D
		if not is_instance_valid(player) or player.is_queued_for_deletion():
			continue
		var distance := origin.distance_squared_to(player.global_position)
		if _flag(player,"is_dead") or _flag(player,"is_falling"):
			if allow_fallback and distance < fallback:
				fallback = distance
				backup = player
		elif distance < closest:
			closest = distance
			best = player
	return best if best else backup

## Безопасное чтение булева свойства: тестовые заглушки и не-игроки могут
## не иметь is_dead/is_falling, и bool(null) в GDScript недопустим.
static func _flag(node: Node, property: String) -> bool:
	var value: Variant = node.get(property)
	return value is bool and bool(value)
