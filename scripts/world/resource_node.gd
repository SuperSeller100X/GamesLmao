extends Area3D

var display_name := "Resource"
var item_name := "Stone"
var depleted := false
var _uses := 1


func interact(world) -> String:
	if depleted:
		return "Nothing useful remains."
	if item_name == "Cabin Supplies":
		var gathered := 0
		for item in ["Firewood", "Water", "Bandage", "Berries"]:
			if world.inventory.add_item(item):
				gathered += 1
		depleted = true
		return "You search the abandoned cabin and recover supplies."
	if world.inventory.add_item(item_name):
		depleted = true
		queue_free()
		return "Gathered " + item_name + "."
	return "Your pack is full."
