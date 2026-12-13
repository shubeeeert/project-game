extends RefCounted

## Детерминированный учитель формы комнаты. Используется офлайн при экспорте
## обучающей выборки, а также как прозрачный fallback, если shape-модель
## недоступна. Форма выбирается из латентного вектора z (4 значения из RNG),
## поэтому обученная модель может выучить это отображение.

const Types = preload("res://scripts/generation/core/generation_types.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")

## Сколько признаков получает shape-модель. Порядок должен совпадать
## с tools/train_ai_models.py.
const FEATURE_COUNT: int = 10

static func assign(floor_data: Dictionary, _config: Dictionary, tuning: Dictionary, rng: RefCounted) -> Dictionary:
	var rooms: Dictionary = floor_data.get("rooms", {})
	var floor_index := int(floor_data.get("floor_index", 1))
	var difficulty := float(tuning.get("difficulty", 1.0))
	var depths: Dictionary = floor_data.get("metadata", {}).get("depths", {})
	var ids: Array = floor_data.get("room_order", rooms.keys())
	if ids.is_empty():
		ids = rooms.keys()
	ids.sort()
	var counts: Dictionary = {}
	for room_id in ids:
		if not rooms.has(room_id):
			continue
		var room: Dictionary = rooms[room_id]
		var room_type := String(room.get("type", "NORMAL"))
		var degree := _degree(floor_data, String(room_id))
		var latent: Array = []
		for i in range(4):
			latent.append(rng.next_float())
		room["shape_latent"] = latent.duplicate()
		room["layout_latent"] = latent.duplicate()
		room["layout_density_class"] = density_class(latent)
		var class_index := 0
		if room_type == "NORMAL":
			class_index = teacher_class(latent, int(depths.get(room_id, 0)), floor_index)
		var shape := RoomShape.from_class(class_index)
		Types.apply_shape(room, String(shape["shape"]), int(shape["orientation"]))
		room["shape_class"] = class_index
		room["shape_features"] = features(
			floor_index, difficulty, room_type, degree,
			int(depths.get(room_id, 0)), latent
		)
		var shape_name := String(shape["shape"])
		counts[shape_name] = int(counts.get(shape_name, 0)) + 1
	floor_data["metadata"]["shape_counts"] = counts
	floor_data["metadata"]["shape_algorithm"] = "teacher_shape"
	return floor_data

static func features(floor_index: int, difficulty: float, room_type: String, degree: int, depth: int, latent: Array) -> Array:
	var type_index: int = Types.ROOM_TYPES.find(room_type)
	if type_index < 0:
		type_index = 1
	var result: Array = [
		clampf(float(floor_index) / 4.0, 0.0, 1.0),
		clampf(difficulty / 3.0, 0.0, 1.0),
		float(type_index) / 10.0,
		clampf(float(degree) / 4.0, 0.0, 1.0),
		clampf(float(depth) / 20.0, 0.0, 1.0)
	]
	for i in range(4):
		result.append(float(latent[i]) if i < latent.size() else 0.0)
	# Признак «форма назначена моделью/учителем, латент доступен». Держит
	# размерность 10 и отделяет обычные комнаты от спецкомнат без формы.
	result.append(1.0)
	return result

static func teacher_class(latent: Array, depth: int, floor_index: int) -> int:
	var roll := float(latent[0]) if latent.size() > 0 else 0.0
	var theme := ((maxi(1, floor_index) - 1) % 3) + 1
	var big_share := clampf(0.14 + float(depth) * 0.006, 0.14, 0.24)
	var long_share := 0.20
	var l_share := 0.18
	if theme == 2:
		# Этаж 2 («Материнская плата»): длинные шины данных и Г-образные дорожки.
		big_share = clampf(0.14 + float(depth) * 0.004, 0.14, 0.18)
		long_share = 0.34
		l_share = 0.24
	elif theme == 3:
		# Этаж 3 («Рабочий стол»): просторные окна приложений и L-панели.
		big_share = clampf(0.28 + float(depth) * 0.008, 0.28, 0.36)
		long_share = 0.18
		l_share = 0.24
	var normal_share := maxf(0.20, 1.0 - big_share - long_share - l_share)
	if roll < normal_share:
		return 0
	if roll < normal_share + long_share:
		var vertical := float(latent[2]) if latent.size() > 2 else 0.0
		return 3 if vertical >= 0.5 else 2
	if roll < normal_share + long_share + l_share:
		var oriented := float(latent[3]) if latent.size() > 3 else 0.0
		return 4 + clampi(int(oriented * 4.0), 0, 3)
	return 1

static func density_class(latent: Array) -> int:
	var value := float(latent[1]) if latent.size() > 1 else 0.5
	return clampi(int(value * 5.0), 0, 4)

static func _degree(floor_data: Dictionary, room_id: String) -> int:
	var count := 0
	for edge in floor_data.get("edges", []):
		if String(edge.get("from", "")) == room_id or String(edge.get("to", "")) == room_id:
			count += 1
	return count
