class_name HealthComponent
extends Node

signal health_changed(new_health: int)
signal damage_taken(amount: int)
signal died()

@export var max_health: int = 100
@export var invincibility_duration: float = 0.5

## Режим инструментов разработчика: урон полностью игнорируется.
var invincible: bool = false

var current_health: int
var _is_dead: bool = false
var _invincibility_timer: float = 0.0

func _ready() -> void:
	current_health = max_health
	set_physics_process(false)

func _physics_process(delta: float) -> void:
	_invincibility_timer = maxf(0.0,_invincibility_timer-delta)
	if _invincibility_timer <= 0.0:
		set_physics_process(false)

func take_damage(amount: int, ignore_invincibility: bool = false, grant_invincibility: bool = true) -> bool:
	if _is_dead or amount <= 0 or invincible:
		return false
	if _invincibility_timer > 0 and not ignore_invincibility:
		return false
	
	# Обработчики попаданий могут запустить новое попадание или лечение.
	# Фиксируем смерть и защиту до вызова внешних обработчиков.
	var applied := mini(amount,current_health)
	current_health -= applied
	var fatal := current_health <= 0
	_is_dead = fatal
	if grant_invincibility and not fatal:
		self.grant_invincibility(invincibility_duration)
	health_changed.emit(current_health)
	damage_taken.emit(applied)
	if fatal:
		died.emit()
	return fatal

## Выдать кадры неуязвимости (например, после рывка ветра).
func grant_invincibility(duration: float) -> void:
	if duration > _invincibility_timer:
		_invincibility_timer = duration
		set_physics_process(true)


func heal(amount: int) -> void:
	if amount <= 0 or _is_dead or current_health >= max_health:
		return
	current_health = min(max_health, current_health + amount)
	health_changed.emit(current_health)

func is_dead() -> bool:
	return _is_dead

## Клиентское зеркало: значения приходят от хоста без сигнала смерти.
func set_network_state(value: int, max_value: int, dead: bool) -> void:
	if current_health == value and max_health == max_value and _is_dead == dead:
		return
	if max_value > 0:
		max_health = max_value
	current_health = clampi(value, 0, max_health)
	_is_dead = dead
	health_changed.emit(current_health)

func reset_health() -> void:
	_is_dead = false
	current_health = max_health
	_invincibility_timer = 0.0
	health_changed.emit(current_health)
