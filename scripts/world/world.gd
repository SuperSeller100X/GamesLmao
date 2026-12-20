extends Node3D

const PlayerScript = preload("res://scripts/player/player.gd")
const SurvivalScript = preload("res://scripts/systems/survival.gd")
const InventoryScript = preload("res://scripts/systems/inventory.gd")
const ResourceNodeScript = preload("res://scripts/world/resource_node.gd")
var player: WildernessPlayer
var survival: Survival
var inventory: SurvivalInventory
var hud
var _time := 0.32
var _weather_timer := 0.0
var _rain := false
var _msg := ""
var _msg_time := 0.0
var _nodes: Array[Node3D] = []
var _campfires: Array[Node3D] = []
var _rng := RandomNumberGenerator.new()
var _sun: DirectionalLight3D
var _environment: WorldEnvironment


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_setup_environment()
	_generate_terrain()
	_generate_forest()
	_generate_resources()
	_build_player()
	survival = SurvivalScript.new()
	survival.name = "Survival"
	add_child(survival)
	inventory = InventoryScript.new()
	inventory.name = "Inventory"
	add_child(inventory)
	_build_hud()
	_add_landmarks()


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_time = fmod(_time + delta / 720.0, 1.0)
	_update_sky()
	_weather_timer += delta
	if _weather_timer > 190.0:
		_weather_timer = 0.0
		_rain = _rng.randf() < 0.35
		if _rain:
			show_message("A cold rain begins to fall.")
		else:
			show_message("The clouds break. The air is still damp.")
	if _rain:
		survival.body_temperature = maxf(33.0, survival.body_temperature - delta * 0.003)
	elif survival.body_temperature < 37.0:
		survival.body_temperature = minf(37.0, survival.body_temperature + delta * 0.001)
	var sheltered_by_fire := false
	for fire in _campfires:
		if (
			is_instance_valid(fire)
			and player.global_position.distance_to(fire.global_position) < 6.0
		):
			sheltered_by_fire = true
			break
	if sheltered_by_fire:
		survival.warm(delta * (0.018 if _rain else 0.012))
	if _msg_time > 0:
		_msg_time -= delta
	if player and player.global_position.y < -20:
		player.global_position = Vector3(0, 8, 0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("interact"):
		var response := player.interact()
		if not response.is_empty():
			show_message(response)
	elif event.is_action_pressed("inventory"):
		hud.toggle_inventory()
	elif event.is_action_pressed("pause"):
		hud.toggle_pause()


func _setup_environment() -> void:
	_environment = WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("456982")
	sky_mat.sky_horizon_color = Color("b8c7bf")
	sky_mat.ground_bottom_color = Color("252e2c")
	sky_mat.ground_horizon_color = Color("a6b2a8")
	sky_mat.sun_angle_max = 18.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color("a6b8b6")
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.35
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.012
	env.volumetric_fog_length = 180.0
	_environment.environment = env
	add_child(_environment)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-38, -28, 0)
	_sun.light_color = Color("fff0d8")
	_sun.light_energy = 1.4
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 100.0
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(_sun)


func _update_sky() -> void:
	var daylight := maxf(0.06, sin(_time * TAU - PI * 0.5) * 0.5 + 0.5)
	_sun.rotation_degrees = Vector3(lerpf(-90, 90, _time), -28, 0)
	_sun.light_energy = daylight * 1.65
	_sun.light_color = Color("ffb879").lerp(Color("fff5e5"), clampf(daylight * 2.0, 0.0, 1.0))
	_environment.environment.ambient_light_energy = lerpf(0.14, 0.65, daylight)


func _generate_terrain() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(320, 320)
	mesh.subdivide_width = 180
	mesh.subdivide_depth = 180
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	normals.resize(vertices.size())
	colors.resize(vertices.size())
	for i in range(vertices.size()):
		var point := vertices[i]
		point.y = _ground_height(point.x, point.z)
		vertices[i] = point
		var normal := (
			Vector3(
				_ground_height(point.x - 0.5, point.z) - _ground_height(point.x + 0.5, point.z),
				1.0,
				_ground_height(point.x, point.z - 0.5) - _ground_height(point.x, point.z + 0.5)
			)
			. normalized()
		)
		normals[i] = normal
		var ground_color := Color("56664e").lerp(
			Color("77776b"), clampf((point.y - 11.0) / 17.0, 0.0, 0.7)
		)
		if absf(point.x - 38.0) < 8.0:
			ground_color = ground_color.lerp(Color("655d4d"), 0.22)
		if normal.y < 0.82:
			ground_color = ground_color.lerp(Color("77766e"), 0.48)
		var variation := 0.96 + 0.04 * sin(point.x * 0.47 + point.z * 0.39)
		colors[i] = ground_color * variation
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var terrain := ArrayMesh.new()
	terrain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body := StaticBody3D.new()
	var terrain_visual := MeshInstance3D.new()
	terrain_visual.mesh = terrain
	var terrain_material := StandardMaterial3D.new()
	terrain_material.albedo_color = Color.WHITE
	terrain_material.vertex_color_use_as_albedo = true
	terrain_material.roughness = 1.0
	terrain_visual.material_override = terrain_material
	body.add_child(terrain_visual)
	var collision := CollisionShape3D.new()
	var collision_mesh := ConcavePolygonShape3D.new()
	collision_mesh.set_faces(terrain.get_faces())
	collision.shape = collision_mesh
	body.add_child(collision)
	add_child(body)


func _generate_forest() -> void:
	var trunk_material := _mat(Color("44372a"), 0.95)
	var leaf_colors := [Color("294538"), Color("354c3c"), Color("405542"), Color("52634a")]
	for i in range(360):
		var x := _rng.randf_range(-145, 145)
		var z := _rng.randf_range(-145, 145)
		if Vector2(x, z).length() < 13.0 or absf(x + 72) < 12:
			continue
		var height := _ground_height(x, z)
		var scale := _rng.randf_range(0.78, 1.55)
		var tree := Node3D.new()
		tree.position = Vector3(x, height, z)
		var trunk := MeshInstance3D.new()
		var trunk_mesh := CylinderMesh.new()
		trunk_mesh.top_radius = 0.14 * scale
		trunk_mesh.bottom_radius = 0.27 * scale
		trunk_mesh.height = 4.5 * scale
		trunk.mesh = trunk_mesh
		trunk.position.y = trunk_mesh.height * 0.5
		trunk.material_override = trunk_material
		tree.add_child(trunk)
		var crown := MeshInstance3D.new()
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = 2.0 * scale
		crown_mesh.height = 5.5 * scale
		crown.mesh = crown_mesh
		crown.position.y = 4.9 * scale
		crown.material_override = _mat(
			leaf_colors[_rng.randi_range(0, leaf_colors.size() - 1)], 0.92
		)
		tree.add_child(crown)
		var trunk_body := StaticBody3D.new()
		var trunk_collision := CollisionShape3D.new()
		var trunk_shape := CylinderShape3D.new()
		trunk_shape.radius = 0.26 * scale
		trunk_shape.height = 4.4 * scale
		trunk_collision.shape = trunk_shape
		trunk_collision.position.y = trunk_shape.height * 0.5
		trunk_body.add_child(trunk_collision)
		tree.add_child(trunk_body)
		add_child(tree)


func _generate_resources() -> void:
	var data := [
		{"name": "Wild berry bush", "item": "Berries", "color": Color("435b36")},
		{"name": "Fallen branch", "item": "Firewood", "color": Color("70583c")},
		{"name": "River stone", "item": "Stone", "color": Color("8a8980")},
		{"name": "Wild herbs", "item": "Plant Fiber", "color": Color("7c8a4a")}
	]
	for i in range(100):
		var x := _rng.randf_range(-75, 75)
		var z := _rng.randf_range(-75, 75)
		if Vector2(x, z).length() < 4:
			continue
		var d: Dictionary = data[i % data.size()]
		var node := Area3D.new()
		node.set_script(ResourceNodeScript)
		node.set("display_name", d.name)
		node.set("item_name", d.item)
		node.position = Vector3(x, _ground_height(x, z) + 0.35, z)
		var mesh := MeshInstance3D.new()
		var shape_mesh: Mesh
		if d.item == "Firewood":
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.12
			cylinder.bottom_radius = 0.16
			cylinder.height = 1.2
			shape_mesh = cylinder
		else:
			var sphere := SphereMesh.new()
			sphere.radius = 0.5
			sphere.height = 0.9
			shape_mesh = sphere
		mesh.mesh = shape_mesh
		mesh.material_override = _mat(d.color, 0.85)
		mesh.position.y = 0.25
		node.add_child(mesh)
		var collision := CollisionShape3D.new()
		var sphere_shape := SphereShape3D.new()
		sphere_shape.radius = 1.25
		collision.shape = sphere_shape
		node.add_child(collision)
		add_child(node)
		_nodes.append(node)


func _add_landmarks() -> void:
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10, 180)
	water.mesh = pm
	water.position = Vector3(38, 1.3, 0)
	water.rotation_degrees.y = 8
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("385d63")
	wm.metallic = 0.18
	wm.roughness = 0.16
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.albedo_color.a = 0.84
	water.material_override = wm
	add_child(water)
	var water_access := Area3D.new()
	water_access.set_script(ResourceNodeScript)
	water_access.set("display_name", "Creek bank")
	water_access.set("item_name", "Water Source")
	water_access.position = Vector3(32.0, _ground_height(32.0, 20.0) + 0.5, 20.0)
	var bank_collision := CollisionShape3D.new()
	var bank_shape := SphereShape3D.new()
	bank_shape.radius = 1.8
	bank_collision.shape = bank_shape
	water_access.add_child(bank_collision)
	add_child(water_access)
	var cabin := Node3D.new()
	cabin.position = Vector3(-26, _ground_height(-26, -18), -18)
	var wood := _mat(Color("594938"), 0.98)
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(5.5, 3.0, 4.5)
	wall.mesh = box
	wall.position.y = 1.5
	wall.material_override = wood
	cabin.add_child(wall)
	var roof := MeshInstance3D.new()
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(6.3, 2.4, 5.4)
	roof.mesh = roof_mesh
	roof.position.y = 4.0
	roof.material_override = _mat(Color("35352f"), 0.92)
	cabin.add_child(roof)
	var cabin_area := Area3D.new()
	cabin_area.position = Vector3(0, 1.0, 3.0)
	cabin_area.set_script(ResourceNodeScript)
	cabin_area.set("display_name", "Abandoned cabin")
	cabin_area.set("item_name", "Cabin Supplies")
	cabin_area.add_child(wall.duplicate())
	var cs := CollisionShape3D.new()
	var ss := SphereShape3D.new()
	ss.radius = 2.8
	cs.shape = ss
	cabin_area.add_child(cs)
	cabin.add_child(cabin_area)
	add_child(cabin)
	_add_ruined_shelter()


func _add_ruined_shelter() -> void:
	var shelter := Node3D.new()
	shelter.position = Vector3(82.0, _ground_height(82.0, -58.0), -58.0)
	var wall := MeshInstance3D.new()
	var wall_mesh := BoxMesh.new()
	wall_mesh.size = Vector3(4.2, 2.4, 3.8)
	wall.mesh = wall_mesh
	wall.position.y = 1.2
	wall.material_override = _mat(Color("514638"), 1.0)
	shelter.add_child(wall)
	var roof := MeshInstance3D.new()
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(4.8, 1.8, 4.4)
	roof.mesh = roof_mesh
	roof.position = Vector3(0.0, 3.0, 0.0)
	roof.material_override = _mat(Color("34332e"), 1.0)
	shelter.add_child(roof)
	var supplies := Area3D.new()
	supplies.set_script(ResourceNodeScript)
	supplies.set("display_name", "Ruined field shelter")
	supplies.set("item_name", "Cabin Supplies")
	supplies.position = Vector3(0.0, 1.0, 2.4)
	var range_shape := CollisionShape3D.new()
	var range_sphere := SphereShape3D.new()
	range_sphere.radius = 2.5
	range_shape.shape = range_sphere
	supplies.add_child(range_shape)
	shelter.add_child(supplies)
	add_child(shelter)


func deploy_campfire() -> bool:
	var fire := Node3D.new()
	fire.name = "Campfire"
	var spot := player.global_position - player.global_basis.z * 2.0
	spot.y = _ground_height(spot.x, spot.z)
	fire.global_position = spot
	add_child(fire)
	var rock_material := _mat(Color("716d62"), 0.9)
	for i in range(8):
		var angle := TAU * float(i) / 8.0
		var rock := MeshInstance3D.new()
		var rock_mesh := SphereMesh.new()
		rock_mesh.radius = 0.24
		rock_mesh.height = 0.28
		rock.mesh = rock_mesh
		rock.position = Vector3(cos(angle) * 0.6, 0.14, sin(angle) * 0.6)
		rock.material_override = rock_material
		fire.add_child(rock)
	var log := MeshInstance3D.new()
	var log_mesh := CylinderMesh.new()
	log_mesh.top_radius = 0.11
	log_mesh.bottom_radius = 0.11
	log_mesh.height = 1.0
	log.mesh = log_mesh
	log.rotation.z = PI * 0.5
	log.position.y = 0.18
	log.material_override = _mat(Color("503a29"), 1.0)
	fire.add_child(log)
	var ember := MeshInstance3D.new()
	var ember_mesh := SphereMesh.new()
	ember_mesh.radius = 0.22
	ember_mesh.height = 0.5
	ember.mesh = ember_mesh
	ember.position.y = 0.42
	var ember_material := StandardMaterial3D.new()
	ember_material.albedo_color = Color("ff762f")
	ember_material.emission_enabled = true
	ember_material.emission = Color("ff4a1a")
	ember_material.emission_energy_multiplier = 1.6
	ember.material_override = ember_material
	fire.add_child(ember)
	var light := OmniLight3D.new()
	light.position.y = 1.0
	light.light_color = Color("ff9a55")
	light.light_energy = 1.8
	light.omni_range = 8.0
	fire.add_child(light)
	_campfires.append(fire)
	return true


func _build_player() -> void:
	player = PlayerScript.new()
	player.name = "Player"
	player.world = self
	player.position = Vector3(0, _ground_height(0, 0) + 1.2, 0)
	add_child(player)


func _build_hud() -> void:
	hud = preload("res://scripts/ui/hud.gd").new()
	hud.world = self
	add_child(hud)


func _mat(color: Color, rough: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = rough
	return material


func _ground_height(x: float, z: float) -> float:
	var rolling_hills := (
		sin(x * 0.025 + 1.2) * 2.6 + cos(z * 0.033) * 2.0 + sin((x + z) * 0.014) * 5.0
	)
	var mountain_ridge := maxf(0.0, 1.0 - absf(x + 72.0) / 48.0) * 20.0
	var river_valley := maxf(0.0, 1.0 - absf(x - 38.0) / 13.0)
	return rolling_hills + mountain_ridge - river_valley * (5.0 + 3.0 * river_valley)


func show_message(text: String) -> void:
	_msg = text
	_msg_time = 3.2
	if hud:
		hud.show_message(text)
