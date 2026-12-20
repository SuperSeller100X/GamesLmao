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
		preload("res://assets/materials/forest_floor_roughness.png"),
		preload("res://assets/materials/forest_floor_ao.png")
	],
	"bark":
	[
		preload("res://assets/materials/bark_albedo.png"),
		preload("res://assets/materials/bark_normal.png"),
		preload("res://assets/materials/bark_roughness.png"),
		preload("res://assets/materials/bark_ao.png")
	],
	"canopy":
	[
		preload("res://assets/materials/canopy_albedo.png"),
		preload("res://assets/materials/canopy_normal.png"),
		preload("res://assets/materials/canopy_roughness.png"),
		preload("res://assets/materials/canopy_ao.png")
	],
	"granite":
	[
		preload("res://assets/materials/granite_albedo.png"),
		preload("res://assets/materials/granite_normal.png"),
		preload("res://assets/materials/granite_roughness.png"),
		preload("res://assets/materials/granite_ao.png")
	],
	"weathered_wood":
	[
		preload("res://assets/materials/weathered_wood_albedo.png"),
		preload("res://assets/materials/weathered_wood_normal.png"),
		preload("res://assets/materials/weathered_wood_roughness.png"),
		preload("res://assets/materials/weathered_wood_ao.png")
	],
	"water":
	[
		preload("res://assets/materials/water_albedo.png"),
		preload("res://assets/materials/water_normal.png"),
		preload("res://assets/materials/water_roughness.png"),
		preload("res://assets/materials/water_ao.png")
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
var _mesh_vertex_cursor := 0
var _forest_instances: Array[MultiMeshInstance3D] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_setup_environment()
	_generate_terrain()
	_generate_forest()
	_generate_litter()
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
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 1.35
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
	mesh.subdivide_width = 320
	mesh.subdivide_depth = 320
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
	var species_count := 3
	var leaf_colors := [Color("294538"), Color("354c3c"), Color("405542"), Color("52634a")]
	_foliage_materials.clear()
	for leaf_color in leaf_colors:
		_foliage_materials.append(
			_pbr_material("canopy", Vector3(2.0, 2.0, 2.0), false, leaf_color)
		)
	var bark_meshes: Array[Mesh] = []
	var canopy_meshes: Array[Mesh] = []
	for species in range(species_count):
		bark_meshes.append(_build_branching_tree_mesh(species))
		canopy_meshes.append(_build_tree_canopy_mesh(species))
	var trunk_groups: Array = []
	var canopy_groups: Array = []
	for species in range(species_count):
		trunk_groups.append([])
	for group_index in range(species_count * _foliage_materials.size()):
		canopy_groups.append([])
	var tree_collisions := StaticBody3D.new()
	tree_collisions.name = "ForestTrunkCollisions"
	for i in range(900):
		var x := _rng.randf_range(-150.0, 150.0)
		var z := _rng.randf_range(-150.0, 150.0)
		if Vector2(x, z).length() < 12.0 or absf(x + 72.0) < 9.0:
			continue
		var ground := _ground_height(x, z)
		var scale := _rng.randf_range(0.78, 1.55)
		var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(Vector3.ONE * scale)
		var tree_transform := Transform3D(basis, Vector3(x, ground, z))
		var species := _rng.randi_range(0, species_count - 1)
		var color_index := _rng.randi_range(0, _foliage_materials.size() - 1)
		trunk_groups[species].append(tree_transform)
		canopy_groups[species * _foliage_materials.size() + color_index].append(tree_transform)
		var collision := CollisionShape3D.new()
		var trunk_shape := CylinderShape3D.new()
		trunk_shape.radius = 0.25
		trunk_shape.height = 4.4
		collision.shape = trunk_shape
		collision.scale = Vector3.ONE * scale
		collision.position = Vector3(x, ground + 2.2 * scale, z)
		tree_collisions.add_child(collision)
	for species in range(species_count):
		var bark_batch := _make_multimesh_batch(bark_meshes[species], trunk_groups[species])
		if bark_batch:
			bark_batch.name = "BranchingTreeBark_%d" % species
			bark_batch.material_override = _pbr_material("bark", Vector3(1.0, 5.0, 1.0))
			add_child(bark_batch)
			_forest_instances.append(bark_batch)
		for color_index in range(_foliage_materials.size()):
			var transforms: Array = canopy_groups[species * _foliage_materials.size() + color_index]
			var canopy_batch := _make_multimesh_batch(canopy_meshes[species], transforms)
			if canopy_batch:
				canopy_batch.name = "TreeCanopy_%d_%d" % [species, color_index]
				canopy_batch.material_override = _foliage_materials[color_index]
				add_child(canopy_batch)
				_forest_instances.append(canopy_batch)
	add_child(tree_collisions)


func _generate_litter() -> void:
	var rock_mesh := _build_rock_mesh()
	var rock_transforms: Array[Transform3D] = []
	for i in range(300):
		var x := _rng.randf_range(-150.0, 150.0)
		var z := _rng.randf_range(-150.0, 150.0)
		if Vector2(x, z).length() < 15.0 or absf(x + 72.0) < 7.0:
			continue
		var scale := _rng.randf_range(0.35, 1.2)
		var shape_scale := Vector3(
			scale * _rng.randf_range(0.75, 1.5),
			scale * _rng.randf_range(0.38, 0.88),
			scale * _rng.randf_range(0.7, 1.4)
		)
		var basis := Basis(Vector3.UP, _rng.randf_range(0.0, TAU)).scaled(shape_scale)
		var position := Vector3(x, _ground_height(x, z) + shape_scale.y * 0.72, z)
		rock_transforms.append(Transform3D(basis, position))
	var rocks := _make_multimesh_batch(rock_mesh, rock_transforms)
	if rocks:
		rocks.name = "WeatheredBoulderClusters"
		rocks.visibility_range_end = 170.0
		rocks.material_override = _pbr_material("granite", Vector3(2.0, 2.0, 2.0), true)
		add_child(rocks)
	var fallen_log_mesh := CylinderMesh.new()
	fallen_log_mesh.top_radius = 0.12
	fallen_log_mesh.bottom_radius = 0.19
	fallen_log_mesh.height = 2.8
	var log_transforms: Array[Transform3D] = []
	for i in range(54):
		var x := _rng.randf_range(-145.0, 145.0)
		var z := _rng.randf_range(-145.0, 145.0)
		if Vector2(x, z).length() < 15.0 or absf(x + 72.0) < 7.0:
			continue
		var ground := _ground_height(x, z)
		var yaw := _rng.randf_range(0.0, TAU)
		var rotation := Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, PI * 0.5)
		var scale := _rng.randf_range(0.65, 1.5)
		log_transforms.append(
			Transform3D(rotation.scaled(Vector3.ONE * scale), Vector3(x, ground + 0.14, z))
		)
	var fallen_logs := _make_multimesh_batch(fallen_log_mesh, log_transforms)
	if fallen_logs:
		fallen_logs.name = "FallenTimber"
		fallen_logs.visibility_range_end = 190.0
		fallen_logs.material_override = _pbr_material("bark", Vector3(1.0, 4.0, 1.0))
		add_child(fallen_logs)


func _build_rock_mesh() -> ArrayMesh:
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var points: Array[Vector3] = [
		Vector3(-1, phi, 0),
		Vector3(1, phi, 0),
		Vector3(-1, -phi, 0),
		Vector3(1, -phi, 0),
		Vector3(0, -1, phi),
		Vector3(0, 1, phi),
		Vector3(0, -1, -phi),
		Vector3(0, 1, -phi),
		Vector3(phi, 0, -1),
		Vector3(phi, 0, 1),
		Vector3(-phi, 0, -1),
		Vector3(-phi, 0, 1)
	]
	var faces: Array = [
		[0, 11, 5],
		[0, 5, 1],
		[0, 1, 7],
		[0, 7, 10],
		[0, 10, 11],
		[1, 5, 9],
		[5, 11, 4],
		[11, 10, 2],
		[10, 7, 6],
		[7, 1, 8],
		[3, 9, 4],
		[3, 4, 2],
		[3, 2, 6],
		[3, 6, 8],
		[3, 8, 9],
		[4, 9, 5],
		[2, 4, 11],
		[6, 2, 10],
		[8, 6, 7],
		[9, 8, 1]
	]
	for i in range(2):
		var midpoint_cache := {}
		var refined: Array = []
		for face in faces:
			var a: int = face[0]
			var b: int = face[1]
			var c: int = face[2]
			var ab := _rock_midpoint(points, midpoint_cache, a, b)
			var bc := _rock_midpoint(points, midpoint_cache, b, c)
			var ca := _rock_midpoint(points, midpoint_cache, c, a)
			refined.append([a, ab, ca])
			refined.append([b, bc, ab])
			refined.append([c, ca, bc])
			refined.append([ab, bc, ca])
		faces = refined
	var rng := RandomNumberGenerator.new()
	rng.seed = 56321
	var displaced: Array[Vector3] = []
	for point in points:
		displaced.append(point.normalized() * rng.randf_range(0.84, 1.13))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for face in faces:
		for index in face:
			var point: Vector3 = displaced[index]
			tool.set_uv(
				Vector2(
					atan2(point.z, point.x) / TAU + 0.5, asin(point.y / point.length()) / PI + 0.5
				)
			)
			tool.add_vertex(point)
	tool.generate_normals()
	return tool.commit()


func _rock_midpoint(points: Array[Vector3], cache: Dictionary, first: int, second: int) -> int:
	var low := mini(first, second)
	var high := maxi(first, second)
	var key := "%d:%d" % [low, high]
	if cache.has(key):
		return int(cache[key])
	var index := points.size()
	points.append((points[first] + points[second]).normalized())
	cache[key] = index
	return index


func _build_branching_tree_mesh(species: int) -> ArrayMesh:
	_mesh_vertex_cursor = 0
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var heights := [12.0, 15.0, 13.0]
	var height: float = heights[species]
	var top_radius: float = [0.09, 0.055, 0.075][species]
	_append_branch_segment(tool, Vector3.ZERO, Vector3(0.0, height, 0.0), 0.48, top_radius, 12)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4781 + species * 193
	var branch_count := [16, 36, 13][species]
	for branch_index in range(branch_count):
		var t := 0.18 + float(branch_index % 8) / 9.0
		if species == 1:
			t = 0.16 + float(branch_index / 6) * 0.115
		var y := height * clampf(t, 0.12, 0.91)
		var theta := float(branch_index) * 2.39996 + rng.randf_range(-0.24, 0.24)
		var slope := 0.48 if species != 1 else 0.30
		var direction := Vector3(cos(theta), slope, sin(theta)).normalized()
		var length := rng.randf_range(1.4, 3.1) if species != 1 else rng.randf_range(1.3, 2.5)
		var start := Vector3(sin(y * 0.17) * 0.11, y, cos(y * 0.14) * 0.09)
		var end := start + direction * length
		var radius := 0.12 * (1.0 - t * 0.5)
		_append_branch_segment(tool, start, end, radius, radius * 0.22, 7)
		if species != 1:
			for fork in range(2):
				var fork_t := 0.42 + float(fork) * 0.24
				var fork_start := start.lerp(end, fork_t)
				var fork_dir := (
					(direction + Vector3(0.0, 0.55, float(fork) * 0.5 - 0.25)).normalized()
				)
				_append_branch_segment(
					tool, fork_start, fork_start + fork_dir * length * 0.42, radius * 0.55, 0.012, 6
				)
	for root_index in range(7):
		var theta := TAU * float(root_index) / 7.0
		var root_end := Vector3(cos(theta) * 1.15, 0.035, sin(theta) * 1.15)
		_append_branch_segment(tool, Vector3(0.0, 0.48, 0.0), root_end, 0.22, 0.025, 7)
	tool.generate_normals()
	return tool.commit()


func _append_branch_segment(
	tool: SurfaceTool,
	start: Vector3,
	finish: Vector3,
	radius_start: float,
	radius_end: float,
	sides: int
) -> void:
	var axis := (finish - start).normalized()
	var right := axis.cross(Vector3.UP)
	if right.length_squared() < 0.001:
		right = Vector3.RIGHT
	right = right.normalized()
	var forward := axis.cross(right).normalized()
	var first_vertex := _mesh_vertex_cursor
	_mesh_vertex_cursor += sides * 2
	for ring in range(2):
		var center := start if ring == 0 else finish
		var radius := radius_start if ring == 0 else radius_end
		for side in range(sides):
			var angle := TAU * float(side) / float(sides)
			var radial := right * cos(angle) + forward * sin(angle)
			tool.set_uv(Vector2(float(side) / float(sides), float(ring)))
			tool.add_vertex(center + radial * radius)
	for side in range(sides):
		var a := first_vertex + side
		var b := first_vertex + (side + 1) % sides
		var c := first_vertex + sides + side
		var d := first_vertex + sides + (side + 1) % sides
		tool.add_index(a)
		tool.add_index(b)
		tool.add_index(c)
		tool.add_index(b)
		tool.add_index(d)
		tool.add_index(c)


func _build_tree_canopy_mesh(species: int) -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_cluster := SphereMesh.new()
	leaf_cluster.radius = 1.0
	leaf_cluster.height = 2.0
	leaf_cluster.radial_segments = 9
	leaf_cluster.rings = 5
	var rng := RandomNumberGenerator.new()
	rng.seed = 8137 + species * 211
	if species == 0:
		for tier in range(4):
			var tier_y := 6.4 + float(tier) * 1.35
			var tier_radius := 1.85 - float(tier) * 0.20
			var clusters := 7 if tier < 3 else 5
			for i in range(clusters):
				var angle := TAU * float(i) / float(clusters) + float(tier) * 0.34
				var center := Vector3(
					cos(angle) * tier_radius,
					tier_y + rng.randf_range(-0.35, 0.35),
					sin(angle) * tier_radius
				)
				var size := rng.randf_range(0.95, 1.30)
				var transform := Transform3D(
					Basis.IDENTITY.scaled(Vector3(size, size * 0.78, size)), center
				)
				tool.append_from(leaf_cluster, 0, transform)
	elif species == 1:
		for tier in range(9):
			var tier_y := 2.4 + float(tier) * 1.45
			var tier_radius := 2.25 * (1.0 - float(tier) / 10.0)
			for i in range(6):
				var angle := TAU * float(i) / 6.0 + float(tier) * 0.53
				var center := Vector3(
					cos(angle) * tier_radius * 0.58, tier_y, sin(angle) * tier_radius * 0.58
				)
				var scale := Vector3(tier_radius * 0.52, 0.58, tier_radius * 0.52)
				tool.append_from(leaf_cluster, 0, Transform3D(Basis.IDENTITY.scaled(scale), center))
	else:
		for tier in range(5):
			var tier_y := 6.0 + float(tier) * 1.35
			var cluster_count := 6 if tier < 4 else 4
			for i in range(cluster_count):
				var angle := TAU * float(i) / float(cluster_count) + float(tier) * 0.42
				var radius := 1.05 + rng.randf_range(-0.18, 0.18)
				var center := Vector3(cos(angle) * radius, tier_y, sin(angle) * radius)
				var scale := Vector3(0.95, 1.15, 0.95)
				tool.append_from(leaf_cluster, 0, Transform3D(Basis.IDENTITY.scaled(scale), center))
	tool.generate_normals()
	return tool.commit()


func _make_multimesh_batch(mesh: Mesh, transforms: Array) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for index in range(transforms.size()):
		multimesh.set_instance_transform(index, transforms[index])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.visibility_range_end = 280.0
	instance.custom_aabb = AABB(Vector3(-160, -12, -160), Vector3(320, 50, 320))
	return instance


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
	_grass_instances.visibility_range_end = 92.0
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
	_water_material = _pbr_material("water", Vector3(4.0, 30.0, 1.0))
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
			settings.ssao_enabled = false
			settings.ssr_enabled = false
			settings.glow_enabled = false
			_grass_instances.multimesh.visible_instance_count = 650
			forest_ratio = 0.62
		"Balanced":
			_sun.shadow_enabled = true
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			settings.volumetric_fog_enabled = false
			settings.ssao_enabled = true
			settings.ssr_enabled = false
			settings.glow_enabled = true
			_grass_instances.multimesh.visible_instance_count = 1300
			forest_ratio = 0.84
		_:
			graphics_quality = "High"
			_sun.shadow_enabled = true
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			settings.volumetric_fog_enabled = true
			settings.ssao_enabled = true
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
	material.ao_texture = maps[3] as Texture2D
	material.ao_enabled = true
	material.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.ao_light_affect = 0.55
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
	var ridge_mask := maxf(0.0, 1.0 - absf(x + 72.0) / 58.0)
	var ridge_noise := sin(z * 0.047 + sin(x * 0.036) * 1.4) * 2.4
	var rock_ribbing := pow(1.0 - absf(sin(x * 0.081 + sin(z * 0.052) * 1.7)), 2.0) * 2.8
	var mountain_ridge := ridge_mask * (19.0 + ridge_noise + rock_ribbing)
	var drainage_cuts := sin(z * 0.12 + cos(x * 0.065) * 1.2) * ridge_mask * 0.65
	var fine_erosion := (
		(sin(x * 0.17 + cos(z * 0.09) * 0.8) + sin(z * 0.23 + x * 0.045) * 0.55) * 0.32
	)
	var river_valley := maxf(0.0, 1.0 - absf(x - 38.0) / 13.0)
	return (
		rolling_hills
		+ mountain_ridge
		+ drainage_cuts
		+ fine_erosion
		- river_valley * (5.0 + 3.0 * river_valley)
	)


func show_message(text: String) -> void:
	_msg = text
	_msg_time = 3.2
	if hud:
		hud.show_message(text)
