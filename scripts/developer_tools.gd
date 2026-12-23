class_name DeveloperTools
extends RefCounted

## Состояние инструментов разработчика и справочники для отладочного меню.
##
## Настройка хранится в user://developer_tools.cfg, чтобы переключатель в меню
## паузы не сбрасывался между запусками. Само меню живёт отдельным CanvasLayer
## и открывается клавишей M только при включённых инструментах.

const CONFIG_PATH := "user://developer_tools.cfg"
const CONFIG_SECTION := "developer_tools"
const CONFIG_KEY_ENABLED := "enabled"

## Разделы меню. Порядок задаёт порядок кнопок в боковой панели.
const SECTIONS: Array = [
	{"id": "character", "name": "Персонаж", "hint": "Здоровье, характеристики, опыт и ресурсы."},
	{"id": "enemies", "name": "Враги", "hint": "Спавн и мгновенная зачистка комнаты."},
	{"id": "items", "name": "Предметы", "hint": "Выдача любых предметов по одному или пачкой."},
	{"id": "skills", "name": "Навыки", "hint": "Выдача, улучшение и сброс навыков."},
	{"id": "game", "name": "Игра", "hint": "Сложность, этаж, таймер и seed забега."},
]

## Все типы врагов, доступные для спавна. boss=true отделяет боссов в меню.
const ENEMY_CATALOG: Array = [
	{"id": "normal", "name": "Обычный", "hint": "Базовый враг, преследует игрока.", "boss": false},
	{"id": "fast", "name": "Быстрый", "hint": "Быстрый и хрупкий преследователь.", "boss": false},
	{"id": "elite", "name": "Элитный", "hint": "Больше здоровья и урона.", "boss": false},
	{"id": "shooting", "name": "Стреляющий", "hint": "Атакует снарядами на дистанции.", "boss": false},
	{"id": "jumping", "name": "Прыгающий", "hint": "Совершает прыжковые атаки.", "boss": false},
	{"id": "chaotic", "name": "Хаотичный", "hint": "Двигается непредсказуемо.", "boss": false},
	{"id": "bomber", "name": "Бомбер", "hint": "Взрывается рядом с игроком.", "boss": false},
	{"id": "healer", "name": "Лекарь", "hint": "Лечит раненых союзников.", "boss": false},
	{"id": "charger", "name": "Таран", "hint": "Разгоняется и бьёт рывком.", "boss": false},
	{"id": "summoner", "name": "Призыватель", "hint": "Вызывает миньонов.", "boss": false},
	{"id": "spinner", "name": "Вертушка", "hint": "Стреляет круговым залпом.", "boss": false},
	{"id": "capacitor_enemy", "name": "Конденсатор (Э2)", "hint": "Заряжает и выпускает крестовые разряды.", "boss": false},
	{"id": "resistor_enemy", "name": "Резистор (Э2)", "hint": "Включает золотой щит сопротивления.", "boss": false},
	{"id": "diode_enemy", "name": "Диод (Э2)", "hint": "Проносится рывками по 90° шинам платы.", "boss": false},
	{"id": "transistor_enemy", "name": "Транзистор (Э2)", "hint": "Стрейфится и бьёт веером из 3 пуль.", "boss": false},
	{"id": "overclock_enemy", "name": "Разгонщик (Э2)", "hint": "Ускоряется при потере HP и сбрасывает жар.", "boss": false},
	{"id": "cursor_enemy", "name": "Курсор (Э3)", "hint": "Атакует двойным кликом-рыком.", "boss": false},
	{"id": "popup_enemy", "name": "Попап (Э3)", "hint": "Всплывает рядом и стреляет ошибкой.", "boss": false},
	{"id": "folder_enemy", "name": "Папка (Э3)", "hint": "Танк, распаковывающийся при гибели.", "boss": false},
	{"id": "antivirus_enemy", "name": "Антивирус (Э3)", "hint": "Сканирует и бьёт сдвоенным лучом.", "boss": false},
	{"id": "trojan_enemy", "name": "Троян (Э3)", "hint": "Маскируется в стелсе и атакует из засады.", "boss": false},
	{"id": "boss1", "name": "Босс 1 — Блёб", "hint": "Слайм первого этажа.", "boss": true},
	{"id": "boss2", "name": "Босс 2 — Раствор", "hint": "Блоб второго этажа.", "boss": true},
	{"id": "boss3", "name": "Босс 3 — Микросхема", "hint": "Трёхглазый блоб третьего этажа.", "boss": true},
]

static var _enabled: bool = false
static var _loaded: bool = false

## Включены ли инструменты разработчика. При первом обращении читает конфиг.
static func is_enabled() -> bool:
	if not OS.is_debug_build():
		return false
	_ensure_loaded()
	return _enabled

## Включает или выключает инструменты. persist=false нужен тестам, чтобы не
## трогать пользовательский конфиг.
static func set_enabled(value: bool, persist: bool = true) -> void:
	_loaded = true
	_enabled = value
	if persist:
		_save()

## Сбрасывает кэш, чтобы следующее обращение перечитало файл. Полезно тестам.
static func reload() -> void:
	_loaded = false
	_enabled = false

static func section_ids() -> Array:
	var ids: Array = []
	for section in SECTIONS:
		ids.append(String(section["id"]))
	return ids

static func section_name(section_id: String) -> String:
	for section in SECTIONS:
		if String(section["id"]) == section_id:
			return String(section["name"])
	return section_id

static func enemy_name(enemy_id: String) -> String:
	for entry in ENEMY_CATALOG:
		if String(entry["id"]) == enemy_id:
			return String(entry["name"])
	return enemy_id

static func enemies(bosses: bool = false) -> Array:
	var result: Array = []
	for entry in ENEMY_CATALOG:
		if bool(entry.get("boss", false)) == bosses:
			result.append(entry)
	return result

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var config := ConfigFile.new()
	if config.load(CONFIG_PATH) != OK:
		return
	_enabled = bool(config.get_value(CONFIG_SECTION, CONFIG_KEY_ENABLED, false))

static func _save() -> void:
	var config := ConfigFile.new()
	config.set_value(CONFIG_SECTION, CONFIG_KEY_ENABLED, _enabled)
	var err := config.save(CONFIG_PATH)
	if err != OK:
		push_warning("Не удалось сохранить настройки разработчика: %s" % error_string(err))
