extends Node
class_name SkillManager

## Четыре слота навыков. Слоты изначально пусты и показывают замок в UI.
## Повторный выбор уже изученного навыка повышает его уровень.

signal skills_changed
signal skill_acquired(skill: Skill, slot_index: int)
signal skill_upgraded(skill: Skill)

const SLOT_COUNT: int = 4

@export var skill_slots: Array[Skill] = []
@export var skill_keys: Array[StringName] = ["1", "2", "3", "4"]

func _ready() -> void:
	while skill_slots.size() < SLOT_COUNT:
		skill_slots.append(null)
	skills_changed.emit()

func _input(event: InputEvent) -> void:
	if get_tree() != null and get_tree().paused:
		return
	var user := get_parent()
	if user != null and user.get("network_remote") == true:
		return
	for i in range(mini(skill_slots.size(), skill_keys.size())):
		if event.is_action_pressed(skill_keys[i]):
			use_skill(i)

func use_skill(slot_index: int) -> void:
	if get_tree() != null and get_tree().paused:
		return
	var skill := get_skill(slot_index)
	if skill == null:
		return
	var user := get_parent()
	if user != null and "is_dead" in user and user.is_dead:
		return
	if user != null and "is_falling" in user and user.is_falling:
		return
	if user != null and user.has_method("can_act") and not user.can_act():
		return
	if user == null or (skill.skill_id in [SkillLibrary.WIND_DASH,SkillLibrary.ICE_LANCE] and user.get("is_dashing") == true):
		return
	if not skill.is_ready:
		return
	_sync_skill_cast(slot_index, user)
	skill.use(user)
	skills_changed.emit()

## Кооператив: сообщаем второму игроку о применении навыка, чтобы у него
## проигралась такая же визуальная способность.
func _sync_skill_cast(slot_index: int, user: Node) -> void:
	var network := get_node_or_null("/root/NetworkManager")
	if network == null or not network.has_method("is_coop") or not network.is_coop():
		return
	if bool(user.get("network_remote")):
		return
	var aim: Vector2 = user.get("aim_direction") if user.get("aim_direction") is Vector2 else Vector2.ZERO
	if network.is_host() and int(user.get("network_id")) == 1:
		if network.has_method("host_broadcast_skill"):
			network.host_broadcast_skill(1, slot_index, aim)
	elif network.is_client() and int(user.get("network_id")) == 2:
		if network.has_method("client_send_skill"):
			network.client_send_skill(slot_index, aim)

## Визуальное применение навыка удалённого игрока: кулдаун сбрасывается,
## потому что настоящий кулдаун хранится у владельца.
func network_use(slot_index: int) -> void:
	var skill := get_skill(slot_index)
	if skill == null:
		return
	skill.reset_cooldown()
	skill.use(get_parent())
	skills_changed.emit()

func _physics_process(delta: float) -> void:
	if get_tree() != null and get_tree().paused:
		return
	for skill in skill_slots:
		if skill != null:
			skill.update_cooldown(delta)

# ============================================
# ВЫБОР НАВЫКА ПРИ ПОВЫШЕНИИ УРОВНЯ
# ============================================
func get_offer() -> Array:
	return SkillLibrary.offer(self)

func has_free_slot() -> bool:
	for skill in skill_slots:
		if skill == null:
			return true
	return false

func has_skill(skill_id: StringName) -> bool:
	return slot_for_skill(skill_id) >= 0

func slot_for_skill(skill_id: StringName) -> int:
	for i in range(skill_slots.size()):
		var skill: Skill = skill_slots[i]
		if skill != null and skill.skill_id == skill_id:
			return i
	return -1

func get_owned_skills() -> Array:
	var result: Array = []
	for skill in skill_slots:
		if skill != null:
			result.append(skill.skill_id)
	return result

func get_owned_skill_ids() -> Array:
	return get_owned_skills()

##Возвращает true, если навык назначен или улучшен.
func acquire_skill(skill: Skill, slot_index: int) -> bool:
	if skill == null:
		return false
	if slot_index < 0 or slot_index >= skill_slots.size():
		return false

	var existing_slot := slot_for_skill(skill.skill_id)
	if existing_slot >= 0:
		skill_slots[existing_slot].upgrade()
		skill_upgraded.emit(skill_slots[existing_slot])
		skills_changed.emit()
		return true

	# Нельзя заменять уже выбранный навык.
	if skill_slots[slot_index] != null:
		return false
	skill_slots[slot_index] = skill
	skill.reset_cooldown()
	skill_acquired.emit(skill, slot_index)
	skills_changed.emit()
	return true

# ============================================
# УПРАВЛЕНИЕ СЛОТАМИ
# ============================================
func set_skill(slot_index: int, skill: Skill) -> void:
	if slot_index < 0 or slot_index >= skill_slots.size():
		return
	skill_slots[slot_index] = skill
	if skill != null:
		skill.reset_cooldown()
	skills_changed.emit()

func get_skill(slot_index: int) -> Skill:
	if slot_index < 0 or slot_index >= skill_slots.size():
		return null
	return skill_slots[slot_index]

func get_all_skills() -> Array[Skill]:
	return skill_slots

func get_skill_count() -> int:
	var count: int = 0
	for skill in skill_slots:
		if skill != null:
			count += 1
	return count

# ============================================
# СЕТЕВОЙ ОБМЕН НАБОРАМИ НАВЫКОВ
# ============================================
## Компактное описание слотов для отправки второму игроку.
func export_loadout() -> Array:
	var result: Array = []
	for i in range(skill_slots.size()):
		var skill: Skill = skill_slots[i]
		if skill == null:
			result.append({"slot": i, "skill_id": "", "level": 0})
		else:
			result.append({
				"slot": i,
				"skill_id": String(skill.skill_id),
				"level": skill.level,
			})
	return result

## Восстанавливает набор навыков из сетевого описания. Используется, когда
## второй игрок выбирает улучшение: хост должен видеть его способности.
func valid_upgrade(loadout: Array) -> bool:
	if loadout.size() != skill_slots.size():
		return false
	var seen := {}
	var gains := 0
	for i in skill_slots.size():
		var entry: Variant = loadout[i]
		if not entry is Dictionary or not entry.get("slot") is int or entry.get("slot") != i:
			return false
		var id := StringName(str(entry.get("skill_id", "")))
		var rank: Variant = entry.get("level")
		if not rank is int or (skill_slots[i] and id != skill_slots[i].skill_id):
			return false
		if id == &"":
			if rank != 0:
				return false
			continue
		if id not in SkillLibrary.ALL or seen.has(id):
			return false
		seen[id] = true
		var prev := skill_slots[i].level if skill_slots[i] else 0
		if rank <= 0 or rank < prev or rank > prev + 1:
			return false
		gains += rank - prev
	return gains <= 1

func apply_loadout(loadout: Array) -> void:
	var previous := skill_slots.duplicate()
	for i in range(skill_slots.size()):
		skill_slots[i] = null
	for entry in loadout:
		if not (entry is Dictionary):
			continue
		var slot := int(entry.get("slot", -1))
		if slot < 0 or slot >= skill_slots.size():
			continue
		var skill_id := StringName(String(entry.get("skill_id", "")))
		if skill_id == &"":
			continue
		var skill := SkillLibrary.create(skill_id)
		skill.level = maxi(1, int(entry.get("level", 1)))
		var old: Skill = previous[slot]
		if old and old.skill_id == skill.skill_id:
			skill.current_cooldown = old.current_cooldown
			skill.is_ready = old.is_ready
		skill_slots[slot] = skill
	skills_changed.emit()
