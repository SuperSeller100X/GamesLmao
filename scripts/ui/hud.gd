extends CanvasLayer

var world
var panel: PanelContainer
var paused := false
var inventory_open := false
var _message_label: Label
var _stats_labels: Dictionary = {}
var _crosshair: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_hud()
	world.survival.stats_changed.connect(_update_stats)
	world.survival.condition_changed.connect(show_message)
	world.inventory.changed.connect(_refresh_inventory)
	_update_stats(world.survival.snapshot())


func _process(_delta: float) -> void:
	if world and world._msg_time <= 0.0 and _message_label:
		_message_label.text = ""


func _build_hud() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# restrained, glass-dark survival readout
	var stats := VBoxContainer.new()
	stats.position = Vector2(34, 32)
	stats.add_theme_constant_override("separation", 9)
	root.add_child(stats)
	for key in ["health", "hunger", "thirst", "stamina"]:
		var row := HBoxContainer.new()
		row.custom_minimum_size.x = 245
		stats.add_child(row)
		var label := Label.new()
		label.text = key.to_upper()
		label.custom_minimum_size.x = 78
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", Color("d8ded4"))
		row.add_child(label)
		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(150, 9)
		bar.show_percentage = false
		bar.max_value = 100
		bar.add_theme_stylebox_override("background", _style(Color(0.05, 0.07, 0.06, 0.72), 4))
		bar.add_theme_stylebox_override("fill", _style(_stat_color(key), 4))
		row.add_child(bar)
		_stats_labels[key] = bar
	var temp := Label.new()
	temp.name = "Temperature"
	temp.position = Vector2(34, 132)
	temp.add_theme_font_size_override("font_size", 12)
	temp.add_theme_color_override("font_color", Color("d8ded4"))
	root.add_child(temp)
	_stats_labels["temperature_label"] = temp
	var prompt := Label.new()
	prompt.text = "WASD  MOVE     SHIFT  RUN     C  CROUCH     E  INTERACT     I  PACK     ESC  PAUSE"
	prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	prompt.offset_left = 20
	prompt.offset_bottom = -22
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.add_theme_font_size_override("font_size", 11)
	prompt.add_theme_color_override("font_color", Color(0.82, 0.85, 0.81, 0.72))
	root.add_child(prompt)
	_crosshair = Label.new()
	_crosshair.text = "+"
	_crosshair.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_crosshair.position = Vector2(-6, -12)
	_crosshair.add_theme_font_size_override("font_size", 21)
	_crosshair.add_theme_color_override("font_color", Color(0.92, 0.91, 0.82, 0.82))
	root.add_child(_crosshair)
	_message_label = Label.new()
	_message_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_message_label.position = Vector2(-220, -94)
	_message_label.custom_minimum_size.x = 440
	_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_message_label.add_theme_font_size_override("font_size", 16)
	_message_label.add_theme_color_override("font_color", Color("f0e8d4"))
	root.add_child(_message_label)
	_build_panel(root)


func _build_panel(root: Control) -> void:
	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.position = Vector2(-245, -210)
	panel.custom_minimum_size = Vector2(490, 420)
	panel.add_theme_stylebox_override("panel", _style(Color(0.055, 0.075, 0.066, 0.97), 12))
	panel.visible = false
	root.add_child(panel)


func _update_stats(stats: Dictionary) -> void:
	for key in ["health", "hunger", "thirst", "stamina"]:
		if _stats_labels.has(key):
			_stats_labels[key].value = stats[key]
	if _stats_labels.has("temperature_label"):
		_stats_labels.temperature_label.text = (
			"BODY  %.1f°C     %s" % [stats.temperature, "WET WEATHER" if world._rain else "CLEAR"]
		)


func toggle_inventory() -> void:
	inventory_open = not inventory_open
	paused = inventory_open
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	if inventory_open:
		_show_inventory()
	else:
		_hide_panel()


func toggle_pause() -> void:
	if inventory_open:
		inventory_open = false
	paused = not paused
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
	if paused:
		_show_pause()
	else:
		_hide_panel()


func _show_inventory() -> void:
	_clear_panel()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := _title("FIELD PACK")
	box.add_child(title)
	var tally := Label.new()
	tally.name = "PackList"
	tally.add_theme_font_size_override("font_size", 15)
	tally.add_theme_color_override("font_color", Color("d8ded4"))
	box.add_child(tally)
	_refresh_inventory()
	var actions := HBoxContainer.new()
	box.add_child(actions)
	for item in ["Water", "Berries", "Bandage", "Campfire"]:
		var button := Button.new()
		button.text = "USE " + item.to_upper()
		button.pressed.connect(_use_item.bind(item))
		actions.add_child(button)
	var recipe_title := Label.new()
	recipe_title.text = "CRAFTING — materials consumed on success"
	recipe_title.add_theme_color_override("font_color", Color("b6a878"))
	box.add_child(recipe_title)
	for recipe in world.inventory.recipes:
		var button := Button.new()
		button.text = "CRAFT  " + recipe
		button.pressed.connect(_craft.bind(recipe))
		box.add_child(button)
	_add_close(box)
	panel.visible = true


func _refresh_inventory() -> void:
	if not inventory_open or not is_instance_valid(panel):
		return
	var list := panel.find_child("PackList", true, false)
	if not list:
		return
	var lines := [
		"Capacity  %d / %d" % [world.inventory.total_items(), world.inventory.CAPACITY], ""
	]
	for item in world.inventory.items:
		lines.append("%s     × %d" % [item, world.inventory.items[item]])
	if lines.size() == 2:
		lines.append("Your pack is empty.")
	list.text = "\n".join(lines)


func _use_item(item: String) -> void:
	if int(world.inventory.items.get(item, 0)) <= 0:
		show_message("You don't have any " + item + ".")
		return
	match item:
		"Water", "Berries":
			if not world.survival.consume(item):
				show_message("You cannot use that right now.")
				return
		"Bandage":
			if not world.survival.use_bandage():
				show_message("You are not injured.")
				return
		"Campfire":
			if not world.deploy_campfire():
				show_message("There is no suitable place for a fire.")
				return
		_:
			show_message("That item has no use yet.")
			return
	world.inventory.remove_item(item)
	show_message("Used " + item + ".")
	_refresh_inventory()


func _craft(recipe: String) -> void:
	if world.inventory.craft(recipe):
		show_message("Crafted " + recipe + ".")
	else:
		show_message("Not enough materials for " + recipe + ".")
	_refresh_inventory()


func _show_pause() -> void:
	_clear_panel()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	box.add_child(_title("WILDERNESS"))
	var subtitle := Label.new()
	subtitle.text = "Take a moment. The forest keeps its own time."
	subtitle.add_theme_color_override("font_color", Color("c5cbbf"))
	box.add_child(subtitle)
	var quality := OptionButton.new()
	quality.add_item("Graphics: Low")
	quality.add_item("Graphics: Balanced")
	quality.add_item("Graphics: High")
	match world.graphics_quality:
		"Low":
			quality.select(0)
		"Balanced":
			quality.select(1)
		_:
			quality.select(2)
	quality.item_selected.connect(_select_graphics_quality)
	box.add_child(quality)
	var resume := Button.new()
	resume.text = "RESUME  ·  ESC"
	resume.pressed.connect(toggle_pause)
	box.add_child(resume)
	var inv := Button.new()
	inv.text = "FIELD PACK  ·  I"
	inv.pressed.connect(
		func():
			toggle_pause()
			toggle_inventory()
	)
	box.add_child(inv)
	var quit := Button.new()
	quit.text = "RETURN TO DESKTOP"
	quit.pressed.connect(func(): get_tree().quit())
	box.add_child(quit)
	panel.visible = true


func _select_graphics_quality(index: int) -> void:
	var quality: String = ["Low", "Balanced", "High"][index]
	world.set_graphics_quality(quality)
	show_message("Graphics preset: " + quality)


func show_message(text: String) -> void:
	if _message_label:
		_message_label.text = text


func _hide_panel() -> void:
	panel.visible = false


func _clear_panel() -> void:
	for child in panel.get_children():
		child.queue_free()


func _add_close(box: VBoxContainer) -> void:
	var close := Button.new()
	close.text = "CLOSE  ·  I"
	close.pressed.connect(toggle_inventory)
	box.add_child(close)


func _title(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 27)
	label.add_theme_color_override("font_color", Color("e2d2a6"))
	return label


func _style(color: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.content_margin_left = 22
	s.content_margin_right = 22
	s.content_margin_top = 20
	s.content_margin_bottom = 20
	return s


func _stat_color(key: String) -> Color:
	match key:
		"health":
			return Color("ad5e4b")
		"hunger":
			return Color("b28a51")
		"thirst":
			return Color("628e9b")
		_:
			return Color("a5ad82")
