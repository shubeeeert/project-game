extends RefCounted

## Размещение врагов по обученной политике `enemy`.
##
## Ограничения (бюджет, безопасная зона входа, достижимость, лимиты типов)
## остаются в исходном EntityPlacer — ИИ заменяет только порядок выбора
## клеток. Поэтому те же самые проверки сущностей продолжают работать.

const EntityPlacer = preload("res://scripts/generation/entities/entity_placer.gd")
const AICellPicker = preload("res://scripts/generation/ai/ai_cell_picker.gd")

static func populate(room: Dictionary, floor_index: int, config: Dictionary, tuning: Dictionary, rng: RefCounted, pools: RefCounted, depth: int) -> Dictionary:
	# Один расчёт проходимости и зон безопасности для бюджета и модели.
	return EntityPlacer.populate(room, floor_index, config, tuning, rng, pools, depth, AICellPicker.build)
