class_name Items
extends RefCounted

## Реестр предметов забега. Предметы всегда выдаются сундуками вместе с
## монетами; дубликаты разрешены: характеристики с пометкой «складывается»
## суммируются, а шансы без пометки остаются фиксированными.
##
## У каждого предмета есть редкость 1–4. При генерации сначала выбирается
## редкость (55% / 30% / 10% / 5%), затем случайный предмет этой редкости.

const ITEM_IDS: Array = [
	"loop_drive", "hive", "heart_pin", "mirror",
	"gamepad", "sharpener", "battery", "iron_plate",
	"interlude", "fire", "pill", "hoof", "vampire_fang", "long_cable", "overclock_paste",
	"sodom_apple", "electric_guitar", "nunchaku", "blood_chip", "cryo_core", "surge_coil",
	"lucky_horseshoe", "critical_hit", "quantum_heart", "vampiric_crown",
]

## Цвет складывающихся чисел в описаниях предметов.
const STACK_COLOR: String = "#5fe36a"

const MIN_RARITY: int = 1
const MAX_RARITY: int = 4
## Базовые веса редкостей: 55% / 30% / 10% / 5%.
const RARITY_WEIGHTS: Array = [55.0, 30.0, 10.0, 5.0]
## «Счастливая подкова» увеличивает шанс 3 и 4 редкости на 25% за копию.
const HORSESHOE_RARITY_BONUS: float = 0.25

const RARITY_COLORS: Dictionary = {
	1: Color(0.72, 0.74, 0.78, 1.0),
	2: Color(0.35, 0.85, 0.40, 1.0),
	3: Color(0.77, 0.48, 1.00, 1.0),
	4: Color(1.00, 0.80, 0.25, 1.0),
}

const DEFINITIONS: Dictionary = {
	"loop_drive": {"name": "Петля времени", "rarity": 1, "description": "Первое попадание третьим взмахом сокращает перезарядку всех навыков на 0,55 с за копию."},
	"mirror": {"name": "Осколок зеркала", "rarity": 2, "description": "При уклонении оставляет ледяную волну. Наносит 65% урона за копию и обмораживает врагов."},
	"hive": {"name": "Микроулей", "rarity": 2, "description": "Каждое четвёртое попадание мечом выпускает дронов по трём ближайшим врагам. Каждый наносит 70% урона ветром за копию."},
	"heart_pin": {"name": "Алая игла", "rarity": 3, "description": "Возвращает всем врагам в радиусе 2,7 клетки 100% полученного урона за копию."},
	"gamepad": {
		"name": "Геймпад",
		"rarity": 1,
		"description": "Увеличивает скорость передвижения на [color=#5fe36a]0.1[/color] (макс. скорость игрока 2.0) и урон на [color=#5fe36a]5[/color].",
	},
	"sharpener": {
		"name": "Точилка",
		"rarity": 1,
		"description": "+[color=#5fe36a]5[/color] урона и +[color=#5fe36a]0.2[/color] скорости атаки.",
	},
	"battery": {
		"name": "Батарейка",
		"rarity": 1,
		"description": "+[color=#5fe36a]0.2[/color] скорости атаки и +[color=#5fe36a]0.1[/color] скорости передвижения (макс. скорость игрока 2.0).",
	},
	"iron_plate": {
		"name": "Бронепластина",
		"rarity": 1,
		"description": "+[color=#5fe36a]30[/color] макс. здоровья и немедленное лечение на 30 здоровья при получении предмета.",
	},
	"interlude": {
		"name": "Интерлюдия",
		"rarity": 2,
		"description": "При входе в новую комнату шанс 25% вызвать один из следующих эффектов: удар молнией (50% урона) по случайному врагу (3 отскока); поджечь 1 случайного врага (25% урона игрока в секунду на протяжении 5 секунд); лечение игрока на 10% здоровья. За каждую копию предмета «Интерлюдия» при успешной активации вызывается [color=#5fe36a]+1[/color] дополнительный эффект. Могут вызываться одинаковые эффекты.",
	},
	"fire": {
		"name": "Огонь!",
		"rarity": 2,
		"description": "+[color=#5fe36a]5[/color] урона. Атаки имеют шанс 25% поджечь врага (эффект поджога: 25% урона игрока в секунду на протяжении 5 секунд).",
		"elements": ["fire"],
	},
	"pill": {
		"name": "Таблетка",
		"rarity": 2,
		"description": "+[color=#5fe36a]50[/color] макс. здоровья и немедленное лечение на 50 здоровья при получении предмета.",
	},
	"hoof": {
		"name": "Копыто",
		"rarity": 2,
		"description": "+[color=#5fe36a]0.3[/color] скорости передвижения (максимальное значение скорости передвижения ограничено 2.0) и +[color=#5fe36a]0.4[/color] скорости атаки.",
	},
	"vampire_fang": {
		"name": "Вампирский клык",
		"rarity": 2,
		"description": "При попадании по врагу восстанавливает [color=#5fe36a]3[/color] здоровья.",
	},
	"long_cable": {
		"name": "Удлинитель",
		"rarity": 2,
		"description": "+[color=#5fe36a]0.25[/color] дальности атаки и +[color=#5fe36a]3[/color] урона.",
	},
	"overclock_paste": {
		"name": "Термопаста",
		"rarity": 2,
		"description": "+[color=#5fe36a]0.3[/color] скорости атаки и +[color=#5fe36a]4[/color] урона.",
	},
	"sodom_apple": {
		"name": "Яблоко Содома",
		"rarity": 3,
		"description": "Увеличивает макс. здоровье на [color=#5fe36a]120[/color]. Получив урон, есть шанс 20% восстановить половину полученного урона через 0.5 сек. При подборе восстанавливает [color=#5fe36a]120[/color] здоровья.",
	},
	"electric_guitar": {
		"name": "Электрогитара",
		"rarity": 3,
		"description": "У атак игрока появляется шанс [color=#5fe36a]5%[/color] вызвать удар цепной молнии, которая скачет с задетого этой атакой врага ещё на двух врагов и наносит 50% от урона игрока.",
	},
	"nunchaku": {
		"name": "Нунчаки",
		"rarity": 3,
		"description": "При попадании базовой атакой по врагу есть шанс 25% нанести по расширенной дуге ещё [color=#5fe36a]50%[/color] урона.",
	},
	"blood_chip": {
		"name": "Кровавый чип",
		"rarity": 3,
		"description": "При попадании по врагу восстанавливает [color=#5fe36a]2%[/color] от максимального здоровья.",
	},
	"cryo_core": {
		"name": "Криоядро",
		"rarity": 3,
		"description": "+[color=#5fe36a]6[/color] урона. Атаки имеют шанс 25% обморозить врага (замедление всех действий на 30%).",
		"elements": ["ice"],
	},
	"surge_coil": {
		"name": "Катушка разряда",
		"rarity": 3,
		"description": "+[color=#5fe36a]8[/color] урона и +[color=#5fe36a]0.2[/color] дальности атаки.",
	},
	"lucky_horseshoe": {
		"name": "Счастливая подкова",
		"rarity": 4,
		"description": "Увеличивает шанс получения предметов 3 и 4 редкости на [color=#5fe36a]25%[/color].",
	},
	"critical_hit": {
		"name": "Критический удар",
		"rarity": 4,
		"description": "У всех атак появляется шанс [color=#5fe36a]20%[/color] нанести двойной урон.",
	},
	"quantum_heart": {
		"name": "Квантовое сердце",
		"rarity": 4,
		"description": "+[color=#5fe36a]150[/color] макс. здоровья (и немедленное лечение на [color=#5fe36a]150[/color]), +[color=#5fe36a]10[/color] урона и +[color=#5fe36a]0.2[/color] скорости передвижения (макс. 2.0).",
	},
	"vampiric_crown": {
		"name": "Корона вампира",
		"rarity": 4,
		"description": "+[color=#5fe36a]12[/color] урона, +[color=#5fe36a]0.3[/color] скорости атаки и восстановление [color=#5fe36a]4[/color] здоровья при каждом попадании по врагу.",
	},
}

static func display_name(item_id: String) -> String:
	return String(DEFINITIONS.get(item_id, {}).get("name", item_id))

## Описание в виде чистого текста: BBCode-разметка складывающихся чисел убрана.
static func description(item_id: String) -> String:
	return _strip_color_tags(String(DEFINITIONS.get(item_id, {}).get("description", "")))

## Описание с зелёными числами для RichTextLabel.
static func bbcode_description(item_id: String) -> String:
	return String(DEFINITIONS.get(item_id, {}).get("description", ""))

## Редкость предмета: 1–4.
static func rarity(item_id: String) -> int:
	return clampi(int(DEFINITIONS.get(item_id, {}).get("rarity", MIN_RARITY)),
		MIN_RARITY, MAX_RARITY)

static func rarity_color(value: int) -> Color:
	return RARITY_COLORS.get(clampi(value, MIN_RARITY, MAX_RARITY),
		RARITY_COLORS[MIN_RARITY])

## Все предметы указанной редкости в порядке реестра.
static func items_of_rarity(value: int) -> Array:
	var result: Array = []
	for item_id in ITEM_IDS:
		if rarity(String(item_id)) == value:
			result.append(String(item_id))
	return result

## Веса редкостей. Копии «Счастливой подковы» повышают шанс 3 и 4 редкости.
static func rarity_weights(horseshoe_count: int = 0) -> Array:
	var weights: Array = RARITY_WEIGHTS.duplicate()
	var multiplier := 1.0 + HORSESHOE_RARITY_BONUS * float(maxi(0, horseshoe_count))
	weights[2] = float(weights[2]) * multiplier
	weights[3] = float(weights[3]) * multiplier
	return weights

## Сначала выбирается редкость по весам, затем предмет внутри неё.
static func roll_rarity(horseshoe_count: int = 0, rng: Variant = null) -> int:
	var weights := rarity_weights(horseshoe_count)
	var total := 0.0
	for weight in weights:
		total += float(weight)
	if total <= 0.0:
		return MIN_RARITY
	var roll := _random_float(rng) * total
	var cumulative := 0.0
	for i in range(weights.size()):
		cumulative += float(weights[i])
		if roll < cumulative:
			return i + MIN_RARITY
	return MAX_RARITY

## Случайный предмет: сначала редкость, затем предмет этой редкости.
## player нужен для учёта «Счастливой подковы»; rng — для детерминированной
## генерации (поддерживаются RandomNumberGenerator и DeterministicRNG).
static func random_item_id(player: Node = null, rng: Variant = null) -> String:
	var horseshoes := _item_count(player, "lucky_horseshoe")
	var pool := items_of_rarity(roll_rarity(horseshoes, rng))
	if pool.is_empty():
		pool = ITEM_IDS
	return String(pool[_random_index(pool.size(), rng)])

static func item_id_by_name(item_name: String) -> String:
	for item_id in DEFINITIONS:
		if display_name(String(item_id)) == item_name:
			return String(item_id)
	return ""

## Стихии предмета. Поддерживается несколько стихий в одном предмете.
static func elements_for(item_id: String) -> Array:
	var values: Array = DEFINITIONS.get(item_id, {}).get("elements", [])
	var result: Array = []
	for value in values:
		result.append(StringName(value))
	return result

## Применяет эффект одной копии предмета к игроку. Шансы срабатывания
## (молния, поджог, интерлюдия, яблоко) считаются от количества копий
## в player.items и здесь не меняются.
static func apply(player: Node, item_id: String) -> void:
	match item_id:
		"sodom_apple":
			var health = player.get_node_or_null("HealthComponent")
			if health:
				health.max_health += 120
				health.heal(120)
				health.health_changed.emit(health.current_health)
		"gamepad":
			if player.stats:
				player.stats.add_move_speed(0.1)
				player.stats.add_damage(5.0)
		"fire":
			if player.stats:
				player.stats.add_damage(5.0)
		"pill":
			var pill_health = player.get_node_or_null("HealthComponent")
			if pill_health:
				pill_health.max_health += 50
				pill_health.heal(50)
				pill_health.health_changed.emit(pill_health.current_health)
		"sharpener":
			if player.stats:
				player.stats.add_damage(5.0)
				player.stats.add_attack_speed(0.2)
		"hoof":
			if player.stats:
				player.stats.add_move_speed(0.3)
				player.stats.add_attack_speed(0.4)
		"battery":
			if player.stats:
				player.stats.add_attack_speed(0.2)
				player.stats.add_move_speed(0.1)
		"iron_plate":
			var plate_health = player.get_node_or_null("HealthComponent")
			if plate_health:
				plate_health.max_health += 30
				plate_health.heal(30)
				plate_health.health_changed.emit(plate_health.current_health)
		"long_cable":
			if player.stats:
				player.stats.add_attack_range(0.25)
				player.stats.add_damage(3.0)
		"overclock_paste":
			if player.stats:
				player.stats.add_attack_speed(0.3)
				player.stats.add_damage(4.0)
		"cryo_core":
			if player.stats:
				player.stats.add_damage(6.0)
		"surge_coil":
			if player.stats:
				player.stats.add_damage(8.0)
				player.stats.add_attack_range(0.2)
		"quantum_heart":
			var qh = player.get_node_or_null("HealthComponent")
			if qh:
				qh.max_health += 150
				qh.heal(150)
				qh.health_changed.emit(qh.current_health)
			if player.stats:
				player.stats.add_damage(10.0)
				player.stats.add_move_speed(0.2)
		"vampiric_crown":
			if player.stats:
				player.stats.add_damage(12.0)
				player.stats.add_attack_speed(0.3)
		"electric_guitar", "interlude", "nunchaku", "lucky_horseshoe", "critical_hit", "vampire_fang", "blood_chip":
			pass

static func _item_count(player: Node, item_id: String) -> int:
	if player == null or not is_instance_valid(player):
		return 0
	if player.has_method("item_count"):
		return maxi(0, int(player.call("item_count", item_id)))
	var items = player.get("items")
	if items is Dictionary:
		return maxi(0, int(items.get(item_id, 0)))
	return 0

static func _random_float(rng: Variant) -> float:
	if rng != null:
		if rng.has_method("next_float"):
			return float(rng.call("next_float"))
		if rng.has_method("randf"):
			return float(rng.call("randf"))
	return randf()

static func _random_index(size: int, rng: Variant) -> int:
	if size <= 1:
		return 0
	if rng != null:
		if rng.has_method("next_int"):
			return clampi(int(rng.call("next_int", 0, size - 1)), 0, size - 1)
		if rng.has_method("randi_range"):
			return clampi(int(rng.call("randi_range", 0, size - 1)), 0, size - 1)
		if rng.has_method("randi"):
			return absi(int(rng.call("randi"))) % size
	return randi() % size

static func _strip_color_tags(text: String) -> String:
	var regex := RegEx.new()
	regex.compile("\\[/?color[^\\]]*\\]")
	return regex.sub(text, "", true)
