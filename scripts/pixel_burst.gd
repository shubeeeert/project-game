extends Node2D

# Одна вспышка рисуется одним узлом, без отдельных таймеров для каждого пикселя.
var _bits := PackedVector3Array()
var _tint := Color.WHITE
var _life := .0
var _rate := 1.0

func launch(count: int, spread: float, color: Color, duration: float, rng: RandomNumberGenerator) -> void:
	_tint = color
	_rate = 1.0/maxf(duration,.016)
	_bits.resize(count)
	for i in count:
		var offset := Vector2.from_angle((i + rng.randf()) * TAU / count) * rng.randf_range(.45,1.0)*spread
		_bits[i] = Vector3(offset.x,offset.y,rng.randf_range(4,9))

func _process(delta: float) -> void:
	_life += delta * _rate
	if _life >= 1.0:
		queue_free()
	else:
		queue_redraw()

func _draw() -> void:
	var remain := 1.0-_life
	var distance := 1.0-remain*remain
	var shade := Color(_tint,_tint.a*remain)
	var light := shade.lightened(.42)
	for i in _bits.size():
		var bit := _bits[i]
		var extent := Vector2.ONE*ceilf(bit.z*remain)
		var pos := Vector2(bit.x,bit.y)*distance - extent*.5
		pos.y += _life*_life*12
		draw_rect(Rect2(pos.round(),extent),shade if i%2 else light)

