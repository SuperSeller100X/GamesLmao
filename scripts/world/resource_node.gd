extends Area3D

var display_name := "Resource"
var item_name := "Stone"
var depleted := false
var _uses := 1


func interact(world) -> String:
	if item_name == "Water Source":
		world.survival.drink_from_creek()
		return "You drink from the creek. Find a fire to warm up if the rain chills you."
	if depleted:
		return "Nothing useful remains."
	if item_name == "Cabin Supplies":
		var supplies := ["Firewood", "Water", "Bandage", "Berries"]
		if world.inventory.total_items() + supplies.size() > world.inventory.CAPACITY:
			return "Your pack is too full to carry the cabin supplies."
		for item in supplies:
			world.inventory.add_item(item)
		depleted = true
		return "You search the abandoned cabin and recover supplies."
	if world.inventory.add_item(item_name):
		depleted = true
		queue_free()
		return "Gathered " + item_name + "."
	return "Your pack is full."
