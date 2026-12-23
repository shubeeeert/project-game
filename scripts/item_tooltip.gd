extends CanvasLayer

## Единое окно описания предметов. Используется и магазином, и инвентарём,
## поэтому название, описание и оформление везде одинаковые.
##
## Окно живёт в экранных координатах: длинный текст не зависит от масштаба
## игровой камеры и не уезжает вместе с миром.

const TOOLTIP_WIDTH: float = 336.0
const TOOLTIP_OFFSET: Vector2 = Vector2(18.0, 18.0)
const TOOLTIP_MARGIN: float = 8.0
const TOOLTIP_LAYER: int = 10

var _panel: PanelContainer = null
var _title_label: Label = null
var _description_label: RichTextLabel = null
var _footer_label: Label = null
var _source: Object = null
var _title: String = ""
var _description: String = ""
var _footer: String = ""
var _rarity: int = 0

func _ready() -> void:
	layer = TOOLTIP_LAYER
	_build_panel()

func _process(_delta: float) -> void:
	# Источник мог быть куплен или удалён вместе с инвентарём.
	if _source != null and not is_instance_valid(_source):
		hide_now()

## Показывает описание предмета из реестра Items.
## price < 0 — цену не показывать; count > 0 — показать количество в инвентаре.
func show_item(source: Object, item_id: String, price: int = -1, count: int = 0) -> void:
	var footer_parts: Array[String] = []
	var item_rarity := Items.rarity(item_id)
	if item_rarity > 0:
		footer_parts.append("Редкость: %d" % item_rarity)
	if price > 0:
		footer_parts.append("Цена: %d монет" % price)
	elif count > 0:
		footer_parts.append("В инвентаре: x%d" % count)
	show_custom(source, Items.display_name(item_id), Items.bbcode_description(item_id),
		"\n".join(footer_parts), item_rarity)

## Показывает произвольный текст в том же окне (например, описание ключа).
## description может содержать BBCode; rarity_value > 0 окрашивает заголовок.
func show_custom(source: Object, title: String, description: String,
		footer: String = "", rarity_value: int = 0) -> void:
	_source = source
	if title != _title or description != _description or footer != _footer \
			or rarity_value != _rarity:
		_title = title
		_description = description
		_footer = footer
		_rarity = rarity_value
		_apply_content()
	_place_at_mouse()
	if not _panel.visible:
		preload("res://scripts/run_skin.gd").enter(_panel,0,.96)
	_panel.visible = true

## Скрывает окно, только если его показывает указанный источник.
func hide_for(source: Object) -> void:
	if _source != source:
		return
	hide_now()

func hide_now() -> void:
	_source = null
	if _panel != null:
		_panel.visible = false

func is_visible_for(source: Object) -> bool:
	return _source == source and _panel != null and _panel.visible

func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "ItemTooltipPanel"
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.custom_minimum_size = Vector2(TOOLTIP_WIDTH, 0.0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("180e2cfb")
	style.border_color = Color(0.24, 0.86, 0.98, 0.96)
	style.set_border_width_all(2)
	style.border_width_bottom = 3
	style.set_corner_radius_all(0)
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.72)
	style.shadow_size = 4
	style.shadow_offset = Vector2(3, 3)
	style.set_content_margin_all(12.0)
	_panel.add_theme_stylebox_override("panel", style)
	add_child(_panel)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)

	_title_label = Label.new()
	_title_label.name = "ItemName"
	_title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_label.add_theme_font_size_override("font_size", 18)
	_title_label.add_theme_color_override("font_color", Color(0.96, 0.82, 0.38, 1.0))
	box.add_child(_title_label)

	_description_label = RichTextLabel.new()
	_description_label.name = "ItemDescription"
	_description_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_description_label.bbcode_enabled = true
	_description_label.fit_content = true
	_description_label.scroll_active = false
	_description_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_description_label.custom_minimum_size = Vector2(TOOLTIP_WIDTH - 24.0, 0.0)
	_description_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_description_label.add_theme_font_size_override("normal_font_size", 14)
	_description_label.add_theme_color_override("default_color", Color(0.92, 0.94, 0.97, 1.0))
	box.add_child(_description_label)

	_footer_label = Label.new()
	_footer_label.name = "ItemFooter"
	_footer_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_footer_label.add_theme_font_size_override("font_size", 14)
	_footer_label.add_theme_color_override("font_color", Color(0.96, 0.82, 0.38, 1.0))
	box.add_child(_footer_label)

func _apply_content() -> void:
	var accent := Items.rarity_color(_rarity) if _rarity > 0 else Color(0.24, 0.88, 0.98, 1.0)
	_title_label.text = _title
	_title_label.add_theme_color_override("font_color", accent)
	var style := _panel.get_theme_stylebox("panel") as StyleBoxFlat
	if style != null:
		style.border_color = accent
	_description_label.text = _description
	_footer_label.text = _footer
	_footer_label.visible = not _footer.is_empty()
	_panel.reset_size()

func _place_at_mouse() -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var mouse := get_viewport().get_mouse_position()
	var panel_size := _panel.size
	var pos := mouse + TOOLTIP_OFFSET
	if pos.x + panel_size.x > viewport_size.x - TOOLTIP_MARGIN:
		pos.x = mouse.x - TOOLTIP_OFFSET.x - panel_size.x
	if pos.y + panel_size.y > viewport_size.y - TOOLTIP_MARGIN:
		pos.y = mouse.y - TOOLTIP_OFFSET.y - panel_size.y
	pos.x = clampf(pos.x, TOOLTIP_MARGIN,
		maxf(TOOLTIP_MARGIN, viewport_size.x - panel_size.x - TOOLTIP_MARGIN))
	pos.y = clampf(pos.y, TOOLTIP_MARGIN,
		maxf(TOOLTIP_MARGIN, viewport_size.y - panel_size.y - TOOLTIP_MARGIN))
	_panel.position = pos
