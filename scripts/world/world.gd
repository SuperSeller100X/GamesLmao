extends Node3D

const PlayerScript = preload("res://scripts/player/player.gd")
const SurvivalScript = preload("res://scripts/systems/survival.gd")
const InventoryScript = preload("res://scripts/systems/inventory.gd")
const ResourceNodeScript = preload("res://scripts/world/resource_node.gd")
const SKY_SHADER = preload("res://shaders/sky_atmosphere.gdshader")
const GRASS_CARD_TEXTURE = preload("res://assets/materials/grass_cards.png")
const MATERIAL_TEXTURES := {
	"forest_floor":
	[
		preload("res://assets/materials/forest_floor_albedo.png"),
		preload("res://assets/materials/forest_floor_normal.png"),
		preload("res://assets/materials/forest_floor_roughness.png")
	],
	"bark":
	[
		preload("res://assets/materials/bark_albedo.png"),
		preload("res://assets/materials/bark_normal.png"),
		preload("res://assets/materials/bark_roughness.png")
	],
	"canopy":
	[
		preload("res://assets/materials/canopy_albedo.png"),
		preload("res://assets/materials/canopy_normal.png"),
		preload("res://assets/materials/canopy_roughness.png")
	],
	"granite":
	[
		preload("res://assets/materials/granite_albedo.png"),
		preload("res://assets/materials/granite_normal.png"),
		preload("res://assets/materials/granite_roughness.png")
	],
	"weathered_wood":
	[
		preload("res://assets/materials/weathered_wood_albedo.png"),
		preload("res://assets/materials/weathered_wood_normal.png"),
		preload("res://assets/materials/weathered_wood_roughness.png")
	],
	"water":
	[
		preload("res://assets/materials/water_albedo.png"),
		preload("res://assets/materials/water_normal.png"),
		preload("res://assets/materials/water_roughness.png")
	]
}
var player: WildernessPlayer
var survival: Survival
var inventory: SurvivalInventory
var hud
var graphics_quality := "High"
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
var _sky_material: ShaderMaterial
var _water_material: StandardMaterial3D
var _grass_instances: MultiMeshInstance3D
var _foliage_materials: Array[StandardMaterial3D] = []
var _forest_instances: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_setup_environment()
	_generate_terrain()
	_generate_forest()
	_generate_understory()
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
	set_graphics_quality(graphics_quality)


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	_time = fmod(_time + delta / 720.0, 1.0)
	_update_sky()
	if _water_material:
		var offset := _water_material.uv1_offset
		offset.x = fposmod(offset.x + delta * 0.012, 1.0)
		offset.y = fposmod(offset.y + delta * 0.006, 1.0)
		_water_material.uv1_offset = offset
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
	_sky_material = ShaderMaterial.new()
	_sky_material.shader = SKY_SHADER
	sky.sky_material = _sky_material
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.04
	env.glow_enabled = true
	env.glow_intensity = 0.28
	env.ssr_enabled = true
	env.ssr_max_steps = 48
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
	if _sky_material:
		_sky_material.set_shader_parameter("day_factor", daylight)
		_sky_material.set_shader_parameter("sun_direction", _sun.global_basis.z.normalized())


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
		var tint := Color(0.88, 0.90, 0.80).lerp(
			Color(0.82, 0.80, 0.72), clampf((point.y - 11.0) / 17.0, 0.0, 0.7)
		)
		if absf(point.x - 38.0) < 8.0:
			tint = tint.lerp(Color(0.72, 0.70, 0.60), 0.25)
		if normal.y < 0.82:
			tint = tint.lerp(Color(0.76, 0.75, 0.70), 0.42)
		var variation := 0.96 + 0.04 * sin(point.x * 0.47 + point.z * 0.39)
		colors[i] = tint * variation
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var terrain := ArrayMesh.new()
	terrain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var body := StaticBody3D.new()
	var terrain_visual := MeshInstance3D.new()
	terrain_visual.mesh = terrain
	var terrain_material := _pbr_material("forest_floor", Vector3(32, 32, 32), true)
	terrain_material.vertex_color_use_as_albedo = true
	terrain_visual.material_override = terrain_material
	body.add_child(terrain_visual)
	var collision := CollisionShape3D.new()
	var collision_mesh := ConcavePolygonShape3D.new()
	collision_mesh.set_faces(terrain.get_faces())
	collision.shape = collision_mesh
	body.add_child(collision)
	add_child(body)


func _generate_forest() -> void:
	_forest_instances.clear()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.14
	trunk_mesh.bottom_radius = 0.27
	trunk_mesh.height = 4.5
	var trunk_material := _pbr_material("bark", Vector3(1.0, 5.0, 1.0))
	trunk_mesh.material = trunk_material
	var broadleaf := SphereMesh.new()
	broadleaf.radius = 2.0
	broadleaf.height = 5.5
	var conifer := CylinderMesh.new()
	conifer.top_radius = 0.04
	conifer.bottom_radius = 1.75
	conifer.height = 5.4
	var tall_canopy := CapsuleMesh.new()
	tall_canopy.radius = 1.35
	tall_canopy.height = 5.8
	var canopy_meshes: Array[Mesh] = [broadleaf, conifer, tall_canopy]
	var leaf_colors := [Color("294538"), Color("354c3c"), Color("405542"), Color("52634a")]
	_foliage_materials.clear()
	for leaf_color in leaf_colors:
		_foliage_materials.append(
			_pbr_material("canopy", Vector3(2.0, 2.0, 2.0), false, leaf_color)
		)
	var trunk_transforms: Array[Transform3D] = []
	var crown_groups: Array = []
	for group_index in range(canopy_meshes.size() * _foliage_materials.size()):
		crown_groups.append([])
	var tree_collisions := StaticBody3D.new()
	tree_collisions.name = "ForestTrunkCollisions"
	for i in range(900):
		var x := _rng.randf_range(-150.0, 150.0)
		var z := _rng.randf_range(-150.0, 150.0)
		if Vector2(x, z).length() < 12.0 or absf(x + 72.0) < 9.0:
			continue
		var ground := _ground_height(x, z)
		var scale := _rng.randf_range(0.78, 1.55)
		var angle := _rng.randf_range(0.0, TAU)
		var basis := Basis(Vector3.UP, angle).scaled(Vector3.ONE * scale)
		trunk_transforms.append(Transform3D(basis, Vector3(x, ground + 2.25 * scale, z)))
		var species := _rng.randi_range(0, canopy_meshes.size() - 1)
		var color_index := _rng.randi_range(0, _foliage_materials.size() - 1)
		var crown_height: float = [4.9, 4.9, 5.0][species]
		var crown_transform := Transform3D(basis, Vector3(x, ground + crown_height * scale, z))
		crown_groups[species * _foliage_materials.size() + color_index].append(crown_transform)
		var collision := CollisionShape3D.new()
		var trunk_shape := CylinderShape3D.new()
		trunk_shape.radius = 0.25
		trunk_shape.height = 4.4
		collision.shape = trunk_shape
		collision.scale = Vector3.ONE * scale
		collision.position = Vector3(x, ground + 2.2 * scale, z)
		tree_collisions.add_child(collision)
	var trunk_multimesh := MultiMesh.new()
	trunk_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	trunk_multimesh.mesh = trunk_mesh
	trunk_multimesh.instance_count = trunk_transforms.size()
	for index in range(trunk_transforms.size()):
		trunk_multimesh.set_instance_transform(index, trunk_transforms[index])
	var trunks := MultiMeshInstance3D.new()
	trunks.name = "InstancedTreeTrunks"
	trunks.multimesh = trunk_multimesh
	add_child(trunks)
	_forest_instances.append(trunks)
	for species in range(canopy_meshes.size()):
		for color_index in range(_foliage_materials.size()):
			var transforms: Array = crown_groups[species * _foliage_materials.size() + color_index]
			if transforms.is_empty():
				continue
			var canopy := MultiMesh.new()
			canopy.transform_format = MultiMesh.TRANSFORM_3D
			canopy.mesh = canopy_meshes[species]
			canopy.instance_count = transforms.size()
			for index in range(transforms.size()):
				canopy.set_instance_transform(index, transforms[index])
			var crowns := MultiMeshInstance3D.new()
			crowns.name = "InstancedCanopy_%d_%d" % [species, color_index]
			crowns.multimesh = canopy
			crowns.material_override = _foliage_materials[color_index]
			add_child(crowns)
			_forest_instances.append(crowns)
	add_child(tree_collisions)


func _generate_understory() -> void:
	var grass_mesh := QuadMesh.new()
	grass_mesh.size = Vector2(0.82, 1.0)
	var grass_material := StandardMaterial3D.new()
	grass_material.albedo_texture = GRASS_CARD_TEXTURE
	grass_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	grass_material.alpha_scissor_threshold = 0.42
	grass_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	grass_material.roughness = 1.0
	grass_mesh.material = grass_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = grass_mesh
	multimesh.instance_count = 1800
	var placed := 0
	while placed < multimesh.instance_count:
		var x := _rng.randf_range(-150.0, 150.0)
		var z := _rng.randf_range(-150.0, 150.0)
		if Vector2(x, z).length() < 12.0 or absf(x + 72.0) < 8.0:
			continue
		var height := _rng.randf_range(0.45, 1.15)
		var width := _rng.randf_range(0.65, 1.35)
		var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(
			Vector3(width, height, width)
		)
		var position := Vector3(x, _ground_height(x, z) + height * 0.5, z)
		multimesh.set_instance_transform(placed, Transform3D(basis, position))
		placed += 1
	_grass_instances = MultiMeshInstance3D.new()
	_grass_instances.multimesh = multimesh
	_grass_instances.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grass_instances.custom_aabb = AABB(Vector3(-160, -12, -160), Vector3(320, 48, 320))
	add_child(_grass_instances)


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
		if d.item == "Firewood":
			mesh.material_override = _pbr_material("bark", Vector3(1.0, 2.0, 1.0))
		elif d.item == "Stone":
			mesh.material_override = _pbr_material("granite", Vector3(2.0, 2.0, 2.0), true)
		else:
			mesh.material_override = _pbr_material("canopy", Vector3(1.5, 1.5, 1.5), false, d.color)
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
	_water_material = _pbr_material("water", Vector3(4.0, 30.0, 1.0), true)
	_water_material.metallic = 0.24
	_water_material.roughness = 0.12
	_water_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_water_material.albedo_color.a = 0.86
	water.material_override = _water_material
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
	var wood := _pbr_material("weathered_wood", Vector3(2.0, 2.0, 2.0))
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(5.5, 3.0, 4.5)
	wall.mesh = box
	wall.position.y = 1.5
	wall.material_override = wood
	cabin.add_child(wall)
	var door := MeshInstance3D.new()
	var door_mesh := BoxMesh.new()
	door_mesh.size = Vector3(0.95, 2.15, 0.12)
	door.mesh = door_mesh
	door.position = Vector3(0.25, 1.08, 2.29)
	door.material_override = _pbr_material(
		"weathered_wood", Vector3(1.0, 3.0, 1.0), false, Color("9a805d")
	)
	cabin.add_child(door)
	var door_handle := MeshInstance3D.new()
	var handle_mesh := SphereMesh.new()
	handle_mesh.radius = 0.045
	handle_mesh.height = 0.09
	door_handle.mesh = handle_mesh
	door_handle.position = Vector3(-0.08, 1.08, 2.38)
	var handle_material := StandardMaterial3D.new()
	handle_material.albedo_color = Color("b2a47c")
	handle_material.metallic = 0.55
	handle_material.roughness = 0.32
	door_handle.material_override = handle_material
	cabin.add_child(door_handle)
	var glass_material := StandardMaterial3D.new()
	glass_material.albedo_color = Color("526a6b")
	glass_material.metallic = 0.12
	glass_material.roughness = 0.24
	for window_x in [-1.75, 1.75]:
		var window := MeshInstance3D.new()
		var window_mesh := BoxMesh.new()
		window_mesh.size = Vector3(0.88, 0.7, 0.08)
		window.mesh = window_mesh
		window.position = Vector3(window_x, 1.95, 2.3)
		window.material_override = glass_material
		cabin.add_child(window)
		_add_box(cabin, Vector3(0.98, 0.10, 0.12), Vector3(window_x, 1.55, 2.32), wood)
		_add_box(cabin, Vector3(0.98, 0.10, 0.12), Vector3(window_x, 2.35, 2.32), wood)
		_add_box(cabin, Vector3(0.10, 0.9, 0.12), Vector3(window_x - 0.44, 1.95, 2.32), wood)
		_add_box(cabin, Vector3(0.10, 0.9, 0.12), Vector3(window_x + 0.44, 1.95, 2.32), wood)
	var roof := MeshInstance3D.new()
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(6.3, 2.4, 5.4)
	roof.mesh = roof_mesh
	roof.position.y = 4.0
	roof.material_override = _pbr_material("weathered_wood", Vector3(2.5, 2.5, 2.5))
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
	wall.material_override = _pbr_material("weathered_wood", Vector3(2.0, 2.0, 2.0))
	shelter.add_child(wall)
	var roof := MeshInstance3D.new()
	var roof_mesh := PrismMesh.new()
	roof_mesh.size = Vector3(4.8, 1.8, 4.4)
	roof.mesh = roof_mesh
	roof.position = Vector3(0.0, 3.0, 0.0)
	roof.material_override = _pbr_material("weathered_wood", Vector3(2.5, 2.5, 2.5))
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
	var rock_material := _pbr_material("granite", Vector3(2.0, 2.0, 2.0), true)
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
	log.material_override = _pbr_material("bark", Vector3(1.0, 2.0, 1.0))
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


func set_graphics_quality(quality: String) -> void:
	graphics_quality = quality
	var settings: Environment = _environment.environment
	var forest_ratio := 1.0
	match quality:
		"Low":
			_sun.shadow_enabled = false
			settings.volumetric_fog_enabled = false
			settings.ssr_enabled = false
			settings.glow_enabled = false
			_grass_instances.multimesh.visible_instance_count = 650
			forest_ratio = 0.62
		"Balanced":
			_sun.shadow_enabled = true
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			settings.volumetric_fog_enabled = false
			settings.ssr_enabled = false
			settings.glow_enabled = true
			_grass_instances.multimesh.visible_instance_count = 1300
			forest_ratio = 0.84
		_:
			graphics_quality = "High"
			_sun.shadow_enabled = true
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			settings.volumetric_fog_enabled = true
			settings.ssr_enabled = true
			settings.glow_enabled = true
			_grass_instances.multimesh.visible_instance_count = (
				_grass_instances.multimesh.instance_count
			)
	for instance in _forest_instances:
		instance.multimesh.visible_instance_count = int(
			instance.multimesh.instance_count * forest_ratio
		)


func _add_box(
	parent: Node3D, size: Vector3, local_position: Vector3, surface: Material
) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.position = local_position
	instance.material_override = surface
	parent.add_child(instance)
	return instance


func _pbr_material(
	material_name: String, uv_scale: Vector3, triplanar: bool = false, tint: Color = Color.WHITE
) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	var maps: Array = MATERIAL_TEXTURES[material_name]
	material.albedo_texture = maps[0] as Texture2D
	material.normal_texture = maps[1] as Texture2D
	material.normal_enabled = true
	material.normal_scale = 0.48
	material.roughness_texture = maps[2] as Texture2D
	material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.albedo_color = tint
	material.roughness = 0.82
	material.uv1_scale = uv_scale
	material.uv1_triplanar = triplanar
	material.uv1_triplanar_sharpness = 2.4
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
