class_name SkillLibrary
extends RefCounted

## Реестр доступных навыков. Библиотека создаёт новый Resource для каждого
## слота/предложения — уровни и кулдауны не должны делиться между слотами.

const FireballSkill = preload("res://scripts/skills/fireball_skill.gd")
const FireBindSkill = preload("res://scripts/skills/fire_bind_skill.gd")
const IceSlashSkill = preload("res://scripts/skills/ice_slash_skill.gd")
const IceLanceSkill = preload("res://scripts/skills/ice_lance_skill.gd")
const WindDashSkill = preload("res://scripts/skills/wind_dash_skill.gd")
const TornadoSkill = preload("res://scripts/skills/tornado_skill.gd")
const EarthPulseSkill = preload("res://scripts/skills/earth_pulse_skill.gd")
const EarthWallSkill = preload("res://scripts/skills/earth_wall_skill.gd")

const Pattern = preload("res://scripts/skills/pulse_pattern.gd")
const PHOENIX := &"phoenix"
const PERMAFROST := &"permafrost"
const CYCLONE := &"cyclone"
const FAULT := &"fault"

const FIREBALL: StringName = &"fireball"
const FIRE_BIND: StringName = &"fire_bind"
const ICE_SLASH: StringName = &"ice_slash"
const ICE_LANCE: StringName = &"ice_lance"
const WIND_DASH: StringName = &"wind_dash"
const TORNADO: StringName = &"tornado"
const EARTH_PULSE: StringName = &"earth_pulse"
const EARTH_WALL: StringName = &"earth_wall"

## Порядок элементов и навыков внутри элемента задаёт порядок в справочнике.
const BY_ELEMENT: Dictionary = {
	Elements.FIRE: [FIREBALL, FIRE_BIND, PHOENIX],
	Elements.ICE: [ICE_SLASH, ICE_LANCE, PERMAFROST],
	Elements.WIND: [WIND_DASH, TORNADO, CYCLONE],
	Elements.EARTH: [EARTH_PULSE, EARTH_WALL, FAULT],
}

const ALL: Array = [
	FIREBALL, FIRE_BIND,
	ICE_SLASH, ICE_LANCE,
	WIND_DASH, TORNADO,
	EARTH_PULSE, EARTH_WALL,
	PHOENIX, PERMAFROST, CYCLONE, FAULT,
]

## Справочник способностей. Файл генерируется из этого реестра, поэтому новые
## навыки автоматически попадают в него с очередным номером.
const REFERENCE_PATH: String = "res://способности.txt"

const REFERENCE_GROUPS: Dictionary = {
	Elements.FIRE: "Скиллы огня:",
	Elements.ICE: "Скиллы льда:",
	Elements.WIND: "Скиллы ветра:",
	Elements.EARTH: "Скиллы земли:",
}

const REFERENCE_RULES: String = """У каждой способности свой стихийный урон. Взаимодействия стихийных способностей:
*Огненный урон поджигает - поджог длится 5 сек, наносит 25% урона игрока каждую секунду.
*Ледяной урон обмораживает - все действия врага замедляются на 30%.
*Огненный урон по обмороженному врагу сразу снимет обморожение и нанесет двойной урон.
*Ледяной урон по горящему врагу сразу снимет поджог и нанесет двойной урон.
*Ветряной урон по обмороженному врагу заморозит врага на 1 сек (заморозка - полное оглушение).
*Ветряной урон по горящему врагу обновит действие горения, а также подожжет ближайших врагов."""


static func ids() -> Array:
	return ALL.duplicate()


static func skills_for_element(element: StringName) -> Array:
	return Array(BY_ELEMENT.get(element, [])).duplicate()


static func create(skill_id: StringName) -> Skill:
	var skill: Skill
	match skill_id:
		PHOENIX, PERMAFROST, CYCLONE, FAULT:
			skill = Pattern.new(skill_id)
		FIREBALL:
			skill = FireballSkill.new()
		FIRE_BIND:
			skill = FireBindSkill.new()
		ICE_SLASH:
			skill = IceSlashSkill.new()
		ICE_LANCE:
			skill = IceLanceSkill.new()
		WIND_DASH:
			skill = WindDashSkill.new()
		TORNADO:
			skill = TornadoSkill.new()
		EARTH_PULSE:
			skill = EarthPulseSkill.new()
		EARTH_WALL:
			skill = EarthWallSkill.new()
		_:
			skill = FireballSkill.new()
	var icon_path := "res://sprites/abyss/frames/%s.png" % String(skill_id)
	if ResourceLoader.exists(icon_path):
		skill.icon = load(icon_path)
	return skill


static func display_name(skill_id: StringName) -> String:
	var skill := create(skill_id)
	return skill.skill_name


## Полный текст справочника. Навыки сгруппированы по стихиям, внутри каждой
## группы нумерация начинается с единицы.
static func reference_text() -> String:
	var lines := PackedStringArray()
	var keys := PackedStringArray()
	for i in range(SkillManager.SLOT_COUNT):
		keys.append(str(i + 1))
	lines.append("СПОСОБНОСТИ ИГРОКА")
	lines.append("==================")
	lines.append("Слотов у игрока: %d. Активация: %s." % [
		SkillManager.SLOT_COUNT, ", ".join(keys),
	])
	lines.append("Файл создаётся автоматически из scripts/skill_library.gd и обновляется при добавлении способностей.")
	lines.append("")
	lines.append_array(REFERENCE_RULES.split("\n"))
	lines.append("")

	var group_index := 0
	for element in Elements.ALL:
		var group: Array = BY_ELEMENT.get(element, [])
		if group.is_empty():
			continue
		if group_index > 0:
			lines.append("")
			lines.append("")
		group_index += 1
		lines.append(String(REFERENCE_GROUPS.get(element, "Скиллы:")))
		for i in range(group.size()):
			if i > 0:
				lines.append("")
			var skill := create(StringName(group[i]))
			lines.append("%d. \"%s\". Описание: \"%s\"" % [
				i + 1, skill.skill_name, skill.flavor,
			])
			for body_line in skill.description.split("\n"):
				lines.append("   %s" % body_line)
	return "\n".join(lines)


## Перезаписывает справочник, если его содержимое устарело. Возвращает true,
## когда файл действительно изменился.
static func write_reference(path: String = REFERENCE_PATH) -> bool:
	var text := reference_text()
	if FileAccess.file_exists(path):
		if FileAccess.get_file_as_string(path) == text:
			return false
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_warning("Не удалось записать справочник способностей: %s" % path)
		return false
	file.store_string(text)
	file.close()
	return true


## Три варианта на выбор. Если свободных слотов нет, предлагаем только
## уже изученные навыки — их выбор улучшает навык, а не заменяет слот.
static func offer(manager: SkillManager = null) -> Array:
	var pool: Array = ALL.duplicate()
	if manager != null and manager.has_method("has_free_slot") and not manager.has_free_slot():
		var owned: Array = manager.get_owned_skill_ids()
		if not owned.is_empty():
			pool = owned.duplicate()
	pool.shuffle()
	if pool.size() > 3:
		pool = pool.slice(0, 3)
	var result: Array = []
	for skill_id in pool:
		var skill := create(StringName(skill_id))
		if manager != null and manager.has_method("slot_for_skill"):
			var slot := manager.slot_for_skill(skill.skill_id)
			if slot >= 0:
				skill.level = manager.get_skill(slot).level
		result.append(skill)
	return result
