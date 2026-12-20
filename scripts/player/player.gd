class_name WildernessPlayer
extends CharacterBody3D

@export var walk_speed := 4.2
@export var run_speed := 6.5
@export var mouse_sensitivity := 0.0018
var crouched := false
var is_running := false
var world
var camera: Camera3D
var ray: RayCast3D
var _capsule: CapsuleShape3D
var _collision: CollisionShape3D
var _standing_height := 1.75
var _bob := 0.0
var _exhausted := false


func _ready() -> void:
	_build_body()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_body() -> void:
	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	_collision = col
	_capsule = capsule
	capsule.radius = 0.34
	capsule.height = _standing_height
	col.shape = capsule
	col.position.y = _standing_height * 0.5
	add_child(col)
	var pivot := Node3D.new()
	pivot.name = "Head"
	pivot.position.y = 1.58
	add_child(pivot)
	camera = Camera3D.new()
	camera.current = true
	camera.fov = 76
	pivot.add_child(camera)
	ray = RayCast3D.new()
	ray.target_position = Vector3(0, 0, -3.2)
	ray.enabled = true
	ray.collide_with_areas = true
	camera.add_child(ray)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		camera.get_parent().rotate_x(-event.relative.y * mouse_sensitivity)
		camera.get_parent().rotation.x = clampf(camera.get_parent().rotation.x, -1.45, 1.45)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= 22.0 * delta
	if Input.is_action_just_pressed("jump") and is_on_floor() and not crouched:
		velocity.y = 7.0
	crouched = Input.is_action_pressed("crouch")
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var direction := (transform.basis * Vector3(input.x, 0, input.y)).normalized()
	var wants_to_run := Input.is_action_pressed("sprint") and not crouched and input.length() > 0.1
	if world and world.survival:
		if world.survival.stamina <= 0.0:
			_exhausted = true
		elif world.survival.stamina >= 18.0:
			_exhausted = false
	is_running = wants_to_run and not _exhausted
	var speed := (run_speed if is_running else walk_speed) * (0.52 if crouched else 1.0)
	if direction.length_squared() > 0.0001:
		velocity.x = direction.x * speed
		velocity.z = direction.z * speed
	else:
		velocity.x = move_toward(velocity.x, 0, speed * 5 * delta)
		velocity.z = move_toward(velocity.z, 0, speed * 5 * delta)
	move_and_slide()
	_capsule.height = 1.12 if crouched else _standing_height
	_collision.position.y = _capsule.height * 0.5
	camera.get_parent().position.y = 1.58 if not crouched else 1.0
	_bob += delta * (11.0 if is_running else 7.0) if input.length() > 0.1 else 0.0
	camera.position.y = (
		sin(_bob) * 0.035 if input.length() > 0.1 else lerpf(camera.position.y, 0.0, delta * 5.0)
	)
	if world and world.survival:
		world.survival.update_exertion(is_running, delta)


func interact() -> String:
	if not ray.is_colliding():
		return "Nothing within reach."
	var target := ray.get_collider()
	if target and target.has_method("interact"):
		return str(target.interact(world))
	return ""
