extends CharacterBody3D

@export var move_speed := 6.0
@export var sprint_speed := 9.0
@export var jump_velocity := 5.0
@export var touch_look_sensitivity := 0.003

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var camera_pitch := -0.20
var hud: Node
var character_root: Node3D
var debug_input_vector := Vector2.ZERO
var animation_clock := 0.0
var left_arm_pivot: Node3D
var right_arm_pivot: Node3D
var left_leg_pivot: Node3D
var right_leg_pivot: Node3D
var torso_mesh: MeshInstance3D
var current_vehicle: Node3D
var city_world: Node
var punch_timer := 0.0
var punch_cooldown := 0.0
var vehicle_speed := 13.0

@onready var pivot: Node3D = $CameraPivot

func _ready() -> void:
    hud = get_node_or_null("../HUD")
    city_world = get_node_or_null("../World")
    pivot.rotation.x = camera_pitch
    _build_character()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func add_touch_look(delta: Vector2) -> void:
    rotate_y(-delta.x * touch_look_sensitivity)
    camera_pitch = clamp(camera_pitch - delta.y * touch_look_sensitivity, -0.72, 0.18)
    pivot.rotation.x = camera_pitch

func _physics_process(delta: float) -> void:
    if current_vehicle == null:
        if not is_on_floor():
            velocity.y -= gravity * delta
        else:
            var jump_now := Input.is_action_just_pressed("jump")
            if hud != null:
                jump_now = jump_now or hud.consume_jump_request()
            if jump_now:
                velocity.y = jump_velocity
    else:
        velocity.y = 0.0
    punch_timer = maxf(0.0, punch_timer - delta)
    punch_cooldown = maxf(0.0, punch_cooldown - delta)

    var input_vector := Vector2(
        Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
        Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
    )
    if hud != null:
        input_vector += hud.get_move_vector()
    input_vector = input_vector.limit_length(1.0)
    debug_input_vector = input_vector

    var yaw := global_rotation.y
    var forward := Vector3(sin(yaw), 0.0, -cos(yaw))
    var right := Vector3(cos(yaw), 0.0, sin(yaw))
    var direction := (right * input_vector.x + forward * -input_vector.y).normalized()

    var sprinting := Input.is_key_pressed(KEY_SHIFT)
    if hud != null:
        sprinting = sprinting or hud.get_sprint_pressed()
    var speed := sprint_speed if sprinting else move_speed

    if current_vehicle != null:
        if direction.length_squared() > 0.001:
            var vehicle_yaw := atan2(-direction.x, -direction.z)
            rotation.y = lerp_angle(rotation.y, vehicle_yaw, min(1.0, 5.0 * delta))
            global_position += direction * vehicle_speed * delta
        current_vehicle.global_position = global_position
        current_vehicle.rotation.y = rotation.y
        velocity = Vector3.ZERO
    else:
        if direction.length_squared() > 0.001:
            velocity.x = direction.x * speed
            velocity.z = direction.z * speed
            var target_yaw := atan2(-direction.x, -direction.z)
            rotation.y = lerp_angle(rotation.y, target_yaw, min(1.0, 9.0 * delta))
        else:
            velocity.x = move_toward(velocity.x, 0.0, move_speed * 10.0 * delta)
            velocity.z = move_toward(velocity.z, 0.0, move_speed * 10.0 * delta)
        move_and_slide()
    _animate_character(delta, Vector2(velocity.x, velocity.z).length(), sprinting)

func request_enter_exit_vehicle() -> void:
    if current_vehicle != null:
        var old_vehicle := current_vehicle
        old_vehicle.set_meta("player_controlled", false)
        current_vehicle = null
        global_position = old_vehicle.global_position + Vector3(cos(rotation.y) * 2.2, 0.0, sin(rotation.y) * 2.2)
        character_root.visible = true
        var body_shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
        if body_shape != null:
            body_shape.disabled = false
        return
    if city_world != null and city_world.has_method("find_nearest_car"):
        var found: Node3D = city_world.find_nearest_car(global_position, 5.5)
        if found != null:
            current_vehicle = found
            found.set_meta("player_controlled", true)
            global_position = found.global_position
            rotation.y = found.rotation.y
            character_root.visible = false
            var body_shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
            if body_shape != null:
                body_shape.disabled = true

func request_punch() -> void:
    if current_vehicle != null or punch_cooldown > 0.0:
        return
    punch_timer = 0.24
    punch_cooldown = 0.55
    if city_world != null and city_world.has_method("react_to_punch"):
        var forward := Vector3(sin(rotation.y), 0.0, -cos(rotation.y))
        city_world.react_to_punch(global_position, forward)

func _build_character() -> void:
    var old_visual := get_node_or_null("Visual")
    if old_visual is MeshInstance3D:
        old_visual.visible = false

    character_root = Node3D.new()
    character_root.name = "CharacterModel"
    add_child(character_root)

    # Layered outfit and shaped torso.
    torso_mesh = _part("Jacket", CapsuleMesh.new(), Vector3(0, 0.02, 0), Vector3(0.34, 0.47, 0.23), Color(0.055, 0.19, 0.48))
    _part("Shirt", BoxMesh.new(), Vector3(0, 0.02, -0.012), Vector3(0.19, 0.48, 0.235), Color(0.82, 0.84, 0.88))
    _part("Belt", BoxMesh.new(), Vector3(0, -0.36, 0), Vector3(0.43, 0.075, 0.25), Color(0.12, 0.09, 0.07))
    _part("Neck", CylinderMesh.new(), Vector3(0, 0.43, 0), Vector3(0.115, 0.12, 0.115), Color(0.58, 0.37, 0.27))
    _part("Head", SphereMesh.new(), Vector3(0, 0.68, 0), Vector3(0.235, 0.27, 0.225), Color(0.68, 0.47, 0.34))
    _part("Jaw", SphereMesh.new(), Vector3(0, 0.585, -0.015), Vector3(0.18, 0.12, 0.19), Color(0.65, 0.44, 0.32))
    _part("HairCap", SphereMesh.new(), Vector3(0, 0.82, 0.015), Vector3(0.242, 0.145, 0.232), Color(0.045, 0.035, 0.03))
    _part("HairFront", BoxMesh.new(), Vector3(0, 0.79, -0.19), Vector3(0.34, 0.09, 0.09), Color(0.045, 0.035, 0.03))
    _part("LeftEar", SphereMesh.new(), Vector3(-0.235, 0.67, 0), Vector3(0.055, 0.085, 0.07), Color(0.62, 0.40, 0.30))
    _part("RightEar", SphereMesh.new(), Vector3(0.235, 0.67, 0), Vector3(0.055, 0.085, 0.07), Color(0.62, 0.40, 0.30))
    _part("LeftEyeWhite", SphereMesh.new(), Vector3(-0.085, 0.70, -0.202), Vector3(0.044, 0.034, 0.018), Color(0.94, 0.91, 0.83))
    _part("RightEyeWhite", SphereMesh.new(), Vector3(0.085, 0.70, -0.202), Vector3(0.044, 0.034, 0.018), Color(0.94, 0.91, 0.83))
    _part("LeftPupil", SphereMesh.new(), Vector3(-0.085, 0.70, -0.221), Vector3(0.018, 0.024, 0.012), Color(0.035, 0.025, 0.02))
    _part("RightPupil", SphereMesh.new(), Vector3(0.085, 0.70, -0.221), Vector3(0.018, 0.024, 0.012), Color(0.035, 0.025, 0.02))
    _part("Nose", SphereMesh.new(), Vector3(0, 0.645, -0.222), Vector3(0.035, 0.05, 0.035), Color(0.60, 0.39, 0.29))
    _part("LeftEyebrow", BoxMesh.new(), Vector3(-0.085, 0.755, -0.211), Vector3(0.075, 0.018, 0.025), Color(0.045, 0.035, 0.03))
    _part("RightEyebrow", BoxMesh.new(), Vector3(0.085, 0.755, -0.211), Vector3(0.075, 0.018, 0.025), Color(0.045, 0.035, 0.03))
    _part("Mouth", BoxMesh.new(), Vector3(0, 0.575, -0.213), Vector3(0.075, 0.018, 0.018), Color(0.24, 0.09, 0.075))
    _part("Chin", SphereMesh.new(), Vector3(0, 0.545, -0.16), Vector3(0.11, 0.055, 0.065), Color(0.64, 0.43, 0.32))
    _part("LeftEarDetail", SphereMesh.new(), Vector3(-0.25, 0.67, -0.01), Vector3(0.025, 0.045, 0.025), Color(0.42, 0.25, 0.18))
    _part("RightEarDetail", SphereMesh.new(), Vector3(0.25, 0.67, -0.01), Vector3(0.025, 0.045, 0.025), Color(0.42, 0.25, 0.18))
    _part("JacketZip", BoxMesh.new(), Vector3(0, 0.015, -0.245), Vector3(0.018, 0.31, 0.012), Color(0.78, 0.72, 0.54))
    _part("LeftShoulderSeam", SphereMesh.new(), Vector3(-0.29, 0.26, 0), Vector3(0.13, 0.12, 0.14), Color(0.07, 0.22, 0.52))
    _part("RightShoulderSeam", SphereMesh.new(), Vector3(0.29, 0.26, 0), Vector3(0.13, 0.12, 0.14), Color(0.07, 0.22, 0.52))
    _part("JacketCollarLeft", BoxMesh.new(), Vector3(-0.085, 0.365, -0.13), Vector3(0.12, 0.18, 0.045), Color(0.09, 0.24, 0.54))
    _part("JacketCollarRight", BoxMesh.new(), Vector3(0.085, 0.365, -0.13), Vector3(0.12, 0.18, 0.045), Color(0.09, 0.24, 0.54))
    _part("LeftJacketPocket", BoxMesh.new(), Vector3(-0.22, -0.10, -0.205), Vector3(0.085, 0.12, 0.035), Color(0.08, 0.16, 0.34))
    _part("RightJacketPocket", BoxMesh.new(), Vector3(0.22, -0.10, -0.205), Vector3(0.085, 0.12, 0.035), Color(0.08, 0.16, 0.34))
    left_arm_pivot = _make_pivot("LeftArmPivot", Vector3(-0.36, 0.29, 0))
    right_arm_pivot = _make_pivot("RightArmPivot", Vector3(0.36, 0.29, 0))
    _part_on(left_arm_pivot, "Sleeve", CapsuleMesh.new(), Vector3(0, -0.19, 0), Vector3(0.115, 0.26, 0.12), Color(0.045, 0.15, 0.40))
    _part_on(left_arm_pivot, "Forearm", CapsuleMesh.new(), Vector3(0, -0.32, 0), Vector3(0.075, 0.15, 0.075), Color(0.68, 0.47, 0.34))
    _part_on(left_arm_pivot, "Hand", SphereMesh.new(), Vector3(0, -0.43, -0.005), Vector3(0.085, 0.095, 0.08), Color(0.68, 0.47, 0.34))
    _part_on(right_arm_pivot, "Sleeve", CapsuleMesh.new(), Vector3(0, -0.19, 0), Vector3(0.115, 0.26, 0.12), Color(0.045, 0.15, 0.40))
    _part_on(right_arm_pivot, "Forearm", CapsuleMesh.new(), Vector3(0, -0.32, 0), Vector3(0.075, 0.15, 0.075), Color(0.68, 0.47, 0.34))
    _part_on(right_arm_pivot, "Hand", SphereMesh.new(), Vector3(0, -0.43, -0.005), Vector3(0.085, 0.095, 0.08), Color(0.68, 0.47, 0.34))
    _part_on(left_arm_pivot, "Thumb", SphereMesh.new(), Vector3(-0.065, -0.39, -0.04), Vector3(0.035, 0.065, 0.04), Color(0.68, 0.47, 0.34))
    _part_on(right_arm_pivot, "Thumb", SphereMesh.new(), Vector3(0.065, -0.39, -0.04), Vector3(0.035, 0.065, 0.04), Color(0.68, 0.47, 0.34))
    for finger in range(3):
        _part_on(left_arm_pivot, "Finger_%d" % finger, CapsuleMesh.new(), Vector3(-0.045 + finger * 0.045, -0.49, -0.025), Vector3(0.018, 0.045, 0.018), Color(0.68, 0.47, 0.34))
        _part_on(right_arm_pivot, "Finger_%d" % finger, CapsuleMesh.new(), Vector3(-0.045 + finger * 0.045, -0.49, -0.025), Vector3(0.018, 0.045, 0.018), Color(0.68, 0.47, 0.34))

    left_leg_pivot = _make_pivot("LeftLegPivot", Vector3(-0.14, -0.34, 0))
    right_leg_pivot = _make_pivot("RightLegPivot", Vector3(0.14, -0.34, 0))
    _part_on(left_leg_pivot, "Trousers", CapsuleMesh.new(), Vector3(0, -0.27, 0), Vector3(0.135, 0.36, 0.14), Color(0.075, 0.085, 0.12))
    _part_on(right_leg_pivot, "Trousers", CapsuleMesh.new(), Vector3(0, -0.27, 0), Vector3(0.135, 0.36, 0.14), Color(0.075, 0.085, 0.12))
    _part_on(left_leg_pivot, "Shoe", BoxMesh.new(), Vector3(0, -0.61, -0.075), Vector3(0.19, 0.11, 0.34), Color(0.025, 0.03, 0.045))
    _part_on(right_leg_pivot, "Shoe", BoxMesh.new(), Vector3(0, -0.61, -0.075), Vector3(0.19, 0.11, 0.34), Color(0.025, 0.03, 0.045))
    _part_on(left_leg_pivot, "Sole", BoxMesh.new(), Vector3(0, -0.665, -0.075), Vector3(0.195, 0.035, 0.345), Color(0.72, 0.72, 0.75))
    _part_on(right_leg_pivot, "Sole", BoxMesh.new(), Vector3(0, -0.665, -0.075), Vector3(0.195, 0.035, 0.345), Color(0.72, 0.72, 0.75))

func _make_pivot(label: String, pos: Vector3) -> Node3D:
    var node := Node3D.new()
    node.name = label
    node.position = pos
    character_root.add_child(node)
    return node

func _part(label: String, mesh: Mesh, pos: Vector3, scale_value: Vector3, tint: Color) -> MeshInstance3D:
    return _part_on(character_root, label, mesh, pos, scale_value, tint)

func _part_on(parent: Node3D, label: String, mesh: Mesh, pos: Vector3, scale_value: Vector3, tint: Color) -> MeshInstance3D:
    var item := MeshInstance3D.new()
    item.name = label
    item.mesh = mesh
    item.position = pos
    item.scale = scale_value
    var material := StandardMaterial3D.new()
    material.albedo_color = tint
    material.roughness = 0.72
    item.material_override = material
    parent.add_child(item)
    return item

func _animate_character(delta: float, horizontal_speed: float, sprinting: bool) -> void:
    if character_root == null:
        return
    var moving := horizontal_speed > 0.35
    var rate := 11.0 if sprinting else 8.0
    if moving:
        animation_clock += delta * rate
    var swing := sin(animation_clock) * (0.72 if sprinting else 0.48) if moving else 0.0
    left_leg_pivot.rotation.x = swing
    right_leg_pivot.rotation.x = -swing
    left_arm_pivot.rotation.x = -swing * 0.78
    right_arm_pivot.rotation.x = -1.25 if punch_timer > 0.0 else swing * 0.78
    character_root.position.y = sin(Time.get_ticks_msec() * 0.004) * 0.018 if moving else 0.0
    if torso_mesh != null:
        torso_mesh.rotation.z = sin(animation_clock * 2.0) * 0.025 if moving else 0.0
