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
	fatigue = minf(100.0, fatigue + (0.018 if stamina < 35 else 0.009) * dt)
	stamina = minf(100.0, stamina + (0.7 if stamina >= 35 else 0.3) * dt)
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


func warm(amount: float) -> void:
	body_temperature = minf(37.0, body_temperature + amount)


func injure(name: String, damage: float) -> void:
	health = maxf(0.0, health - damage)
	injuries.append(name)
	condition_changed.emit("Injury: " + name)
