extends "res://tests/framework/test_case.gd"

## Инструменты разработчика: каталоги меню, переключатель и режим бессмертия.
## Конфиг на диске тест не трогает: set_enabled(..., false) меняет только
## состояние в памяти.

const DevTools = preload("res://scripts/developer_tools.gd")

func run() -> void:
	_test_sections()
	_test_enemy_catalog()
	_test_toggle()
	_test_invincibility()

func _test_sections() -> void:
	assert_eq(DevTools.SECTIONS.size(), 5, "developer menu must have five sections")
	assert_eq(DevTools.section_ids(), ["character", "enemies", "items", "skills", "game"],
		"developer menu sections must be ordered")
	assert_eq(DevTools.section_name("enemies"), "Враги",
		"enemy section must have a Russian name")
	assert_eq(DevTools.section_name("unknown"), "unknown",
		"unknown section must fall back to its id")

func _test_enemy_catalog() -> void:
	assert_eq(DevTools.ENEMY_CATALOG.size(), 24, "twenty-four enemy types must be spawnable")
	assert_eq(DevTools.enemies(false).size(), 21, "twenty-one regular enemies must be listed")
	assert_eq(DevTools.enemies(true).size(), 3, "three bosses must be listed")
	assert_eq(DevTools.enemy_name("normal"), "Обычный", "normal enemy must have a name")
	assert_eq(DevTools.enemy_name("boss2"), "Босс 2 — Раствор",
		"boss2 must be named after the second boss")
	var ids: Array = []
	for entry in DevTools.ENEMY_CATALOG:
		ids.append(String(entry["id"]))
		assert_false(String(entry.get("name", "")).is_empty(), "every enemy must have a name")
		assert_false(String(entry.get("hint", "")).is_empty(), "every enemy must have a hint")
	assert_in("boss1", ids, "boss1 must be in the catalog")
	assert_in("boss3", ids, "boss3 must be in the catalog")
	assert_in("capacitor_enemy", ids, "Floor 2 capacitor_enemy must be in the catalog")
	assert_in("trojan_enemy", ids, "Floor 3 trojan_enemy must be in the catalog")

func _test_toggle() -> void:
	var original := DevTools.is_enabled()
	DevTools.set_enabled(true, false)
	assert_true(DevTools.is_enabled(), "developer tools must switch on")
	DevTools.set_enabled(false, false)
	assert_false(DevTools.is_enabled(), "developer tools must switch off")
	DevTools.set_enabled(original, false)

func _test_invincibility() -> void:
	var health := HealthComponent.new()
	health.max_health = 100
	health.current_health = 100
	health.take_damage(10)
	assert_eq(health.current_health, 90, "normal damage must reduce health")
	health.invincible = true
	health.take_damage(10, true)
	assert_eq(health.current_health, 90, "invincible health must ignore damage")
	health.invincible = false
	health.take_damage(10, true)
	assert_eq(health.current_health, 80, "damage after invincibility must reduce health")
	health.free()
