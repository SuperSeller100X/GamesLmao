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
	var arr := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in range(verts.size()):
		var p := verts[i]
		var hills := (
			sin(p.x * 0.025 + 1.2) * 2.6 + cos(p.z * 0.033) * 2.0 + sin((p.x + p.z) * 0.014) * 5.0
		)
		var ridge := maxf(0.0, 1.0 - absf(p.x + 72.0) / 48.0) * 20.0
		verts[i].y = hills + ridge
	arr[Mesh.ARRAY_VERTEX] = verts
	var terrain := ArrayMesh.new()
	terrain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var body := StaticBody3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = terrain
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("53624b")
	mat.roughness = 1.0
	mat.vertex_color_use_as_albedo = false
	mi.material_override = mat
	body.add_child(mi)
	var col := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(terrain.get_faces())
	col.shape = shape
	body.add_child(col)
	add_child(body)


func _generate_forest() -> void:
	var trunk_mat := _mat(Color("44372a"), 0.95)
	var leaf_colors := [Color("294538"), Color("354c3c"), Color("405542"), Color("52634a")]
	for i in range(360):
		var x := _rng.randf_range(-145, 145)
		var z := _rng.randf_range(-145, 145)
		if Vector2(x, z).length() < 13.0 or absf(x + 72) < 12:
			continue
		var h := _ground_height(x, z)
		var tree := Node3D.new()
		tree.position = Vector3(x, h, z)
		var scale := _rng.randf_range(0.78, 1.55)
		var trunk := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.14 * scale
		tm.bottom_radius = 0.27 * scale
		tm.height = 4.5 * scale
		trunk.mesh = tm
		trunk.position.y = tm.height * 0.5
		trunk.material_override = trunk_mat
		tree.add_child(trunk)
		var crown := MeshInstance3D.new()
		var cm := SphereMesh.new()
		cm.radius = 2.0 * scale
		cm.height = 5.5 * scale
		crown.mesh = cm
		crown.position.y = 4.9 * scale
		crown.material_override = _mat(
			leaf_colors[_rng.randi_range(0, leaf_colors.size() - 1)], 0.92
		)
		tree.add_child(crown)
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
	# Creek bed with a reflective static water surface.
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10, 180)
	water.mesh = pm
	water.position = Vector3(38, 1.0, 0)
	water.rotation_degrees.y = 8
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color("385d63")
	wm.metallic = 0.18
	wm.roughness = 0.16
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.albedo_color.a = 0.84
	water.material_override = wm
	add_child(water)
	# Weathered cabin landmark, constructed from authored proportions and rough materials.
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
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


func _ground_height(x: float, z: float) -> float:
	return (
		sin(x * 0.025 + 1.2) * 2.6
		+ cos(z * 0.033) * 2.0
		+ sin((x + z) * 0.014) * 5.0
		+ maxf(0.0, 1.0 - absf(x + 72.0) / 48.0) * 20.0
	)


func show_message(text: String) -> void:
	_msg = text
	_msg_time = 3.2
	if hud:
		hud.show_message(text)
