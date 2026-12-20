class_name SurvivalInventory
extends Node

signal changed
const CAPACITY := 24
var items: Dictionary = {"Water": 1, "Berries": 2, "Firewood": 2, "Stone": 1, "Plant Fiber": 1}
var recipes := {"Campfire": {"Stone": 3, "Firewood": 4}, "Bandage": {"Plant Fiber": 3}}


func add_item(item: String, amount: int = 1) -> bool:
	if item.is_empty() or amount <= 0 or total_items() + amount > CAPACITY:
		return false
	items[item] = int(items.get(item, 0)) + amount
	changed.emit()
	return true


func remove_item(item: String, amount: int = 1) -> bool:
	if amount <= 0 or int(items.get(item, 0)) < amount:
		return false
	items[item] -= amount
	if items[item] <= 0:
		items.erase(item)
	changed.emit()
	return true


func total_items() -> int:
	var n := 0
	for count in items.values():
		n += int(count)
	return n


func craft(recipe: String) -> bool:
	if not recipes.has(recipe):
		return false
	var costs: Dictionary = recipes[recipe]
	for item in costs:
		if int(items.get(item, 0)) < int(costs[item]):
			return false
	for item in costs:
		items[item] -= int(costs[item])
		if items[item] <= 0:
			items.erase(item)
	items[recipe] = int(items.get(recipe, 0)) + 1
	changed.emit()
	return true
