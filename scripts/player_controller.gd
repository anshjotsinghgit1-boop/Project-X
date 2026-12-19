extends CharacterBody3D

@export var move_speed := 6.0
@export var sprint_speed := 9.0
@export var walk_stride_length := 1.55
@export var sprint_gait_multiplier := 1.8
@export var jump_velocity := 5.0
@export var touch_look_sensitivity := 0.004
@export var ground_acceleration := 18.0
@export var ground_deceleration := 22.0
@export var turn_rate := 16.0
@export var model_forward_yaw_offset := 0.0

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var camera_pitch := -0.08
var camera_yaw := 0.0
var hud: Node
var character_root: Node3D
var character_animation_player: AnimationPlayer
var character_skeleton: Skeleton3D
var character_bone_indices: Dictionary = {}
var walk_animation_name := ""
var idle_animation_name := ""
var run_animation_name := ""
var punch_animation_name := ""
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
var health := 100.0
var power := 0.0
var power_active_timer := 0.0
var is_in_vehicle := false

@onready var pivot: Node3D = $CameraPivot

func _ready() -> void:
    hud = get_node_or_null("../HUD")
    city_world = get_node_or_null("../World")
    camera_yaw = global_rotation.y
    pivot.rotation = Vector3(camera_pitch, camera_yaw - global_rotation.y, 0.0)
    # Keep the lightweight capsule visible and allow one frame to render before
    # importing the 10 MB animated character model.
    await get_tree().process_frame
    if is_inside_tree():
        _build_character()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
        Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func add_touch_look(delta: Vector2) -> void:
    # Independent camera orbit: the right thumb looks around without twisting
    # the character. Movement is calculated relative to this camera heading.
    camera_yaw = wrapf(camera_yaw - delta.x * touch_look_sensitivity, -PI, PI)
    camera_pitch = clampf(camera_pitch - delta.y * touch_look_sensitivity, -0.72, 0.18)
    pivot.rotation = Vector3(camera_pitch, camera_yaw - global_rotation.y, 0.0)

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
    power_active_timer = maxf(0.0, power_active_timer - delta)

    var input_vector := Vector2(
        Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
        Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
    )
    if hud != null:
        input_vector += hud.get_move_vector()
    input_vector = input_vector.limit_length(1.0)
    debug_input_vector = input_vector

    # Camera-relative controls, matching the familiar mobile third-person layout.
    var cam_forward := Vector3(sin(camera_yaw), 0.0, -cos(camera_yaw))
    var cam_right := Vector3(cos(camera_yaw), 0.0, sin(camera_yaw))
    var move_direction := (cam_right * input_vector.x - cam_forward * input_vector.y)
    var input_strength := clampf(input_vector.length(), 0.0, 1.0)
    if move_direction.length_squared() > 0.0001:
        move_direction = move_direction.normalized()
    else:
        move_direction = Vector3.ZERO

    var sprinting := Input.is_key_pressed(KEY_SHIFT)
    if hud != null:
        sprinting = sprinting or hud.get_sprint_pressed()
    if power_active_timer > 0.0:
        sprinting = true

    if current_vehicle != null:
        if input_strength > 0.05 and move_direction.length_squared() > 0.001:
            current_vehicle.set_meta("drive_speed", vehicle_speed)
            var vehicle_yaw := atan2(-move_direction.x, -move_direction.z)
            rotation.y = lerp_angle(rotation.y, vehicle_yaw, minf(1.0, turn_rate * delta))
            global_position += move_direction * vehicle_speed * delta
        else:
            current_vehicle.set_meta("drive_speed", 0.0)
        current_vehicle.global_position = global_position
        current_vehicle.rotation.y = rotation.y
        velocity = Vector3.ZERO
    else:
        var desired_speed := 0.0
        if input_strength > 0.05 and move_direction.length_squared() > 0.001:
            var gait_multiplier := sprint_gait_multiplier if sprinting else 1.0
            var power_multiplier := 1.65 if power_active_timer > 0.0 else 1.0
            desired_speed = _get_walk_cycle_speed() * gait_multiplier * power_multiplier * input_strength
            var target_yaw := atan2(-move_direction.x, -move_direction.z)
            rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, turn_rate * delta))

        # Smooth acceleration and braking prevent abrupt starts and movement jitter.
        var horizontal := Vector3(velocity.x, 0.0, velocity.z)
        var target_velocity := move_direction * desired_speed
        var rate := ground_acceleration if desired_speed > horizontal.length() else ground_deceleration
        horizontal = horizontal.move_toward(target_velocity, rate * delta)
        velocity.x = horizontal.x
        velocity.z = horizontal.z
        move_and_slide()

    pivot.rotation = Vector3(camera_pitch, camera_yaw - global_rotation.y, 0.0)
    _animate_character(delta, Vector2(velocity.x, velocity.z).length(), sprinting)

func request_enter_exit_vehicle() -> void:
    if current_vehicle != null:
        var old_vehicle := current_vehicle
        old_vehicle.set_meta("player_controlled", false)
        current_vehicle = null
        is_in_vehicle = false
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
            is_in_vehicle = true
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
    punch_timer = 0.32
    punch_cooldown = 0.55
    if city_world != null and city_world.has_method("react_to_punch"):
        var forward := Vector3(sin(rotation.y), 0.0, -cos(rotation.y))
        if city_world.react_to_punch(global_position, forward):
            add_power(18.0)

func take_damage(amount: float) -> void:
    health = maxf(0.0, health - amount)
    if health <= 0.0:
        health = 100.0
        global_position = Vector3(-21, 2, -21)
        if current_vehicle != null:
            current_vehicle.set_meta("player_controlled", false)
            current_vehicle = null
            is_in_vehicle = false
            character_root.visible = true

func add_power(amount: float) -> void:
    power = clampf(power + amount, 0.0, 100.0)

func request_power() -> void:
    if power >= 100.0 and power_active_timer <= 0.0:
        power = 0.0
        power_active_timer = 5.0

func _build_character() -> void:
    var old_visual := get_node_or_null("Visual") as MeshInstance3D

    character_root = Node3D.new()
    character_root.name = "CharacterModel"
    character_root.position = Vector3(0.0, -0.9, 0.0)
    add_child(character_root)

    var character_scene := load("res://assets/characters/mumbai_player.glb") as PackedScene
    if character_scene == null:
        push_error("Could not load generated player: res://assets/characters/mumbai_player.glb")
        return

    var imported_character := character_scene.instantiate() as Node3D
    if imported_character == null:
        push_error("Custom character scene did not instantiate as Node3D")
        return

    imported_character.name = "ImportedCharacter"
    # Adjust scale and offset after checking the model in-game.
    imported_character.scale = Vector3.ONE
    imported_character.rotation.y = model_forward_yaw_offset
    imported_character.position = Vector3.ZERO
    character_root.add_child(imported_character)

    # Align the imported model's actual lowest mesh point with the capsule feet.
    # This avoids relying on an assumed origin in third-party GLB files.
    var model_bounds := _get_visual_bounds(imported_character, imported_character)
    if model_bounds.size.y > 0.05:
        imported_character.position.y = -model_bounds.position.y

    character_skeleton = _find_skeleton(imported_character)
    if character_skeleton == null:
        push_error("Generated player GLB has no Skeleton3D.")
        imported_character.queue_free()
        return

    var required_bones := [
        "Chest", "Head",
        "LeftUpperLeg", "LeftLowerLeg",
        "RightUpperLeg", "RightLowerLeg",
        "LeftUpperArm", "LeftLowerArm",
        "RightUpperArm", "RightLowerArm"
    ]
    for bone_name in required_bones:
        var bone_index := character_skeleton.find_bone(bone_name)
        if bone_index >= 0:
            character_bone_indices[bone_name] = bone_index

    if old_visual != null:
        old_visual.visible = false

func _get_visual_bounds(root: Node3D, current: Node) -> AABB:
    var result := AABB()
    var has_bounds := false
    if current is MeshInstance3D:
        var mesh_instance := current as MeshInstance3D
        if mesh_instance.mesh != null:
            var mesh_bounds := mesh_instance.get_aabb()
            for ix in range(2):
                for iy in range(2):
                    for iz in range(2):
                        var corner := mesh_bounds.position + Vector3(
                            mesh_bounds.size.x * float(ix),
                            mesh_bounds.size.y * float(iy),
                            mesh_bounds.size.z * float(iz)
                        )
                        var local_corner := root.to_local(mesh_instance.to_global(corner))
                        if not has_bounds:
                            result = AABB(local_corner, Vector3.ZERO)
                            has_bounds = true
                        else:
                            result = result.expand(local_corner)
    for child in current.get_children():
        var child_bounds := _get_visual_bounds(root, child)
        if child_bounds.size != Vector3.ZERO:
            if not has_bounds:
                result = child_bounds
                has_bounds = true
            else:
                result = result.merge(child_bounds)
    return result

func _find_skeleton(root: Node) -> Skeleton3D:
    if root is Skeleton3D:
        return root as Skeleton3D
    for child in root.get_children():
        var found := _find_skeleton(child)
        if found != null:
            return found
    return null

func _get_walk_cycle_speed() -> float:
    if character_animation_player != null and walk_animation_name != "":
        var clip := character_animation_player.get_animation(walk_animation_name)
        if clip != null and clip.length > 0.01:
            return walk_stride_length / clip.length
    # Safe fallback if the animated model cannot be loaded.
    return move_speed

func _set_bone_rotation(bone_name: String, axis: Vector3, angle: float) -> void:
    if character_skeleton == null or not character_bone_indices.has(bone_name):
        return
    var bone_index: int = character_bone_indices[bone_name]
    character_skeleton.set_bone_pose_rotation(bone_index, Quaternion(axis, angle))

func _animate_character(delta: float, horizontal_speed: float, sprinting: bool) -> void:
    if character_skeleton == null:
        return

    animation_clock += delta
    for bone_name in character_bone_indices.keys():
        var bone_index: int = character_bone_indices[bone_name]
        character_skeleton.set_bone_pose_rotation(bone_index, Quaternion.IDENTITY)

    var moving := horizontal_speed > 0.05
    var intensity := clampf(horizontal_speed / (sprint_speed if sprinting else move_speed), 0.0, 1.0)
    var phase := animation_clock * (10.0 if sprinting else 7.0)
    var breath := sin(animation_clock * 2.2) * 0.018
    _set_bone_rotation("Chest", Vector3.FORWARD, breath)
    _set_bone_rotation("Head", Vector3.UP, sin(animation_clock * 1.1) * 0.012)

    if moving:
        var amplitude := 0.70 if sprinting else 0.42
        var swing := sin(phase) * amplitude * intensity
        _set_bone_rotation("LeftUpperLeg", Vector3.RIGHT, swing)
        _set_bone_rotation("RightUpperLeg", Vector3.RIGHT, -swing)
        _set_bone_rotation("LeftLowerLeg", Vector3.RIGHT, maxf(0.0, -swing) * 0.58)
        _set_bone_rotation("RightLowerLeg", Vector3.RIGHT, maxf(0.0, swing) * 0.58)
        _set_bone_rotation("LeftUpperArm", Vector3.RIGHT, -swing * 0.72)
        _set_bone_rotation("RightUpperArm", Vector3.RIGHT, swing * 0.72)
        _set_bone_rotation("LeftLowerArm", Vector3.RIGHT, -0.10)
        _set_bone_rotation("RightLowerArm", Vector3.RIGHT, -0.10)

    if punch_timer > 0.0:
        # A brief stylized game pose, with no realistic combat choreography.
        var punch_progress := 1.0 - punch_timer / 0.32
        var punch_strength := sin(clampf(punch_progress, 0.0, 1.0) * PI)
        _set_bone_rotation("Chest", Vector3.FORWARD, -0.06 * punch_strength)
        _set_bone_rotation("RightUpperArm", Vector3.RIGHT, -0.95 * punch_strength - 0.12)
        _set_bone_rotation("RightUpperArm", Vector3.FORWARD, -0.22 * punch_strength)
        _set_bone_rotation("RightLowerArm", Vector3.RIGHT, -0.72 * punch_strength)
        _set_bone_rotation("LeftUpperArm", Vector3.RIGHT, -0.28)
        _set_bone_rotation("LeftLowerArm", Vector3.RIGHT, -0.48)
