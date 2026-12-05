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
static var _enemy_w1: PackedFloat32Array = PackedFloat32Array()
static var _enemy_b1: PackedFloat32Array = PackedFloat32Array()
static var _enemy_w2: PackedFloat32Array = PackedFloat32Array()
static var _enemy_b2: PackedFloat32Array = PackedFloat32Array()
static var _enemy_w3: PackedFloat32Array = PackedFloat32Array()
static var _enemy_b3: PackedFloat32Array = PackedFloat32Array()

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
	_enemy_w1 = l1["w"]
	_enemy_b1 = l1["b"]
	_enemy_w2 = l2["w"]
	_enemy_b2 = l2["b"]
	_enemy_w3 = l3["w"]
	_enemy_b3 = l3["b"]
	_enemy_ready = true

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
	if not _enemy_ready or input.size() < 8:
		var fallback: PackedFloat32Array = forward_packed("enemy", input)
		return clampf(float(fallback[0]), 0.0, 1.0) if fallback.size() == 1 else 0.0
	var x0 := input[0]
	var x1 := input[1]
	var x2 := input[2]
	var x3 := input[3]
	var x4 := input[4]
	var x5 := input[5]
	var x6 := input[6]
	var x7 := input[7]
	var w := _enemy_w1
	var b := _enemy_b1
	var h0 := maxf(0.0, b[0] + w[0] * x0 + w[1] * x1 + w[2] * x2 + w[3] * x3 + w[4] * x4 + w[5] * x5 + w[6] * x6 + w[7] * x7)
	var h1 := maxf(0.0, b[1] + w[8] * x0 + w[9] * x1 + w[10] * x2 + w[11] * x3 + w[12] * x4 + w[13] * x5 + w[14] * x6 + w[15] * x7)
	var h2 := maxf(0.0, b[2] + w[16] * x0 + w[17] * x1 + w[18] * x2 + w[19] * x3 + w[20] * x4 + w[21] * x5 + w[22] * x6 + w[23] * x7)
	var h3 := maxf(0.0, b[3] + w[24] * x0 + w[25] * x1 + w[26] * x2 + w[27] * x3 + w[28] * x4 + w[29] * x5 + w[30] * x6 + w[31] * x7)
	var h4 := maxf(0.0, b[4] + w[32] * x0 + w[33] * x1 + w[34] * x2 + w[35] * x3 + w[36] * x4 + w[37] * x5 + w[38] * x6 + w[39] * x7)
	var h5 := maxf(0.0, b[5] + w[40] * x0 + w[41] * x1 + w[42] * x2 + w[43] * x3 + w[44] * x4 + w[45] * x5 + w[46] * x6 + w[47] * x7)
	var h6 := maxf(0.0, b[6] + w[48] * x0 + w[49] * x1 + w[50] * x2 + w[51] * x3 + w[52] * x4 + w[53] * x5 + w[54] * x6 + w[55] * x7)
	var h7 := maxf(0.0, b[7] + w[56] * x0 + w[57] * x1 + w[58] * x2 + w[59] * x3 + w[60] * x4 + w[61] * x5 + w[62] * x6 + w[63] * x7)
	w = _enemy_w2
	b = _enemy_b2
	var y0 := maxf(0.0, b[0] + w[0] * h0 + w[1] * h1 + w[2] * h2 + w[3] * h3 + w[4] * h4 + w[5] * h5 + w[6] * h6 + w[7] * h7)
	var y1 := maxf(0.0, b[1] + w[8] * h0 + w[9] * h1 + w[10] * h2 + w[11] * h3 + w[12] * h4 + w[13] * h5 + w[14] * h6 + w[15] * h7)
	var y2 := maxf(0.0, b[2] + w[16] * h0 + w[17] * h1 + w[18] * h2 + w[19] * h3 + w[20] * h4 + w[21] * h5 + w[22] * h6 + w[23] * h7)
	var y3 := maxf(0.0, b[3] + w[24] * h0 + w[25] * h1 + w[26] * h2 + w[27] * h3 + w[28] * h4 + w[29] * h5 + w[30] * h6 + w[31] * h7)
	w = _enemy_w3
	b = _enemy_b3
	var output := b[0] + w[0] * y0 + w[1] * y1 + w[2] * y2 + w[3] * y3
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
