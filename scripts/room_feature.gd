extends Area2D

## Интерактивный объект комнаты: ключ, сундук, товар магазина, торговец
## или портал на следующий этаж.
##
## Визуал рисуется кодом, поэтому новые сцены и текстуры не нужны.
## Объект сам сообщает о взаимодействии через сигнал activated.

signal activated(kind: String)

const PLAYER_COLLISION_LAYER: int = 4

## Подсказка магазина рисуется поверх HUD в экранных координатах, чтобы
## длинное описание предмета не привязывалось к масштабу игровой камеры.
const SHOP_TOOLTIP_WIDTH: float = 336.0
const SHOP_TOOLTIP_LAYER: int = 10
const SHOP_TOOLTIP_OFFSET: Vector2 = Vector2(18.0, 18.0)
const SHOP_TOOLTIP_MARGIN: float = 8.0
## Область наведения вокруг иконки товара: сама иконка и полка под ней.
const SHOP_HOVER_RECT: Rect2 = Rect2(-22.0, -28.0, 44.0, 54.0)

var feature_kind: String = "chest"
var data: Dictionary = {}
var _used: bool = false
var _label: Label = null
var _tooltip_layer: CanvasLayer = null
var _tooltip_panel: PanelContainer = null
var _tooltip_title_label: Label = null
var _tooltip_description_label: Label = null
var _tooltip_price_label: Label = null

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
	if _is_shop_feature():
		_build_shop_tooltip()
	else:
		set_process(false)
	queue_redraw()

## Товар магазина и ключ показывают описание при наведении курсора.
func _is_shop_feature() -> bool:
	return feature_kind == "shop_good" or feature_kind == "shop_key"

func _process(_delta: float) -> void:
	if _used or not _is_shop_feature():
		return
	_update_shop_tooltip(get_global_mouse_position(), get_viewport().get_mouse_position())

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
	_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 1)
	add_child(_label)

# ============================================
# ПОДСКАЗКА МАГАЗИНА
# ============================================
func _build_shop_tooltip() -> void:
	_tooltip_layer = CanvasLayer.new()
	_tooltip_layer.name = "ShopTooltipLayer"
	_tooltip_layer.layer = SHOP_TOOLTIP_LAYER
	add_child(_tooltip_layer)

	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.name = "ShopTooltip"
	_tooltip_panel.visible = false
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_panel.custom_minimum_size = Vector2(SHOP_TOOLTIP_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.06, 0.96)
	style.border_color = Color(0.86, 0.7, 0.28, 0.95)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12.0)
	_tooltip_panel.add_theme_stylebox_override("panel", style)
	_tooltip_layer.add_child(_tooltip_panel)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	_tooltip_panel.add_child(box)

	_tooltip_title_label = Label.new()
	_tooltip_title_label.name = "ItemName"
	_tooltip_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_title_label.add_theme_font_size_override("font_size", 18)
	_tooltip_title_label.add_theme_color_override("font_color", Color(0.96, 0.82, 0.38, 1.0))
	box.add_child(_tooltip_title_label)

	_tooltip_description_label = Label.new()
	_tooltip_description_label.name = "ItemDescription"
	_tooltip_description_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_description_label.custom_minimum_size = Vector2(SHOP_TOOLTIP_WIDTH - 24.0, 0.0)
	_tooltip_description_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tooltip_description_label.add_theme_font_size_override("font_size", 14)
	_tooltip_description_label.add_theme_color_override("font_color", Color(0.92, 0.94, 0.97, 1.0))
	box.add_child(_tooltip_description_label)

	_tooltip_price_label = Label.new()
	_tooltip_price_label.name = "ItemPrice"
	_tooltip_price_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_price_label.add_theme_font_size_override("font_size", 14)
	_tooltip_price_label.add_theme_color_override("font_color", Color(0.96, 0.82, 0.38, 1.0))
	box.add_child(_tooltip_price_label)

func _shop_tooltip_text() -> Dictionary:
	var item_id := String(data.get("reward_item_id", ""))
	match feature_kind:
		"shop_good":
			var title := Items.display_name(item_id) if item_id != "" else "Товар"
			var description := Items.description(item_id)
			if description == "":
				description = "Случайный предмет из ассортимента магазина."
			return {
				"title": title,
				"description": description,
				"price": GameManager.scaled_price(maxi(0, int(data.get("price", 100)))),
			}
		"shop_key":
			return {
				"title": "Ключ",
				"description": "Открывает сундук с наградой. Ключ расходуется при открытии.",
				"price": GameManager.scaled_price(maxi(0, int(data.get("price", 50)))),
			}
	return {}

func _refresh_shop_tooltip_text() -> void:
	var content := _shop_tooltip_text()
	_tooltip_title_label.text = String(content.get("title", ""))
	_tooltip_description_label.text = String(content.get("description", ""))
	var price := int(content.get("price", 0))
	_tooltip_price_label.text = "Цена: %d монет" % price if price > 0 else ""
	_tooltip_price_label.visible = price > 0
	_tooltip_panel.reset_size()

## Обновляет подсказку по мировым координатам курсора и экранной позиции.
## Выделено отдельным методом, чтобы поведение можно было проверить без мыши.
func _update_shop_tooltip(mouse_world: Vector2, mouse_screen: Vector2) -> void:
	if _tooltip_panel == null:
		return
	if not _shop_hover_rect().has_point(mouse_world):
		_tooltip_panel.visible = false
		return
	if not _tooltip_panel.visible:
		_refresh_shop_tooltip_text()
		_tooltip_panel.visible = true
	_place_shop_tooltip(mouse_screen)

func _shop_hover_rect() -> Rect2:
	return Rect2(global_position + SHOP_HOVER_RECT.position, SHOP_HOVER_RECT.size)

func _place_shop_tooltip(mouse_screen: Vector2) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var panel_size := _tooltip_panel.size
	var pos := mouse_screen + SHOP_TOOLTIP_OFFSET
	if pos.x + panel_size.x > viewport_size.x - SHOP_TOOLTIP_MARGIN:
		pos.x = mouse_screen.x - SHOP_TOOLTIP_OFFSET.x - panel_size.x
	if pos.y + panel_size.y > viewport_size.y - SHOP_TOOLTIP_MARGIN:
		pos.y = mouse_screen.y - SHOP_TOOLTIP_OFFSET.y - panel_size.y
	pos.x = clampf(pos.x, SHOP_TOOLTIP_MARGIN,
		maxf(SHOP_TOOLTIP_MARGIN, viewport_size.x - panel_size.x - SHOP_TOOLTIP_MARGIN))
	pos.y = clampf(pos.y, SHOP_TOOLTIP_MARGIN,
		maxf(SHOP_TOOLTIP_MARGIN, viewport_size.y - panel_size.y - SHOP_TOOLTIP_MARGIN))
	_tooltip_panel.position = pos

func _title() -> String:
	match feature_kind:
		"key":
			return "КЛЮЧ"
		"chest":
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
			draw_rect(Rect2(-16, 6, 32, 10), Color(0.4, 0.4, 0.45, 0.95))
			var item_id := String(data.get("reward_item_id", ""))
			if item_id != "":
				var tex := ItemSprites.texture_for(item_id)
				if tex:
					draw_texture_rect(tex, Rect2(-16, -22, 32, 32), false)
			else:
				var color := Color(0.9, 0.3, 0.25, 1.0)
				match int(data.get("slot", 0)) % 3:
					1:
						color = Color(0.3, 0.9, 0.4, 1.0)
					2:
						color = Color(0.35, 0.55, 1.0, 1.0)
				draw_circle(Vector2(0, -6), 11.0, color)
				draw_circle(Vector2(-4, -10), 4.0, Color(1, 1, 1, 0.45))
		"shop_npc":
			draw_circle(Vector2(0, -8), 12.0, Color(0.25, 0.55, 0.3, 0.95))
			draw_circle(Vector2(0, -8), 7.0, Color(0.95, 0.8, 0.65, 1.0))
			draw_rect(Rect2(-13, 4, 26, 18), Color(0.2, 0.4, 0.25, 0.95))
			draw_rect(Rect2(-17, -18, 34, 6), Color(0.85, 0.7, 0.2, 0.95))
		"pickup":
			# Предмет сокровищницы: светящийся пьедестал и иконка предмета.
			draw_circle(Vector2(0, 4), 18.0, Color(0.95, 0.78, 0.25, 0.22))
			draw_rect(Rect2(-15, 8, 30, 8), Color(0.5, 0.32, 0.1, 0.95))
			var pickup_id := String(data.get("reward_item_id", ""))
			var pickup_texture := ItemSprites.texture_for(pickup_id) if pickup_id != "" else null
			if pickup_texture:
				draw_texture_rect(pickup_texture, Rect2(-16, -24, 32, 32), false)
			else:
				draw_circle(Vector2(0, -7), 12.0, Color(0.98, 0.82, 0.28, 1.0))
				draw_circle(Vector2(-4, -11), 4.0, Color(1, 1, 1, 0.5))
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
	if _used or not body.is_in_group("player"):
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
		"chest":
			if not _try_open_chest(body):
				return
		"pickup":
			_pick_up(body)
		"key":
			_activate(body)
		_:
			pass
	_used = true
	activated.emit(feature_kind)
	queue_free()

func _activate(body: Node2D) -> void:
	match feature_kind:
		"key":
			_take_key()
		"chest":
			_open_chest(body)

## Предмет из сокровищницы подбирается сразу, без ключа и без сундука.
func _pick_up(body: Node2D) -> void:
	var reward_item_id := String(data.get("reward_item_id", ""))
	if reward_item_id == "":
		reward_item_id = Items.random_item_id()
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
	return true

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
	# Сундук всегда выдаёт случайный предмет вместе с монетами (дубликаты разрешены).
	var dropped_item := Items.random_item_id()
	if body.has_method("add_item"):
		body.add_item(dropped_item)
	GameManager.show_message("Сокровище: +%d монет, +%d HP, предмет: %s" % [
		gold_reward, heal_amount, Items.display_name(dropped_item)])

func _try_buy(body: Node2D) -> void:
	var price := GameManager.scaled_price(maxi(0, int(data.get("price", 100))))
	if price > 0 and not GameManager.spend_gold(price):
		GameManager.show_message("Не хватает монет: нужно %d, есть %d." % [price, GameManager.gold])
		return

	var reward_item_id := String(data.get("reward_item_id", ""))
	if reward_item_id == "":
		reward_item_id = Items.random_item_id()
	if body.has_method("add_item"):
		body.add_item(reward_item_id)

	MapGenerator.mark_item_claimed(String(data.get("item_id", "")))
	_used = true
	GameManager.show_message("Куплено за %d: %s" % [price, Items.display_name(reward_item_id)])
	activated.emit(feature_kind)
	queue_free()

func _try_buy_key(_body: Node2D) -> void:
	var price := GameManager.scaled_price(maxi(0, int(data.get("price", 50))))
	if price > 0 and not GameManager.spend_gold(price):
		GameManager.show_message("Не хватает монет: ключ стоит %d, есть %d." % [price, GameManager.gold])
		return
	GameManager.add_key()
	MapGenerator.mark_item_claimed(String(data.get("item_id", "")))
	_used = true
	GameManager.show_message("Ключ куплен за %d монет." % price)
	activated.emit(feature_kind)
	queue_free()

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
	var xp = body.get_node_or_null("XPComponent")
	if xp:
		xp.add_xp(amount)
