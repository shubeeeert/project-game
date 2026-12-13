extends "res://scripts/generation/interior/teacher_interior_generator.gd"

## ИИ-генератор интерьера для комнат любой формы.
##
## Базовая раскладка (стены формы, двери, пьедесталы, связность) строится
## детерминированным учителем. Затем обученная модель `tile` предсказывает
## плотность препятствий отдельно для каждого занятого блока 13x7: у большой
## комнаты до четырёх независимых предсказаний, у L-комнаты — три.
## Логическая расстановка и проверка проходимости остаются за ObstacleLayout.
##
## Модель получает 10 признаков блока (тип комнаты, маска дверей, сложность,
## форма, индекс блока, число блоков, класс плотности, латент и этаж) и выдаёт
## одно число [0,1]. Оно переводится в 0..10 препятствий на блок, поэтому в
## одной комнате могут встретиться и пустой, и плотно заставленный блок.
## При отсутствии весов используется раскладка учителя.

const Runtime = preload("res://scripts/generation/ai/ai_model_runtime.gd")

const MODEL_NAME := "tile"
const FEATURE_COUNT := 10
const MAX_BLOCK_OBSTACLES := 10

func algorithm_id() -> String:
	return "ai_tile_model"

func generate(input: Dictionary) -> Dictionary:
	# Базовая геометрия и метаданные строятся учителем; шаг раскладки
	# переопределён ниже, поэтому двойной генерации и очистки нет.
	return super.generate(input)

func _layout_obstacles(grid: Array, room: Dictionary, input: Dictionary, rng: RefCounted) -> void:
	var room_type := String(room.get("type", "NORMAL"))
	if room_type != "NORMAL" or not _model_available() or rng == null:
		super._layout_obstacles(grid, room, input, rng)
		room["ai_interior"] = {
			"model": "block_density",
			"blocks": 0,
			"obstacles": 0,
			"hazards": 0,
			"available": false
		}
		return
	var tuning: Dictionary = input.get("tuning", {})
	var difficulty := float(tuning.get("difficulty", 1.0))
	var block_targets: Array = _infer_blocks(room, difficulty)
	if block_targets.is_empty():
		super._layout_obstacles(grid, room, input, rng)
		room["ai_interior"] = {
			"model": "block_density",
			"blocks": 0,
			"obstacles": 0,
			"hazards": 0,
			"available": false
		}
		return
	var stats: Dictionary = ObstacleLayout.apply(grid, room, block_targets, rng)
	room["layout_blocks"] = block_targets
	room["layout_algorithm"] = "ai_layout"
	room["teacher_layout"] = stats
	room["ai_interior"] = {
		"model": "block_density",
		"blocks": block_targets.size(),
		"obstacles": int(stats.get("obstacles", 0)),
		"hazards": int(stats.get("hazards", 0)),
		"doorway_repairs": int(stats.get("repairs", 0)),
		"available": true
	}
	if not room.get("tags", []).has("ai_generated"):
		room["tags"].append("ai_generated")

func _model_available() -> bool:
	return Runtime.is_available() \
		and Runtime.input_size(MODEL_NAME) == FEATURE_COUNT \
		and Runtime.output_size(MODEL_NAME) == 1

# ============================================================
# ВЫВОД МОДЕЛИ (один вызов на занятый блок, максимум 4)
# ============================================================
func _infer_blocks(room: Dictionary, difficulty: float) -> Array:
	var blocks: Array = RoomShape.blocks(room)
	if blocks.is_empty():
		return []
	var latent: Array = room.get("layout_latent", room.get("shape_latent", []))
	var density_class := clampi(int(room.get("layout_density_class", 2)), 0, 4)
	var shape_class := RoomShape.shape_class(room)
	var mask := RoomShape.door_mask(room)
	var type_index: int = Types.ROOM_TYPES.find(String(room.get("type", "NORMAL")))
	if type_index < 0:
		type_index = 1
	var floor_index := int(room.get("floor_index", 1))
	var count: int = blocks.size()
	var result: Array = []
	for i in range(count):
		var block: Vector2i = blocks[i]
		# Каждый блок многоблочной комнаты получает собственную координату латента
		# и собственный класс плотности (совпадает с ObstacleLayout и train_ai_models.py).
		var latent_value: float = float(latent[1]) if latent.size() > 1 else 0.5
		var block_density_class: int = density_class
		if i > 0 and not latent.is_empty():
			latent_value = float(latent[(i + 1) % latent.size()])
			block_density_class = clampi(int(latent_value * 5.0), 0, 4)
		var features: Array = [
			float(type_index) / 10.0,
			float(mask) / 15.0,
			clampf(difficulty / 3.0, 0.0, 1.0),
			float(shape_class) / 8.0,
			float(i) / float(maxi(count - 1, 1)),
			float(count) / 4.0,
			float(block_density_class) / 4.0,
			latent_value,
			clampf(float(floor_index) / 4.0, 0.0, 1.0),
			1.0 if count > 1 else 0.0
		]
		var output: PackedFloat32Array = Runtime.forward(MODEL_NAME, features)
		var density: float = clampf(float(output[0]), 0.0, 1.0) if output.size() == 1 else 0.4
		var target := clampi(int(round(density * float(MAX_BLOCK_OBSTACLES))), 0, MAX_BLOCK_OBSTACLES)
		result.append({
			"bx": block.x,
			"by": block.y,
			"class": ObstacleLayout.class_for_target(target),
			"target": target
		})
	return result
