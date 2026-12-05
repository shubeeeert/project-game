extends RefCounted

## Назначение формы комнаты обученной shape-моделью.
##
## Модель получает те же признаки, что и детерминированный учитель
## (floor_index, difficulty, room_type, degree, depth, z[0..3]) и выбирает
## один из 8 классов: normal, big, long-h, long-v и 4 ориентации L.
## При отсутствии модели используется teacher_shape, поэтому генерация
## остаётся детерминированной и валидной.

const Types = preload("res://scripts/generation/core/generation_types.gd")
const RoomShape = preload("res://scripts/generation/core/room_shape.gd")
const Runtime = preload("res://scripts/generation/ai/ai_model_runtime.gd")
const Teacher = preload("res://scripts/generation/floor/shape_assigner.gd")

const MODEL_NAME := "shape"
const FEATURE_COUNT := 10
const CLASS_COUNT := 8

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
	var model_ok: bool = Runtime.is_available() \
		and Runtime.input_size(MODEL_NAME) == FEATURE_COUNT \
		and Runtime.output_size(MODEL_NAME) == CLASS_COUNT
	for room_id in ids:
		if not rooms.has(room_id):
			continue
		var room: Dictionary = rooms[room_id]
		var room_type := String(room.get("type", "NORMAL"))
		var degree := Teacher._degree(floor_data, String(room_id))
		var latent: Array = []
		for i in range(4):
			latent.append(rng.next_float())
		room["shape_latent"] = latent.duplicate()
		room["layout_latent"] = latent.duplicate()
		room["layout_density_class"] = Teacher.density_class(latent)
		var class_index := 0
		if room_type == "NORMAL":
			if model_ok:
				var input := Teacher.features(
					floor_index, difficulty, room_type, degree,
					int(depths.get(room_id, 0)), latent
				)
				var output: PackedFloat32Array = Runtime.forward_softmax(MODEL_NAME, input)
				if output.size() == CLASS_COUNT:
					class_index = _argmax(output)
				else:
					class_index = Teacher.teacher_class(latent, int(depths.get(room_id, 0)), floor_index)
			else:
				class_index = Teacher.teacher_class(latent, int(depths.get(room_id, 0)), floor_index)
		var shape := RoomShape.from_class(class_index)
		Types.apply_shape(room, String(shape["shape"]), int(shape["orientation"]))
		room["shape_class"] = class_index
		room["shape_features"] = Teacher.features(
			floor_index, difficulty, room_type, degree,
			int(depths.get(room_id, 0)), latent
		)
		var shape_name := String(shape["shape"])
		counts[shape_name] = int(counts.get(shape_name, 0)) + 1
	floor_data["metadata"]["shape_counts"] = counts
	floor_data["metadata"]["shape_algorithm"] = "ai_shape" if model_ok else "teacher_shape"
	return floor_data

static func _argmax(values: PackedFloat32Array) -> int:
	var best := 0
	for i in range(1, values.size()):
		if values[i] > values[best]:
			best = i
	return best
