class_name Survival
extends Node

signal stats_changed(stats: Dictionary)
signal condition_changed(message: String)

var hunger := 100.0
var thirst := 100.0
var stamina := 100.0
var health := 100.0
var body_temperature := 37.0
var fatigue := 0.0
var injuries: Array[String] = []
var _tick := 0.0


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 1.0:
		return
	var dt := _tick
	_tick = 0.0
	hunger = maxf(0.0, hunger - 0.10 * dt)
	thirst = maxf(0.0, thirst - 0.17 * dt)
	if hunger < 12 or thirst < 10 or body_temperature < 35.0 or body_temperature > 39.0:
		health = maxf(0.0, health - 0.20 * dt)
	stats_changed.emit(snapshot())


func snapshot() -> Dictionary:
	return {
		"hunger": hunger,
		"thirst": thirst,
		"stamina": stamina,
		"health": health,
		"temperature": body_temperature,
		"fatigue": fatigue
	}


func consume(item: String) -> bool:
	match item.to_lower():
		"water":
			thirst = minf(100.0, thirst + 38.0)
		"berries":
			hunger = minf(100.0, hunger + 16.0)
		"cooked meat":
			hunger = minf(100.0, hunger + 42.0)
		"raw meat":
			hunger = minf(100.0, hunger + 20.0)
		"rest":
			fatigue = maxf(0.0, fatigue - 30.0)
		_:
			return false
	stats_changed.emit(snapshot())
	return true


func update_exertion(sprinting: bool, delta: float) -> void:
	if sprinting:
		stamina = maxf(0.0, stamina - 12.0 * delta)
		fatigue = minf(100.0, fatigue + 0.035 * delta)
	else:
		stamina = minf(100.0, stamina + 14.0 * delta)
		fatigue = maxf(0.0, fatigue - 0.012 * delta)


func use_bandage() -> bool:
	if health >= 100.0 and injuries.is_empty():
		return false
	health = minf(100.0, health + 35.0)
	if not injuries.is_empty():
		injuries.pop_front()
	stats_changed.emit(snapshot())
	return true


func drink_from_creek() -> void:
	thirst = minf(100.0, thirst + 28.0)
	stats_changed.emit(snapshot())


func warm(amount: float) -> void:
	body_temperature = minf(37.0, body_temperature + amount)


func injure(name: String, damage: float) -> void:
	health = maxf(0.0, health - damage)
	injuries.append(name)
	condition_changed.emit("Injury: " + name)
