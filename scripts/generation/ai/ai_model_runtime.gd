extends RefCounted

## Детерминированный inference компактных обученных моделей на GDScript.
##
## Веса создаются офлайн: tools/export_training_data.gd + tools/train_ai_models.py.
## Во время игры читается только data/generation/ai_models.json. Никаких
## обращений к сети, глобального RNG и зависимостей от autoload.
##
## Модели:
##   structure — conditional latent decoder (6 -> 16 -> 16 -> 3, sigmoid);
##   shape     — room shape classifier (10 -> 16 -> 16 -> 8, softmax);
##   tile      — block obstacle density (10 -> 16 -> 16 -> 1, sigmoid);
##   enemy     — placement policy (8 -> 8 -> 4 -> 1, sigmoid).
##
## Производительность: при загрузке веса разворачиваются в плоские
## PackedFloat32Array (row-major) — это убирает Variant-оверхед на каждый
## доступ к весу в горячем цикле. Для enemy-модели (самый горячий путь,
## вызов на каждую свободную клетку комнаты) есть отдельный развёрнутый
## проход без словарей слоёв и временных массивов.

const Loader = preload("res://scripts/generation/engine/generation_data_loader.gd")

const MODEL_PATH: String = "res://data/generation/ai_models.json"

static var _models: Dictionary = {}
static var _loaded: bool = false
static var _metadata: Dictionary = {}
static var _enemy_ready: bool = false
# Блоки 4×4 для вычисления полносвязных слоёв в нативных операциях Godot.
static var _a00: Projection
static var _a01: Projection
static var _a10: Projection
static var _a11: Projection
static var _b0: Vector4
static var _b1: Vector4
static var _c0: Projection
static var _c1: Projection
static var _b2: Vector4
static var _readout: Vector4
static var _bias: float

static func is_available() -> bool:
	_load()
	return not _models.is_empty()

static func metadata() -> Dictionary:
	_load()
	return _metadata.duplicate(true)

static func model_names() -> Array:
	_load()
	return _models.keys()

static func reload() -> void:
	_models.clear()
	_metadata.clear()
	_loaded = false
	_load()

static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	_enemy_ready = false
	var data: Dictionary = Loader.load_json(MODEL_PATH)
	if data.is_empty():
		push_warning("AI models not found at %s; run tools/train_ai_models.py" % MODEL_PATH)
		return
	var source: Variant = data.get("models", {})
	if not (source is Dictionary):
		return
	for name in source:
		var entry: Variant = source[name]
		if not (entry is Dictionary):
			continue
		var layer_data: Variant = entry.get("layers", [])
		if not (layer_data is Array) or (layer_data as Array).is_empty():
			continue
		if not _valid_layers(layer_data):
			push_warning("Invalid model layers: %s" % name)
			continue
		var flat_layers: Array = []
		for layer_variant in layer_data:
			if not (layer_variant is Dictionary):
				continue
			var layer: Dictionary = layer_variant
			var weights: Array = layer.get("w", [])
			var biases: Array = layer.get("b", [])
			var out_size: int = biases.size()
			var in_size: int = 0
			if out_size > 0 and not weights.is_empty() and (weights[0] is Array):
				in_size = (weights[0] as Array).size()
			var flat_w := PackedFloat32Array()
			flat_w.resize(out_size * in_size)
			for r in range(out_size):
				var row: Array = weights[r]
				var base: int = r * in_size
				for c in range(in_size):
					flat_w[base + c] = float(row[c])
			var flat_b := PackedFloat32Array()
			flat_b.resize(out_size)
			for r in range(out_size):
				flat_b[r] = float(biases[r])
			flat_layers.append({
				"w": flat_w,
				"b": flat_b,
				"in": in_size,
				"out": out_size,
				"activation": String(layer.get("activation", "relu"))
			})
		if not flat_layers.is_empty():
			_models[String(name)] = flat_layers
			if String(name) == "enemy":
				_cache_enemy(flat_layers)
	_metadata = data.get("metadata", data.get("meta", {}))

static func _valid_layers(layers: Array) -> bool:
	var previous := 0
	for layer in layers:
		if not layer is Dictionary or not layer.get("w") is Array or not layer.get("b") is Array:
			return false
		var w: Array = layer["w"]
		var b: Array = layer["b"]
		if w.size() != b.size() or w.is_empty():
			return false
		for i in w.size():
			if not w[i] is Array or w[i].is_empty() or not _finite_number(b[i]):
				return false
			if previous == 0:
				previous = w[i].size()
			if w[i].size() != previous:
				return false
			for value in w[i]:
				if not _finite_number(value):
					return false
		previous = b.size()
	return true

static func _finite_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)

## Развёрнутый enemy-проход допустим только для ожидаемой архитектуры
## 8 -> 8 -> 4 -> 1 с relu/relu/sigmoid.
static func _cache_enemy(layers: Array) -> void:
	if layers.size() != 3:
		return
	var l1: Dictionary = layers[0]
	var l2: Dictionary = layers[1]
	var l3: Dictionary = layers[2]
	if int(l1["in"]) != 8 or int(l1["out"]) != 8:
		return
	if int(l2["in"]) != 8 or int(l2["out"]) != 4:
		return
	if int(l3["in"]) != 4 or int(l3["out"]) != 1:
		return
	if String(l1["activation"]) != "relu" or String(l2["activation"]) != "relu" or String(l3["activation"]) != "sigmoid":
		return
	_a00 = _matrix(l1.w,0)
	_a01 = _matrix(l1.w,4)
	_a10 = _matrix(l1.w,32)
	_a11 = _matrix(l1.w,36)
	_b0 = _four(l1.b,0)
	_b1 = _four(l1.b,4)
	_c0 = _matrix(l2.w,0)
	_c1 = _matrix(l2.w,4)
	_b2 = _four(l2.b,0)
	_readout = _four(l3.w,0)
	_bias = l3.b[0]
	_enemy_ready = true

static func _four(values: PackedFloat32Array, i: int) -> Vector4:
	return Vector4(values[i],values[i+1],values[i+2],values[i+3])

static func _matrix(w: PackedFloat32Array, i: int) -> Projection:
	# Файл модели хранит строки длины 8, конструктор Projection получает столбцы.
	return Projection(
		Vector4(w[i],w[i+8],w[i+16],w[i+24]),
		Vector4(w[i+1],w[i+9],w[i+17],w[i+25]),
		Vector4(w[i+2],w[i+10],w[i+18],w[i+26]),
		Vector4(w[i+3],w[i+11],w[i+19],w[i+27]))

static func input_size(model_name: String) -> int:
	_load()
	if not _models.has(model_name):
		return 0
	var layers: Array = _models[model_name]
	if layers.is_empty():
		return 0
	return int(layers[0]["in"])

static func output_size(model_name: String) -> int:
	_load()
	if not _models.has(model_name):
		return 0
	var layers: Array = _models[model_name]
	if layers.is_empty():
		return 0
	return int(layers[layers.size() - 1]["out"])

## Прямой проход. input — плоский массив чисел.
## Возвращает выход последнего слоя; для tile-модели это логиты/вероятности.
static func forward(model_name: String, input: Array) -> PackedFloat32Array:
	var input_packed := PackedFloat32Array()
	input_packed.resize(input.size())
	for i in range(input.size()):
		input_packed[i] = float(input[i])
	return forward_packed(model_name, input_packed)

## Оптимизированный проход с уже упакованным входом (горячий путь).
static func forward_packed(model_name: String, input: PackedFloat32Array) -> PackedFloat32Array:
	_load()
	if not _models.has(model_name):
		return PackedFloat32Array()
	var layers: Array = _models[model_name]
	if layers.is_empty() or input.size() != int(layers[0]["in"]):
		return PackedFloat32Array()
	var values: PackedFloat32Array = input
	for layer_index in range(layers.size()):
		var layer: Dictionary = layers[layer_index]
		var w: PackedFloat32Array = layer["w"]
		var b: PackedFloat32Array = layer["b"]
		var in_size: int = int(layer["in"])
		var out_size: int = int(layer["out"])
		var activation: String = String(layer["activation"])
		var use_relu: bool = activation == "relu"
		var use_sigmoid: bool = activation == "sigmoid"
		var result := PackedFloat32Array()
		result.resize(out_size)
		for r in range(out_size):
			var base: int = r * in_size
			var sum_value: float = b[r]
			for c in range(in_size):
				sum_value += w[base + c] * values[c]
			if use_relu:
				result[r] = maxf(0.0, sum_value)
			elif use_sigmoid:
				if sum_value >= 0.0:
					result[r] = 1.0 / (1.0 + exp(-sum_value))
				else:
					var e: float = exp(sum_value)
					result[r] = e / (1.0 + e)
			else:
				# linear / softmax (softmax нормализуется отдельно)
				result[r] = sum_value
		values = result
	return values

## Быстрый проход enemy-модели: сигмоида на выходе, без словарей слоёв и
## временных PackedFloat32Array. Используется на каждую свободную клетку.
static func forward_enemy_score(input: PackedFloat32Array) -> float:
	_load()
	if not _enemy_ready or input.size() != 8:
		var fallback: PackedFloat32Array = forward_packed("enemy", input)
		return clampf(float(fallback[0]), 0.0, 1.0) if fallback.size() == 1 else 0.0
	var x := Vector4(input[0],input[1],input[2],input[3])
	var y := Vector4(input[4],input[5],input[6],input[7])
	var low := (_a00*x + _a01*y + _b0).max(Vector4.ZERO)
	var high := (_a10*x + _a11*y + _b1).max(Vector4.ZERO)
	var hidden := (_c0*low + _c1*high + _b2).max(Vector4.ZERO)
	var output := _bias + _readout.dot(hidden)
	if output >= 0.0:
		return 1.0 / (1.0 + exp(-output))
	var e := exp(output)
	return e / (1.0 + e)

static func forward_softmax(model_name: String, input: Array) -> PackedFloat32Array:
	var input_packed := PackedFloat32Array()
	input_packed.resize(input.size())
	for i in range(input.size()):
		input_packed[i] = float(input[i])
	return forward_softmax_packed(model_name, input_packed)

## Softmax нормализует логиты последнего слоя с активацией softmax.
static func forward_softmax_packed(model_name: String, input: PackedFloat32Array) -> PackedFloat32Array:
	_load()
	var raw: PackedFloat32Array = forward_packed(model_name, input)
	if raw.is_empty():
		return raw
	var layers: Array = _models.get(model_name, [])
	if layers.is_empty():
		return raw
	var last: Dictionary = layers[layers.size() - 1]
	if String(last.get("activation", "")) != "softmax":
		return raw
	var max_value: float = raw[0]
	for i in range(1, raw.size()):
		max_value = maxf(max_value, raw[i])
	var total: float = 0.0
	for i in range(raw.size()):
		raw[i] = exp(raw[i] - max_value)
		total += raw[i]
	if total > 0.0:
		for i in range(raw.size()):
			raw[i] /= total
	return raw
