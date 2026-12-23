class_name HurtboxComponent
extends Area2D

signal damage_taken(damage: int, hitbox: HitboxComponent, was_fatal: bool)

@export var health_component: HealthComponent
@export var damage_multiplier: float = 1.0
@export var repeat_damage_interval: float = 0.7

var _tracked_hitboxes: Dictionary = {}

func _ready() -> void:
	set_physics_process(false)
	area_entered.connect(_on_area_entered)
	area_exited.connect(_on_area_exited)

func _on_area_entered(area: Area2D) -> void:
	var hitbox := area as HitboxComponent
	if not hitbox or _tracked_hitboxes.has(hitbox):
		return
	var source := hitbox.owner
	if source and owner:
		if source == owner:
			return
		for team in [&"enemy",&"player"]:
			if source.is_in_group(team) and owner.is_in_group(team):
				return
	var net := get_node_or_null("/root/NetworkManager")
	if net and net.is_client():
		return
	_tracked_hitboxes[hitbox] = repeat_damage_interval
	set_physics_process(true)
	_apply_damage(hitbox)

func _on_area_exited(area: Area2D) -> void:
	_tracked_hitboxes.erase(area)
	if _tracked_hitboxes.is_empty():
		set_physics_process(false)

func _physics_process(delta: float) -> void:
	for hitbox in _tracked_hitboxes.keys():
		if not monitoring or not is_instance_valid(hitbox) or hitbox.is_queued_for_deletion():
			_tracked_hitboxes.erase(hitbox)
			continue
		_tracked_hitboxes[hitbox] -= delta
		if _tracked_hitboxes[hitbox] > 0:
			continue
		if not hitbox.monitorable or not overlaps_area(hitbox):
			_tracked_hitboxes.erase(hitbox)
			continue
		_tracked_hitboxes[hitbox] = repeat_damage_interval
		_apply_damage(hitbox)
	if _tracked_hitboxes.is_empty():
		set_physics_process(false)

func _apply_damage(hitbox: HitboxComponent) -> void:
	if not health_component:
		return
	var amount := int(hitbox.damage * damage_multiplier)
	var before := health_component.current_health
	var fatal := health_component.take_damage(amount)
	# Защищённое попадание не вызывает оглушение, звук и отбрасывание.
	if fatal or health_component.current_health < before:
		damage_taken.emit(mini(before,amount),hitbox,fatal)
