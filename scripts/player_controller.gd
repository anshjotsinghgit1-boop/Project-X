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
    if character_animation_player != null and punch_animation_name != "":
        character_animation_player.play(punch_animation_name, 0.04)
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

    character_animation_player = _find_animation_player(imported_character)
    if character_animation_player == null:
        push_error("The animated GLB has no AnimationPlayer. Keeping the fallback capsule visible.")
        imported_character.queue_free()
        return

    if old_visual != null:
        old_visual.visible = false

    for animation_name in character_animation_player.get_animation_list():
        var clip := character_animation_player.get_animation(animation_name)
        if clip == null:
            continue
        var normalized_name := animation_name.to_lower()
        if normalized_name.contains("walk") or normalized_name.contains("run") or normalized_name.contains("idle"):
            clip.loop_mode = Animation.LOOP_LINEAR
        if normalized_name.contains("walk"):
            walk_animation_name = animation_name
        elif normalized_name.contains("run"):
            run_animation_name = animation_name
        elif normalized_name.contains("punch"):
            punch_animation_name = animation_name
        elif normalized_name.contains("idle"):
            idle_animation_name = animation_name

    if idle_animation_name != "":
        character_animation_player.play(idle_animation_name)
    elif walk_animation_name != "":
        character_animation_player.play(walk_animation_name)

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

func _find_animation_player(root: Node) -> AnimationPlayer:
    if root is AnimationPlayer:
        return root as AnimationPlayer
    for child in root.get_children():
        var found := _find_animation_player(child)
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

func _animate_character(_delta: float, horizontal_speed: float, sprinting: bool) -> void:
    if character_animation_player == null:
        return

    if punch_timer > 0.0 and punch_animation_name != "":
        if character_animation_player.current_animation != punch_animation_name:
            character_animation_player.play(punch_animation_name, 0.04)
        character_animation_player.speed_scale = 1.0
        return

    var moving := horizontal_speed > 0.05
    var target_animation := ""
    if moving:
        target_animation = run_animation_name if sprinting and run_animation_name != "" else walk_animation_name
    else:
        target_animation = idle_animation_name
    if target_animation == "" and not moving and walk_animation_name != "":
        target_animation = walk_animation_name
        if character_animation_player.current_animation != target_animation:
            character_animation_player.play(target_animation, 0.12)
        character_animation_player.speed_scale = 0.0
        return
    if target_animation == "":
        return

    if character_animation_player.current_animation != target_animation:
        character_animation_player.play(target_animation, 0.12)

    if moving:
        var base_speed := maxf(_get_walk_cycle_speed(), 0.05)
        character_animation_player.speed_scale = clampf(horizontal_speed / base_speed, 0.05, 2.0)
    else:
        character_animation_player.speed_scale = 1.0
