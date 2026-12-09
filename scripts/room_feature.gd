extends Area2D

## Интерактивный объект комнаты: ключ, сундук, товар магазина, торговец
## или портал на следующий этаж.
##
## Визуал рисуется кодом, поэтому новые сцены и текстуры не нужны.
## Объект сам сообщает о взаимодействии через сигнал activated.

signal activated(kind: String)

const PLAYER_COLLISION_LAYER: int = 4

## Область наведения вокруг иконки предмета: сама иконка и подставка под ней.
const ITEM_HOVER_RECT: Rect2 = Rect2(-22.0, -28.0, 44.0, 54.0)

var feature_kind: String = "chest"
var data: Dictionary = {}
## Уникальный id для сетевой синхронизации. Назначается Room._spawn_feature.
var uid: String = ""
var _used: bool = false
var _label: Label = null

## Открытый сундук остаётся в комнате, а предмет левитирует над ним.
## Первые 0.5 секунды после открытия подобрать его нельзя: сундук ещё
## «выдаёт» награду, и случайное касание не должно её проглатывать.
var _opened: bool = false
var _loot_item_id: String = ""
var _loot_available: bool = false
var _loot_ready_at_ms: int = 0
var _anim_time: float = 0.0

func setup(kind: String, payload: Dictionary) -> void:
	feature_kind = kind
	data = payload.duplicate(true)

func _ready() -> void:
	collision_layer = 0
	collision_mask = PLAYER_COLLISION_LAYER
	monitoring = true
	monitorable = false
	# Интерактивные объекты лежат над препятствиями, но под сущностями.
	z_index = 3

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 22.0
	shape.shape = circle
	add_child(shape)

	body_entered.connect(_on_body_entered)
	_build_label()
	set_process(true)
	queue_redraw()

## Товары магазина и предметы на земле показывают описание при наведении.
func _is_hoverable_feature() -> bool:
	return feature_kind == "shop_good" \
		or feature_kind == "shop_key" \
		or feature_kind == "pickup" \
		or (feature_kind == "chest" and _opened and _loot_available)

func _process(delta: float) -> void:
	if feature_kind in ["pickup", "shop_good", "chest"]:
		_anim_time += delta
		queue_redraw()
	if _opened and _loot_available and not _is_network_client() \
			and Time.get_ticks_msec() >= _loot_ready_at_ms:
		# Игрок может остаться стоять на сундуке: как только 0.5 с истекли,
		# предмет подбирается без повторного входа в зону.
		for player in get_tree().get_nodes_in_group("player"):
			if player is Node2D and overlaps_body(player):
				_collect_chest_loot(player)
				break
	if not _is_hoverable_feature():
		return
	_set_feature_hover(_feature_hover_rect().has_point(get_global_mouse_position()))

func _item_tooltip() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/ItemTooltip")

func _build_label() -> void:
	var title := _title()
	if title == "":
		return
	_label = Label.new()
	_label.name = "Title"
	_label.text = title
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.position = Vector2(-72, 24)
	_label.size = Vector2(144, 32)
	_label.add_theme_font_size_override("font_size", 10)
	var item_id := String(data.get("reward_item_id", ""))
	var label_color := Color(1, 1, 1, 0.92)
	if item_id != "":
		label_color = Items.rarity_color(Items.rarity(item_id))
	_label.add_theme_color_override("font_color", label_color)
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_label)

# ============================================
# ПОДСКАЗКА ПРЕДМЕТА
# ============================================
## Данные для общего окна описания. Магазин, сокровищница и любой предмет
## на земле используют один и тот же формат и узел /root/ItemTooltip.
func _feature_tooltip_text() -> Dictionary:
	var item_id := String(data.get("reward_item_id", ""))
	match feature_kind:
		"shop_good":
			var title := Items.display_name(item_id) if item_id != "" else "Товар"
			var description := Items.bbcode_description(item_id)
			if description == "":
				description = "Случайный предмет из ассортимента магазина."
			var price := GameManager.scaled_price(maxi(0, int(data.get("price", 100))))
			var footer_parts: Array[String] = []
			if item_id != "":
				footer_parts.append("Редкость: %d" % Items.rarity(item_id))
			if price > 0:
				footer_parts.append("Цена: %d монет" % price)
			return {
				"title": title,
				"description": description,
				"footer": "\n".join(footer_parts),
				"rarity": Items.rarity(item_id) if item_id != "" else 0,
			}
		"shop_key":
			var key_price := GameManager.scaled_price(maxi(0, int(data.get("price", 50))))
			return {
				"title": "Ключ",
				"description": "Открывает сундук с наградой. Ключ расходуется при открытии.",
				"footer": "Цена: %d монет" % key_price if key_price > 0 else "",
				"rarity": 0,
			}
		"pickup":
			if item_id == "":
				return {
					"title": "ПРЕДМЕТ",
					"description": "Случайный предмет.",
					"footer": "",
					"rarity": 0,
				}
			return {
				"title": Items.display_name(item_id),
				"description": Items.bbcode_description(item_id),
				"footer": "Редкость: %d" % Items.rarity(item_id),
				"rarity": Items.rarity(item_id),
			}
		"chest":
			if not _opened:
				return {}
			if _loot_available and _loot_item_id != "":
				return {
					"title": Items.display_name(_loot_item_id),
					"description": Items.bbcode_description(_loot_item_id),
					"footer": "Редкость: %d" % Items.rarity(_loot_item_id),
					"rarity": Items.rarity(_loot_item_id),
				}
			return {
				"title": "Сундук",
				"description": "Сундук уже открыт.",
				"footer": "",
				"rarity": 0,
			}
	return {}

## Показывает или скрывает общее окно описания. Один и тот же узел
## используется магазином, инвентарём и предметами на земле.
func _set_feature_hover(hovered: bool) -> void:
	var tooltip := _item_tooltip()
	if tooltip == null:
		return
	if not hovered:
		tooltip.hide_for(self)
		return
	var content := _feature_tooltip_text()
	tooltip.show_custom(
		self,
		String(content.get("title", "")),
		String(content.get("description", "")),
		String(content.get("footer", "")),
		int(content.get("rarity", 0))
	)

func _hide_feature_tooltip() -> void:
	var tooltip := _item_tooltip()
	if tooltip != null:
		tooltip.hide_for(self)

func _feature_hover_rect() -> Rect2:
	return Rect2(global_position + ITEM_HOVER_RECT.position, ITEM_HOVER_RECT.size)

func _title() -> String:
	match feature_kind:
		"key":
			return "КЛЮЧ"
		"chest":
			if _opened:
				return "СУНДУК ОТКРЫТ"
			return "СУНДУК: 1 КЛЮЧ"
		"shop_good":
			var item_id := String(data.get("reward_item_id", ""))
			var price := GameManager.scaled_price(int(data.get("price", 100)))
			if item_id != "":
				return "%s\n%d монет" % [Items.display_name(item_id), price]
			return "%d монет" % price
		"shop_key":
			return "КЛЮЧ: %d монет" % GameManager.scaled_price(int(data.get("price", 50)))
		"shop_npc":
			return "ТОРГОВЕЦ"
		"pickup":
			var pickup_id := String(data.get("reward_item_id", ""))
			return Items.display_name(pickup_id) if pickup_id != "" else "ПРЕДМЕТ"
		"stairs":
			if GameManager.current_floor == 3:
				return "ЗАВЕРШЕНИЕ ЗАБЕГА"
			return "СЛЕДУЮЩИЙ ЭТАЖ"
	return ""

# ============================================
# ВИЗУАЛ
# ============================================
func _draw() -> void:
	match feature_kind:
		"key":
			draw_circle(Vector2.ZERO, 13.0, Color(0.95, 0.78, 0.2, 0.95))
			draw_rect(Rect2(8, -4, 20, 8), Color(0.98, 0.85, 0.3, 0.95))
			draw_rect(Rect2(22, -4, 6, 12), Color(0.98, 0.85, 0.3, 0.95))
			draw_circle(Vector2(-2, -2), 5.0, Color(0.55, 0.4, 0.05, 0.9))
		"chest":
			var float_y := sin(_anim_time * 2.2) * 4.0
			if _opened:
				# Открытый сундук остаётся на месте: крышка откинута назад,
				# а предмет медленно левитирует над сундуком.
				draw_rect(Rect2(-20, -8, 40, 24), Color(0.45, 0.25, 0.08, 0.98))
				draw_rect(Rect2(-20, -8, 40, 5), Color(0.72, 0.52, 0.18, 0.98))
				draw_rect(Rect2(-4, 4, 8, 10), Color(1.0, 0.86, 0.3, 1.0))
				draw_rect(Rect2(-20, -24, 40, 8), Color(0.58, 0.36, 0.12, 0.98))
				draw_rect(Rect2(-20, -24, 40, 3), Color(0.92, 0.72, 0.28, 0.95))
				draw_circle(Vector2(0, -2), 26.0, Color(1.0, 0.85, 0.35, 0.10))
				if _loot_available:
					var chest_item := ItemSprites.texture_for(_loot_item_id) if _loot_item_id != "" else null
					var icon_pos := Vector2(0, -46 + float_y)
					draw_circle(icon_pos, 17.0, Color(1.0, 0.85, 0.35, 0.16))
					if chest_item:
						draw_texture_rect(chest_item,
							Rect2(icon_pos - Vector2(16, 16), Vector2(32, 32)), false)
					else:
						draw_circle(icon_pos, 11.0, Color(0.98, 0.82, 0.28, 1.0))
			else:
				draw_rect(Rect2(-20, -13, 40, 26), Color(0.45, 0.25, 0.08, 0.98))
				draw_rect(Rect2(-20, -13, 40, 9), Color(0.72, 0.52, 0.18, 0.98))
				draw_rect(Rect2(-4, -2, 8, 10), Color(1.0, 0.86, 0.3, 1.0))
				draw_rect(Rect2(-22, -8, 44, 3), Color(0.2, 0.1, 0.03, 0.9))
		"shop_key":
			draw_circle(Vector2.ZERO, 13.0, Color(0.95, 0.78, 0.2, 0.95))
			draw_rect(Rect2(8, -4, 20, 8), Color(0.98, 0.85, 0.3, 0.95))
			draw_rect(Rect2(22, -4, 6, 12), Color(0.98, 0.85, 0.3, 0.95))
			draw_circle(Vector2(-2, -2), 5.0, Color(0.55, 0.4, 0.05, 0.9))
		"shop_good":
			var shop_float := sin(_anim_time * 2.2 + 0.7) * 5.0
			draw_rect(Rect2(-16, 6, 32, 10), Color(0.4, 0.4, 0.45, 0.95))
			var item_id := String(data.get("reward_item_id", ""))
			if item_id != "":
				var tex := ItemSprites.texture_for(item_id)
				if tex:
					draw_texture_rect(tex, Rect2(-16, -22 + shop_float, 32, 32), false)
			else:
				var color := Color(0.9, 0.3, 0.25, 1.0)
				match int(data.get("slot", 0)) % 3:
					1:
						color = Color(0.3, 0.9, 0.4, 1.0)
					2:
						color = Color(0.35, 0.55, 1.0, 1.0)
				draw_circle(Vector2(0, -6 + shop_float), 11.0, color)
				draw_circle(Vector2(-4, -10 + shop_float), 4.0, Color(1, 1, 1, 0.45))
		"shop_npc":
			draw_circle(Vector2(0, -8), 12.0, Color(0.25, 0.55, 0.3, 0.95))
			draw_circle(Vector2(0, -8), 7.0, Color(0.95, 0.8, 0.65, 1.0))
			draw_rect(Rect2(-13, 4, 26, 18), Color(0.2, 0.4, 0.25, 0.95))
			draw_rect(Rect2(-17, -18, 34, 6), Color(0.85, 0.7, 0.2, 0.95))
		"pickup":
			# Предмет на земле: светящийся пьедестал и левитирующая иконка.
			var pickup_float := sin(_anim_time * 2.2) * 5.0
			draw_circle(Vector2(0, 4), 18.0, Color(0.95, 0.78, 0.25, 0.22))
			draw_rect(Rect2(-15, 8, 30, 8), Color(0.5, 0.32, 0.1, 0.95))
			var pickup_id := String(data.get("reward_item_id", ""))
			var pickup_texture := ItemSprites.texture_for(pickup_id) if pickup_id != "" else null
			if pickup_texture:
				draw_texture_rect(pickup_texture, Rect2(-16, -24 + pickup_float, 32, 32), false)
			else:
				draw_circle(Vector2(0, -7 + pickup_float), 12.0, Color(0.98, 0.82, 0.28, 1.0))
				draw_circle(Vector2(-4, -11 + pickup_float), 4.0, Color(1, 1, 1, 0.5))
		"stairs":
			draw_circle(Vector2.ZERO, 22.0, Color(0.15, 0.3, 0.85, 0.55))
			draw_circle(Vector2.ZERO, 15.0, Color(0.3, 0.55, 1.0, 0.8))
			draw_circle(Vector2.ZERO, 7.0, Color(0.85, 0.95, 1.0, 0.95))
			draw_arc(Vector2.ZERO, 19.0, 0.0, TAU * 0.75, 24, Color(1, 1, 1, 0.7), 2.0)
		_:
			draw_circle(Vector2.ZERO, 12.0, Color(0.9, 0.9, 0.9, 0.7))

# ============================================
# ВЗАИМОДЕЙСТВИЕ
# ============================================
func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
	# Клиент не взаимодействует с объектами: всё решает хост, а клиент
	# получает состояние сундуков и предметов по сети.
	if _is_network_client():
		return
	if feature_kind == "chest":
		if _opened:
			_collect_chest_loot(body)
			return
		if _used:
			return
		_try_open_chest(body)
		return
	if _used:
		return
	match feature_kind:
		"shop_npc":
			GameManager.show_message("Магазин: подойди к товару и заплати монетами.")
			return
		"shop_good":
			_try_buy(body)
			return
		"shop_key":
			_try_buy_key(body)
			return
		"stairs":
			_enter_stairs()
		"pickup":
			_pick_up(body)
		"key":
			_activate(body)
		_:
			pass
	_used = true
	activated.emit(feature_kind)
	_despawn_feature()

func _is_network_client() -> bool:
	var network := get_node_or_null("/root/NetworkManager")
	return network != null and network.has_method("is_client") and network.is_client()

## Убирает объект из комнаты и, если это хост, сообщает клиенту.
func _despawn_feature() -> void:
	_hide_feature_tooltip()
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("host_feature_removed"):
		network.host_feature_removed(uid)
	queue_free()

func _activate(body: Node2D) -> void:
	match feature_kind:
		"key":
			_take_key()
		"chest":
			_open_chest(body)

## Предмет из сокровищницы подбирается сразу, без ключа и без сундука.
func _pick_up(body: Node2D) -> void:
	_hide_feature_tooltip()
	var reward_item_id := String(data.get("reward_item_id", ""))
	if reward_item_id == "":
		reward_item_id = Items.random_item_id(body)
	var claimed_id := String(data.get("item_id", data.get("id", "")))
	MapGenerator.mark_item_claimed(claimed_id)
	if body.has_method("add_item"):
		body.add_item(reward_item_id)
	GameManager.show_message("Сокровище: %s" % Items.display_name(reward_item_id))

func _take_key() -> void:
	var key_id := String(data.get("key_id", ""))
	var lock_id := String(data.get("lock_id", ""))
	if key_id != "" and MapGenerator.is_key_collected(key_id):
		GameManager.show_message("Этот ключ уже получен.")
		return
	if key_id != "":
		MapGenerator.collect_key(key_id, lock_id)
	GameManager.add_key()
	RoomManager.on_key_collected(lock_id)
	GameManager.show_message("Ключ получен!")

## Сундук открывается только за ключ; при нехватке ключа остаётся на месте.
func _try_open_chest(body: Node2D) -> bool:
	if not GameManager.spend_key():
		GameManager.show_message("Сундук заперт: нужен ключ.")
		return false
	_open_chest(body)
	_used = true
	activated.emit(feature_kind)
	return true

## Открытие сундука: монеты, лечение и опыт выдаются сразу, а предмет
## появляется над открытым сундуком. Первые 0.5 секунды его нельзя
## подобрать — окно нужно, чтобы анимация открытия успела прочитаться.
func _open_chest(body: Node2D) -> void:
	var item_id := String(data.get("item_id", ""))
	MapGenerator.mark_item_claimed(item_id)
	var value := maxi(1, int(data.get("value", 1)))
	var base_gold_reward := 8 + value * 2 + GameManager.current_floor * 3
	var gold_reward := GameManager.grant_coins(base_gold_reward)
	var heal_amount := 10 + value * 2
	_heal(body, heal_amount)
	if String(data.get("rarity", "common")) == "rare":
		_grant_xp(body, 3)
	# «Счастливая подкова» повышает шанс 3 и 4 редкости в момент открытия.
	_loot_item_id = Items.random_item_id(body)
	_loot_available = true
	_loot_ready_at_ms = Time.get_ticks_msec() + 500
	_opened = true
	data["reward_item_id"] = _loot_item_id
	if _label != null:
		_label.text = "СУНДУК ОТКРЫТ"
		_label.add_theme_color_override("font_color",
			Items.rarity_color(Items.rarity(_loot_item_id)))
	queue_redraw()
	GameManager.show_message("Сокровище: +%d монет, +%d HP, предмет: %s" % [
		gold_reward, heal_amount, Items.display_name(_loot_item_id)])
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("host_feature_opened"):
		network.host_feature_opened(uid, _loot_item_id)

## Забирает левитирующий предмет из открытого сундука. Сундук остаётся
## открытым и пустым — его можно встретить при возвращении в комнату.
func _collect_chest_loot(body: Node2D) -> void:
	if not _opened or not _loot_available:
		return
	if Time.get_ticks_msec() < _loot_ready_at_ms:
		return
	_loot_available = false
	if body.has_method("add_item") and _loot_item_id != "":
		body.add_item(_loot_item_id)
	GameManager.show_message("Предмет из сундука: %s" % Items.display_name(_loot_item_id))
	_hide_feature_tooltip()
	queue_redraw()
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("host_feature_loot_taken"):
		network.host_feature_loot_taken(uid)

# ============================================
# СЕТЕВОЕ СОСТОЯНИЕ (клиент)
# ============================================
func is_opened() -> bool:
	return _opened

func loot_item_id() -> String:
	return _loot_item_id

func is_loot_available() -> bool:
	return _loot_available

## Клиент видит открытый сундук и левитирующий предмет без права подбора.
func network_open(item_id: String) -> void:
	_opened = true
	_used = true
	_loot_item_id = item_id
	_loot_available = item_id != ""
	_loot_ready_at_ms = 0
	# Сундук считается использованным сразу: при возвращении в комнату
	# клиент не должен создать его заново из данных этажа.
	MapGenerator.mark_item_claimed(String(data.get("item_id", "")))
	if _label != null:
		_label.text = "СУНДУК ОТКРЫТ"
	queue_redraw()

## Предмет забрал хост: на клиенте он просто исчезает.
func network_take_loot() -> void:
	_loot_available = false
	MapGenerator.mark_item_claimed(String(data.get("item_id", "")))
	_hide_feature_tooltip()
	queue_redraw()

func _try_buy(body: Node2D) -> void:
	var price := GameManager.scaled_price(maxi(0, int(data.get("price", 100))))
	if price > 0 and not GameManager.spend_gold(price):
		GameManager.show_message("Не хватает монет: нужно %d, есть %d." % [price, GameManager.gold])
		return

	var reward_item_id := String(data.get("reward_item_id", ""))
	if reward_item_id == "":
		reward_item_id = Items.random_item_id(body)
	if body.has_method("add_item"):
		body.add_item(reward_item_id)

	MapGenerator.mark_item_claimed(String(data.get("item_id", "")))
	_used = true
	_hide_feature_tooltip()
	GameManager.show_message("Куплено за %d: %s" % [price, Items.display_name(reward_item_id)])
	activated.emit(feature_kind)
	_despawn_feature()

func _try_buy_key(_body: Node2D) -> void:
	var price := GameManager.scaled_price(maxi(0, int(data.get("price", 50))))
	if price > 0 and not GameManager.spend_gold(price):
		GameManager.show_message("Не хватает монет: ключ стоит %d, есть %d." % [price, GameManager.gold])
		return
	GameManager.add_key()
	MapGenerator.mark_item_claimed(String(data.get("item_id", "")))
	_used = true
	_hide_feature_tooltip()
	GameManager.show_message("Ключ куплен за %d монет." % price)
	activated.emit(feature_kind)
	_despawn_feature()

func _enter_stairs() -> void:
	if _used:
		return
	if not MapGenerator.is_room_cleared(RoomManager.current_room_pos):
		GameManager.show_message("Сначала победи босса.")
		return
	_used = true
	GameManager.show_message("Этаж пройден!")
	if GameManager.current_floor == 3:
		# После третьего босса забег можно продолжить с 4 этажа или завершить.
		RoomManager.show_end_choice()
		return
	# Этажи 4+ — бесконечный режим: каждый следующий этаж тоже проходится.
	RoomManager.advance_floor()

# ============================================
# НАГРАДЫ
# ============================================
func _heal(body: Node2D, amount: int) -> void:
	var health = body.get_node_or_null("HealthComponent")
	if health:
		health.heal(amount)

func _add_max_health(body: Node2D, amount: int) -> void:
	var health = body.get_node_or_null("HealthComponent")
	if health == null or amount <= 0:
		return
	health.max_health += amount
	health.heal(amount)
	health.health_changed.emit(health.current_health)

func _add_damage(body: Node2D, amount: int) -> void:
	var stats = body.get_node_or_null("PlayerStats")
	if stats:
		stats.add_damage(float(amount))
		return
	var hitbox = body.get_node_or_null("SwordPivot/Sword/HitboxArea")
	if hitbox and "damage" in hitbox:
		hitbox.damage += amount

func _grant_xp(body: Node2D, amount: int) -> void:
	var network := get_node_or_null("/root/NetworkManager")
	if network != null and network.has_method("grant_shared_xp") and network.is_coop():
		# В кооперативе опыт общий: начисляет хост, второй игрок получает
		# те же цифры и своё меню выбора навыка.
		network.grant_shared_xp(amount)
		return
	var xp = body.get_node_or_null("XPComponent")
	if xp:
		xp.add_xp(amount)
