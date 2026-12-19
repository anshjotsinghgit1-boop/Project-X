extends Node3D
## Lightweight procedural city with streets, sidewalks, detailed facades, people and parked cars.

@export var city_blocks: int = 15
@export var block_size: float = 42.0
@export var road_width: float = 12.0
@export var seed_value: int = 2026

var rng := RandomNumberGenerator.new()
var building_materials: Array[StandardMaterial3D] = []
var window_material: StandardMaterial3D
var trim_material: StandardMaterial3D
var road_material: StandardMaterial3D
var sidewalk_material: StandardMaterial3D
var pedestrians: Array[Node3D] = []
var traffic_cars: Array[Node3D] = []
var city_half_extent: float = 0.0
var vehicle_contact_timer: float = 0.0
# Stream block geometry around the player instead of keeping every building resident.
var active_chunk_root: Node3D
var loaded_chunks: Dictionary = {}
var streaming_timer: float = 0.0
var streaming_busy: bool = false
var using_bandra_data: bool = false
const CHUNK_LOAD_RADIUS: int = 2
const CHUNK_UNLOAD_RADIUS: int = 3

func _ready() -> void:
    # Let the main scene, camera and HUD render before building the city.
    # Building hundreds of procedural meshes in _ready() can leave mobile
    # devices showing only the black Android launch surface.
    await get_tree().process_frame
    if not is_inside_tree():
        return
    rng.seed = seed_value
    city_half_extent = city_blocks * block_size * 0.5
    _make_materials()
    if FileAccess.file_exists("res://assets/cities/bandra_west/manifest.json"):
        using_bandra_data = true
        city_half_extent = 500.0
        var runtime_script := load("res://scripts/bandra_city_runtime.gd")
        if runtime_script != null:
            var runtime := Node3D.new()
            runtime.name = "BandraCityRuntime"
            runtime.set_script(runtime_script)
            add_child(runtime)
        else:
            push_error("Bandra city runtime script could not be loaded.")
    else:
        _build_city()

func _process(delta: float) -> void:
    vehicle_contact_timer = maxf(0.0, vehicle_contact_timer - delta)
    var check_vehicle_contacts := vehicle_contact_timer <= 0.0
    if check_vehicle_contacts:
        vehicle_contact_timer = 0.2
    var limit: float = city_half_extent + road_width + 7.0
    var player := get_node_or_null("../Player") as CharacterBody3D
    streaming_timer -= delta
    if player != null and not using_bandra_data and streaming_timer <= 0.0 and not streaming_busy:
        streaming_timer = 0.75
        _stream_city_chunks()
    for person: Node3D in pedestrians:
        if not is_instance_valid(person):
            continue
        var direction: Vector3 = person.get_meta("walk_direction", Vector3.FORWARD)
        var speed: float = float(person.get_meta("walk_speed", 1.0))
        var angry := bool(person.get_meta("angry", false))
        if angry and player != null and not bool(player.get("is_in_vehicle")):
            var toward_player := player.global_position - person.global_position
            toward_player.y = 0.0
            if toward_player.length() > 0.1:
                direction = toward_player.normalized()
                speed = 2.35
                person.rotation.y = atan2(-direction.x, -direction.z)
                person.set_meta("walk_direction", direction)
            var attack_cooldown := maxf(0.0, float(person.get_meta("attack_cooldown", 0.0)) - delta)
            if toward_player.length() < 1.75 and attack_cooldown <= 0.0:
                if player.has_method("take_damage"):
                    player.take_damage(6.0)
                person.set_meta("attack_cooldown", 1.15)
        person.position += direction * speed * delta
        if not angry:
            if direction.x > 0.5 and person.position.x > limit:
                person.position.x = -limit
            elif direction.x < -0.5 and person.position.x < -limit:
                person.position.x = limit
            elif direction.z > 0.5 and person.position.z > limit:
                person.position.z = -limit
            elif direction.z < -0.5 and person.position.z < -limit:
                person.position.z = limit
        else:
            var hit_cooldown := maxf(0.0, float(person.get_meta("car_hit_cooldown", 0.0)) - delta)
            person.set_meta("car_hit_cooldown", hit_cooldown)
        var npc_anim: AnimationPlayer = null
        var anim_meta = person.get_meta("walk_animation_player", null)
        if anim_meta is AnimationPlayer:
            npc_anim = anim_meta
        var npc_skeleton: Skeleton3D = null
        var skeleton_meta = person.get_meta("walk_skeleton", null)
        if skeleton_meta is Skeleton3D:
            npc_skeleton = skeleton_meta
        if npc_anim != null:
            var npc_walk_name := str(person.get_meta("walk_animation_name", ""))
            if npc_walk_name != "" and npc_anim.current_animation != npc_walk_name:
                npc_anim.play(npc_walk_name)
            npc_anim.speed_scale = clampf(speed / 1.15, 0.5, 1.8)
        elif npc_skeleton != null:
            var skeleton_phase: float = float(person.get_meta("walk_phase", 0.0)) + delta * speed * 5.5
            person.set_meta("walk_phase", skeleton_phase)
            _animate_pedestrian_skeleton(npc_skeleton, skeleton_phase, angry)
        elif person.has_node("LeftLegPivot") and person.has_node("RightLegPivot") and person.has_node("LeftArmPivot") and person.has_node("RightArmPivot"):
            var phase: float = float(person.get_meta("walk_phase", 0.0)) + delta * speed * 5.5
            person.set_meta("walk_phase", phase)
            var swing: float = sin(phase) * (0.62 if angry else 0.48)
            var left_leg: Node3D = person.get_node("LeftLegPivot")
            var right_leg: Node3D = person.get_node("RightLegPivot")
            var left_arm: Node3D = person.get_node("LeftArmPivot")
            var right_arm: Node3D = person.get_node("RightArmPivot")
            left_leg.rotation.x = swing
            right_leg.rotation.x = -swing
            left_arm.rotation.x = -swing * 0.7
            right_arm.rotation.x = swing * 0.7

        # Arcade-style vehicle contact: a short knockback and health reduction, no graphic effects.
        if player != null and check_vehicle_contacts:
            for car: Node3D in traffic_cars:
                if not is_instance_valid(car):
                    continue
                var car_speed := float(car.get_meta("drive_speed", 0.0))
                if car_speed < 3.0 or float(person.get_meta("car_hit_cooldown", 0.0)) > 0.0:
                    continue
                if person.global_position.distance_to(car.global_position) < 2.0:
                    _damage_person(person, 40.0)
                    person.set_meta("car_hit_cooldown", 1.25)
                    var push_dir: Vector3 = car.get_meta("drive_direction", Vector3.FORWARD)
                    if bool(car.get_meta("player_controlled", false)):
                        push_dir = Vector3(sin(player.rotation.y), 0.0, -cos(player.rotation.y))
                    person.position += push_dir.normalized() * 2.2
                    if player.has_method("add_power"):
                        player.add_power(12.0)
                    break

    for car: Node3D in traffic_cars:
        if bool(car.get_meta("player_controlled", false)):
            continue
        var direction: Vector3 = car.get_meta("drive_direction", Vector3.FORWARD)
        var speed: float = float(car.get_meta("drive_speed", 3.0))
        car.position += direction * speed * delta
        if direction.x > 0.5 and car.position.x > limit:
            car.position.x = -limit
        elif direction.x < -0.5 and car.position.x < -limit:
            car.position.x = limit
        elif direction.z > 0.5 and car.position.z > limit:
            car.position.z = -limit
        elif direction.z < -0.5 and car.position.z < -limit:
            car.position.z = limit

func _make_materials() -> void:
    # Muted architectural palette with fine concrete/plaster surface breakup.
    var facade_noise := FastNoiseLite.new()
    facade_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
    facade_noise.frequency = 0.11
    facade_noise.fractal_octaves = 3
    var facade_texture := NoiseTexture2D.new()
    facade_texture.width = 256
    facade_texture.height = 256
    facade_texture.seamless = true
    facade_texture.noise = facade_noise
    for color in [Color(0.53, 0.48, 0.40), Color(0.38, 0.41, 0.43), Color(0.58, 0.55, 0.48), Color(0.29, 0.34, 0.37), Color(0.47, 0.37, 0.29), Color(0.61, 0.59, 0.53)]:
        var mat := StandardMaterial3D.new()
        mat.albedo_color = color
        mat.albedo_texture = facade_texture
        mat.roughness = 0.94
        mat.uv1_scale = Vector3(2.5, 2.5, 2.5)
        building_materials.append(mat)
    window_material = _material(Color(0.055, 0.11, 0.15), 0.18)
    trim_material = _material(Color(0.57, 0.54, 0.47), 0.92)
    # Realistic charcoal asphalt, warm concrete pavements and crisp road paint.
    road_material = _make_road_material()
    sidewalk_material = _material(Color(0.49, 0.48, 0.44), 0.96)

func _material(color: Color, rough: float = 0.85) -> StandardMaterial3D:
    var mat := StandardMaterial3D.new()
    mat.albedo_color = color
    mat.roughness = rough
    return mat

func _build_city() -> void:
    var span := city_blocks * block_size
    var half := span * 0.5
    _add_box("Ground", Vector3(span + road_width + 8, 1.0, span + road_width + 8), Vector3(0, -0.55, 0), _material(Color(0.20, 0.27, 0.20)), true)

    for i in range(city_blocks + 1):
        var p := -half + i * block_size
        _add_box("Road_EastWest", Vector3(span + road_width, 0.14, road_width), Vector3(0, 0.02, p), road_material, false)
        _add_box("Road_NorthSouth", Vector3(road_width, 0.14, span + road_width), Vector3(p, 0.025, 0), road_material, false)
        _add_box("Sidewalk_EW_A", Vector3(span + road_width, 0.24, 2.2), Vector3(0, 0.13, p - road_width * 0.5 - 1.1), sidewalk_material, false)
        _add_box("Sidewalk_EW_B", Vector3(span + road_width, 0.24, 2.2), Vector3(0, 0.13, p + road_width * 0.5 + 1.1), sidewalk_material, false)
        _add_box("Sidewalk_NS_A", Vector3(2.2, 0.24, span + road_width), Vector3(p - road_width * 0.5 - 1.1, 0.13, 0), sidewalk_material, false)
        _add_box("Sidewalk_NS_B", Vector3(2.2, 0.24, span + road_width), Vector3(p + road_width * 0.5 + 1.1, 0.13, 0), sidewalk_material, false)

        # Raised concrete kerbs visually separate the carriageway from pavements.
        var curb_mat := _material(Color(0.72, 0.70, 0.64), 0.9)
        for side in [-1.0, 1.0]:
            _add_box("Kerb_EW", Vector3(span + road_width, 0.22, 0.28), Vector3(0, 0.20, p + side * (road_width * 0.5)), curb_mat, false)
            _add_box("Kerb_NS", Vector3(0.28, 0.22, span + road_width), Vector3(p + side * (road_width * 0.5), 0.20, 0), curb_mat, false)

        # White edge lines run along each carriageway.
        var white_paint := _material(Color(0.91, 0.91, 0.86), 0.72)
        var yellow_paint := _material(Color(0.98, 0.76, 0.16), 0.7)
        for side in [-1.0, 1.0]:
            _add_box("RoadEdgeLine_EW", Vector3(span + road_width, 0.025, 0.13), Vector3(0, 0.112, p + side * 5.25), white_paint, false)
            _add_box("RoadEdgeLine_NS", Vector3(0.13, 0.025, span + road_width), Vector3(p + side * 5.25, 0.115, 0), white_paint, false)

        # Broken double-yellow centre markings, with realistic gaps.
        for j in range(0, city_blocks * 2, 2):
            var dash_x := -half + (float(j) + 0.5) * block_size * 0.5
            var dash_z := dash_x
            _add_box("DoubleYellow_EW_A", Vector3(5.2, 0.028, 0.09), Vector3(dash_x, 0.115, p - 0.12), yellow_paint, false)
            _add_box("DoubleYellow_EW_B", Vector3(5.2, 0.028, 0.09), Vector3(dash_x, 0.115, p + 0.12), yellow_paint, false)
            _add_box("DoubleYellow_NS_A", Vector3(0.09, 0.028, 5.2), Vector3(p - 0.12, 0.12, dash_z), yellow_paint, false)
            _add_box("DoubleYellow_NS_B", Vector3(0.09, 0.028, 5.2), Vector3(p + 0.12, 0.12, dash_z), yellow_paint, false)

        # Painted stop bars before junctions.
        for side in [-1.0, 1.0]:
            _add_box("StopBar_EW", Vector3(0.18, 0.03, 4.7), Vector3(p + side * 7.0, 0.12, p), white_paint, false)
            _add_box("StopBar_NS", Vector3(4.7, 0.03, 0.18), Vector3(p, 0.12, p + side * 7.0), white_paint, false)

        _streetlight(Vector3(p + road_width * 0.5 + 2.1, 0, p + road_width * 0.5 + 2.1))
        if i % 2 == 0:
            _crosswalk(Vector3(p, 0.12, p))

    _junction_details(half)
    _add_road_surface_details(half)

    # Buildings are generated in nearby chunks over multiple frames.
    # Roads remain a lightweight continuous grid so there are no loading screens.
    _stream_city_chunks()
    _populate_streets(half)
    _car(Vector3(-21, 0.0, -25.0), Vector3.ZERO, 0.0)
    traffic_cars.back().set_meta("drive_speed", 0.0)
    _add_street_props(half)

func _make_road_material() -> StandardMaterial3D:
    var material := _material(Color(0.19, 0.20, 0.205), 0.98)
    # Fine procedural asphalt grain keeps the large road surfaces from looking
    # like flat charcoal slabs while remaining a single draw surface per road.
    var noise := FastNoiseLite.new()
    noise.noise_type = FastNoiseLite.TYPE_CELLULAR
    noise.frequency = 0.075
    noise.cellular_distance_function = FastNoiseLite.DISTANCE_EUCLIDEAN
    var texture := NoiseTexture2D.new()
    texture.width = 256
    texture.height = 256
    texture.seamless = true
    texture.noise = noise
    material.albedo_texture = texture
    material.uv1_scale = Vector3(3.0, 3.0, 3.0)
    return material

func _add_road_surface_details(half: float) -> void:
    # Batch all small road details into one mesh instead of spawning thousands
    # of individual nodes on Android.
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var white := Color(0.82, 0.83, 0.80)
    var joint := Color(0.43, 0.43, 0.40)
    var drain := Color(0.075, 0.085, 0.09)
    var metal := Color(0.22, 0.24, 0.25)
    for road_index in range(city_blocks + 1):
        var p := -half + float(road_index) * block_size
        for segment in range(city_blocks * 2):
            var along := -half + float(segment) * block_size * 0.5 + block_size * 0.25
            if fposmod(absf(along - p), block_size) < 8.0:
                continue
            _append_detail_box(surface, Vector3(3.2, 0.022, 0.10), Vector3(along, 0.115, p - 2.85), white)
            _append_detail_box(surface, Vector3(3.2, 0.022, 0.10), Vector3(along, 0.115, p + 2.85), white)
            _append_detail_box(surface, Vector3(0.10, 0.022, 3.2), Vector3(p - 2.85, 0.12, along), white)
            _append_detail_box(surface, Vector3(0.10, 0.022, 3.2), Vector3(p + 2.85, 0.12, along), white)
        for segment in range(city_blocks * 2):
            var along := -half + float(segment) * block_size * 0.5 + block_size * 0.25
            for side in [-1.0, 1.0]:
                var edge: float = p + float(side) * (road_width * 0.5 + 1.1)
                _append_detail_box(surface, Vector3(0.035, 0.012, 2.0), Vector3(along, 0.255, edge), joint)
                _append_detail_box(surface, Vector3(2.0, 0.012, 0.035), Vector3(edge, 0.255, along), joint)
        for segment in range(city_blocks):
            var along := -half + float(segment) * block_size + block_size * 0.5
            for side in [-1.0, 1.0]:
                var edge: float = p + float(side) * (road_width * 0.5 - 0.22)
                _append_detail_box(surface, Vector3(1.05, 0.035, 0.28), Vector3(along, 0.145, edge), drain)
                _append_detail_box(surface, Vector3(0.28, 0.035, 1.05), Vector3(edge, 0.15, along), drain)
                for slot in range(5):
                    var offset := (float(slot) - 2.0) * 0.16
                    _append_detail_box(surface, Vector3(0.035, 0.012, 0.22), Vector3(along + offset, 0.17, edge), metal)
                    _append_detail_box(surface, Vector3(0.22, 0.012, 0.035), Vector3(edge, 0.175, along + offset), metal)
    for ix in range(city_blocks):
        for iz in range(city_blocks):
            var centre := Vector3(-half + (float(ix) + 0.5) * block_size, 0.13, -half + (float(iz) + 0.5) * block_size)
            _append_detail_box(surface, Vector3(0.9, 0.035, 0.9), centre, metal)
            for groove in range(4):
                var inset := 0.12 + float(groove) * 0.12
                _append_detail_box(surface, Vector3(0.62 - float(groove) * 0.10, 0.012, 0.025), centre + Vector3(0, 0.025, inset - 0.3), drain)
    surface.generate_normals()
    var mesh := surface.commit()
    var details := MeshInstance3D.new()
    details.name = "BatchedRoadSurfaceDetails"
    details.mesh = mesh
    var detail_material := StandardMaterial3D.new()
    detail_material.vertex_color_use_as_albedo = true
    detail_material.roughness = 0.88
    details.material_override = detail_material
    add_child(details)

func _append_detail_box(surface: SurfaceTool, size: Vector3, centre: Vector3, color: Color) -> void:
    var half_size := size * 0.5
    var corners: Array[Vector3] = [
        Vector3(-half_size.x, -half_size.y, -half_size.z),
        Vector3(half_size.x, -half_size.y, -half_size.z),
        Vector3(half_size.x, half_size.y, -half_size.z),
        Vector3(-half_size.x, half_size.y, -half_size.z),
        Vector3(-half_size.x, -half_size.y, half_size.z),
        Vector3(half_size.x, -half_size.y, half_size.z),
        Vector3(half_size.x, half_size.y, half_size.z),
        Vector3(-half_size.x, half_size.y, half_size.z)
    ]
    # Counter-clockwise winding from outside so Godot back-face culling
    # keeps every top, bottom and side face visible.
    var faces: Array = [
        [0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3],
        [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]
    ]
    for face: Array in faces:
        for index in [face[0], face[1], face[2], face[0], face[2], face[3]]:
            var corner: Vector3 = corners[int(index)]
            surface.set_color(color)
            surface.add_vertex(centre + corner)

func _junction_details(half: float) -> void:
    var paint := _material(Color(0.94, 0.94, 0.88), 0.72)
    var pole_mat := _material(Color(0.13, 0.15, 0.17), 0.82)
    var red_mat := _material(Color(0.92, 0.08, 0.06), 0.35)
    var amber_mat := _material(Color(1.0, 0.62, 0.08), 0.35)
    var green_mat := _material(Color(0.08, 0.78, 0.22), 0.35)
    var sign_mat := _material(Color(0.06, 0.24, 0.34), 0.75)
    # Detailed junctions every third block keep the mobile scene lightweight.
    for ix in range(0, city_blocks + 1, 3):
        var px := -half + float(ix) * block_size
        for iz in range(0, city_blocks + 1, 3):
            var pz := -half + float(iz) * block_size
            var center := Vector3(px, 0.0, pz)
            _crosswalk(center)
            _road_arrow(center + Vector3(0, 0.17, 10.0), 0.0, paint)
            _road_arrow(center + Vector3(0, 0.17, -10.0), PI, paint)
            _road_arrow(center + Vector3(-10.0, 0.17, 0), PI * 0.5, paint)
            _road_arrow(center + Vector3(10.0, 0.17, 0), -PI * 0.5, paint)
            _traffic_signal(center + Vector3(-7.0, 0.0, 7.0), pole_mat, red_mat, amber_mat, green_mat)
            _traffic_signal(center + Vector3(7.0, 0.0, -7.0), pole_mat, red_mat, amber_mat, green_mat)
            _street_sign(center + Vector3(-7.0, 0.0, -7.0), sign_mat)

func _road_arrow(pos: Vector3, yaw: float, mat: Material) -> void:
    var arrow := Node3D.new()
    arrow.position = pos
    arrow.rotation.y = yaw
    add_child(arrow)
    _child_box(arrow, Vector3(0.18, 0.035, 1.25), Vector3(0, 0, 0), mat)
    var left_head := MeshInstance3D.new()
    var left_mesh := BoxMesh.new()
    left_mesh.size = Vector3(0.16, 0.035, 0.58)
    left_head.mesh = left_mesh
    left_head.position = Vector3(-0.20, 0, -0.43)
    left_head.rotation.y = -0.62
    left_head.material_override = mat
    arrow.add_child(left_head)
    var right_head := MeshInstance3D.new()
    var right_mesh := BoxMesh.new()
    right_mesh.size = Vector3(0.16, 0.035, 0.58)
    right_head.mesh = right_mesh
    right_head.position = Vector3(0.20, 0, -0.43)
    right_head.rotation.y = 0.62
    right_head.material_override = mat
    arrow.add_child(right_head)

func _traffic_signal(pos: Vector3, pole_mat: Material, red_mat: Material, amber_mat: Material, green_mat: Material) -> void:
    _add_box("TrafficSignalPole", Vector3(0.12, 3.6, 0.12), pos + Vector3(0, 1.8, 0), pole_mat, false)
    _add_box("TrafficSignalHousing", Vector3(0.48, 1.12, 0.34), pos + Vector3(0, 3.25, 0), pole_mat, false)
    _add_box("TrafficLightRed", Vector3(0.23, 0.23, 0.08), pos + Vector3(0, 3.62, -0.20), red_mat, false)
    _add_box("TrafficLightAmber", Vector3(0.23, 0.23, 0.08), pos + Vector3(0, 3.29, -0.20), amber_mat, false)
    _add_box("TrafficLightGreen", Vector3(0.23, 0.23, 0.08), pos + Vector3(0, 2.96, -0.20), green_mat, false)

func _street_sign(pos: Vector3, sign_mat: Material) -> void:
    _add_box("StreetSignPost", Vector3(0.10, 2.7, 0.10), pos + Vector3(0, 1.35, 0), sign_mat, false)
    _add_box("StreetSignBoard", Vector3(1.65, 0.48, 0.12), pos + Vector3(0.62, 2.42, 0), sign_mat, false)
    var sign := Label3D.new()
    sign.text = "MAIN RD"
    sign.font_size = 34
    sign.pixel_size = 0.009
    sign.position = pos + Vector3(0.62, 2.28, -0.08)
    sign.modulate = Color.WHITE
    _attach_node(sign)

func _stream_city_chunks() -> void:
    if streaming_busy:
        return
    var player := get_node_or_null("../Player") as Node3D
    if player == null:
        return
    streaming_busy = true
    var half := city_blocks * block_size * 0.5
    var center_x := clampi(int(floor((player.global_position.x + half) / block_size)), 0, city_blocks - 1)
    var center_z := clampi(int(floor((player.global_position.z + half) / block_size)), 0, city_blocks - 1)

    # Keep a wider unload radius than load radius to prevent boundary pop-in.
    for key in loaded_chunks.keys():
        var chunk_key: Vector2i = key
        if maxi(absi(chunk_key.x - center_x), absi(chunk_key.y - center_z)) > CHUNK_UNLOAD_RADIUS:
            var old_chunk: Node3D = loaded_chunks[chunk_key]
            if is_instance_valid(old_chunk):
                old_chunk.queue_free()
            loaded_chunks.erase(chunk_key)

    # Build closest blocks first, yielding after every block to avoid a frame spike.
    for ring in range(CHUNK_LOAD_RADIUS + 1):
        for x in range(maxi(0, center_x - ring), mini(city_blocks, center_x + ring + 1)):
            for z in range(maxi(0, center_z - ring), mini(city_blocks, center_z + ring + 1)):
                if maxi(absi(x - center_x), absi(z - center_z)) != ring:
                    continue
                var key := Vector2i(x, z)
                if loaded_chunks.has(key):
                    continue
                var chunk := Node3D.new()
                chunk.name = "CityChunk_%d_%d" % [x, z]
                add_child(chunk)
                active_chunk_root = chunk
                # Stable per-block randomness means unloading and reloading never changes the city.
                rng.seed = int(seed_value) + x * 73856093 + z * 19349663
                var block_center := Vector3(-half + (float(x) + 0.5) * block_size, 0.0, -half + (float(z) + 0.5) * block_size)
                _make_block(block_center)
                active_chunk_root = null
                loaded_chunks[key] = chunk
                await get_tree().process_frame
    active_chunk_root = null
    streaming_busy = false

func _attach_node(node: Node) -> void:
    if active_chunk_root != null:
        active_chunk_root.add_child(node)
    else:
        add_child(node)

func _make_block(center: Vector3) -> void:
    if center.distance_to(Vector3(-84, 0, -84)) < 1.0:
        _landmark(center, "CITY GYM", Color(0.16, 0.32, 0.52))
        return
    if center.distance_to(Vector3(84, 0, -84)) < 1.0:
        _landmark(center, "AUTO GARAGE", Color(0.24, 0.28, 0.32))
        return
    if center.distance_to(Vector3(-84, 0, 84)) < 1.0:
        _landmark(center, "MUMBAI MARKET", Color(0.62, 0.31, 0.10))
        return
    if center.distance_to(Vector3(84, 0, 84)) < 1.0:
        _sports_ground(center)
        return
    if center.distance_to(Vector3(126, 0, -126)) < 1.0:
        _city_park(center)
        return
    if rng.randf() < 0.22:
        _house_block(center)
        return
    # One landmark tower per block prevents identical 16 m assets from intersecting.
    var count := 1
    for n in range(count):
        var width := rng.randf_range(12.0, 18.0)
        var depth := rng.randf_range(12.0, 18.0)
        var height := rng.randf_range(12.0, 42.0)
        var offset := Vector3(rng.randf_range(-7, 7), height * 0.5, rng.randf_range(-7, 7))
        var building_pos := center + offset
        var mat: StandardMaterial3D = building_materials[rng.randi_range(0, building_materials.size() - 1)]
        _add_glb_building(building_pos, Vector3(width, height, depth))

func _add_glb_building(pos: Vector3, _target_size: Vector3) -> void:
    # Reuse one Blender-generated, enterable Mumbai apartment tower for now.
    # Its origin is at ground level; the GLB includes a dedicated collision mesh.
    var building_path := "res://assets/buildings/mumbai_enterable_tower.glb"
    if ResourceLoader.exists(building_path):
        var packed := load(building_path) as PackedScene
        if packed != null:
            var building := packed.instantiate() as Node3D
            if building != null:
                building.name = "MumbaiEnterableTower"
                building.position = Vector3(pos.x, 0.0, pos.z)
                # Fit the reusable Blender tower to this plot instead of leaving
                # every copy at the same size and allowing neighbouring towers to overlap.
                building.scale = Vector3(
                    clampf(_target_size.x / 16.0, 0.78, 1.12),
                    clampf(_target_size.y / 16.0, 0.78, 1.75),
                    clampf(_target_size.z / 16.0, 0.78, 1.12)
                )
                _attach_node(building)
                _add_building_collision(building, building)
                return
    # Keep the previous lightweight fallback until the Blender asset has been generated.
    var wall := building_materials[rng.randi_range(0, building_materials.size() - 1)]
    _add_box("MumbaiProceduralBuilding", _target_size, pos, wall, true)
    _facade(pos, _target_size.x, _target_size.y, _target_size.z)

func _add_building_collision(root: Node3D, current: Node) -> void:
    for child in current.get_children():
        if child is MeshInstance3D:
            var mesh_instance := child as MeshInstance3D
            if mesh_instance.name.begins_with("COLLISION_") and mesh_instance.mesh != null:
                var shape := mesh_instance.mesh.create_trimesh_shape()
                if shape != null:
                    var body := StaticBody3D.new()
                    body.name = "BuildingCollision"
                    var collision := CollisionShape3D.new()
                    collision.shape = shape
                    body.add_child(collision)
                    root.add_child(body)
                    body.global_transform = mesh_instance.global_transform
                mesh_instance.visible = false
        _add_building_collision(root, child)
func _get_model_bounds(root: Node3D, current: Node) -> AABB:
    var result := AABB()
    var has_bounds := false
    if current is MeshInstance3D and (current as MeshInstance3D).mesh != null:
        var mesh_instance := current as MeshInstance3D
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
        var child_bounds := _get_model_bounds(root, child)
        if child_bounds.size != Vector3.ZERO:
            if not has_bounds:
                result = child_bounds
                has_bounds = true
            else:
                result = result.merge(child_bounds)
    return result

func _facade(pos: Vector3, width: float, height: float, depth: float) -> void:
    var floors: int = maxi(1, int(height / 3.2))
    var columns: int = maxi(2, int(width / 2.8))
    for floor_i in range(floors):
        var y: float = -height * 0.5 + 2.1 + floor_i * 3.0
        if y > height * 0.5 - 0.7:
            continue
        for col in range(columns):
            var x: float = -width * 0.5 + (col + 0.5) * width / float(columns)
            # Keep front and rear windows; omit per-window trim and balcony meshes
            # to reduce mobile draw calls while preserving facade detail.
            _add_box("FacadeWindow", Vector3(1.15, 1.35, 0.08), pos + Vector3(x, y, -depth * 0.505), window_material, false)
            _add_box("RearFacadeWindow", Vector3(1.15, 1.35, 0.08), pos + Vector3(x, y, depth * 0.505), window_material, false)

func _house_block(center: Vector3) -> void:
    var wall_colors: Array[Color] = [Color(0.78, 0.68, 0.52), Color(0.70, 0.73, 0.68), Color(0.75, 0.55, 0.39), Color(0.62, 0.66, 0.70)]
    for i in range(3):
        var width := rng.randf_range(7.0, 9.5)
        var depth := rng.randf_range(8.0, 10.0)
        var height := rng.randf_range(5.0, 7.0)
        var offset := Vector3(-10.0 + float(i) * 10.0, height * 0.5, rng.randf_range(-3.0, 3.0))
        var pos := center + offset
        var wall := _material(wall_colors[rng.randi_range(0, wall_colors.size() - 1)])
        _add_box("MumbaiHouse", Vector3(width, height, depth), pos, wall, true)
        _add_box("HouseRoof", Vector3(width + 0.35, 0.28, depth + 0.35), pos + Vector3(0, height * 0.5, 0), trim_material, false)
        _add_box("HouseDoor", Vector3(1.15, 2.25, 0.10), pos + Vector3(0, -height * 0.5 + 1.15, -depth * 0.505), _material(Color(0.25, 0.12, 0.07)), false)
        for side in [-1.0, 1.0]:
            _add_box("HouseWindow", Vector3(1.25, 1.0, 0.08), pos + Vector3(side * width * 0.28, 0.25, -depth * 0.51), window_material, false)
        _add_box("HousePorch", Vector3(width + 0.6, 0.16, 1.2), pos + Vector3(0, 2.0, -depth * 0.58), trim_material, false)
    _add_box("HouseCompoundWall", Vector3(31.0, 0.85, 0.25), center + Vector3(0, 0.42, -13.0), trim_material, false)
    _add_box("HouseGate", Vector3(3.2, 1.6, 0.18), center + Vector3(0, 0.8, -13.1), _material(Color(0.18, 0.20, 0.22)), false)

func _city_park(center: Vector3) -> void:
    var grass := _material(Color(0.12, 0.34, 0.17))
    var path := _material(Color(0.65, 0.62, 0.53))
    _add_box("CityParkGrass", Vector3(26.0, 0.18, 24.0), center + Vector3(0, 0.04, 0), grass, false)
    _add_box("ParkPath", Vector3(3.0, 0.08, 24.0), center + Vector3(0, 0.16, 0), path, false)
    for x in [-9.0, 9.0]:
        for z in [-8.0, 8.0]:
            _add_box("ParkTreeTrunk", Vector3(0.42, 2.4, 0.42), center + Vector3(x, 1.2, z), _material(Color(0.28, 0.17, 0.09)), false)
            var crown := MeshInstance3D.new()
            var sphere := SphereMesh.new()
            sphere.radius = 1.7
            sphere.height = 3.4
            crown.mesh = sphere
            crown.position = center + Vector3(x, 3.1, z)
            crown.material_override = grass
            _attach_node(crown)
    _add_box("ParkBenchSeat", Vector3(2.2, 0.16, 0.55), center + Vector3(5.0, 0.65, 0), _material(Color(0.30, 0.18, 0.09)), false)
    _add_box("ParkBenchBack", Vector3(2.2, 0.75, 0.12), center + Vector3(5.0, 1.0, 0.2), _material(Color(0.30, 0.18, 0.09)), false)
    var sign := Label3D.new()
    sign.text = "MUMBAI CITY PARK"
    sign.font_size = 48
    sign.pixel_size = 0.012
    sign.position = center + Vector3(0, 2.8, -12.0)
    sign.modulate = Color.WHITE
    _attach_node(sign)

func _crosswalk(center: Vector3) -> void:
    var paint := _material(Color(0.94, 0.94, 0.89), 0.72)
    for i in range(8):
        var offset := float(i) * 0.95 - 3.325
        _add_box("ZebraCrossingEW", Vector3(0.58, 0.035, 4.0), center + Vector3(offset, 0.15, -7.25), paint, false)
        _add_box("ZebraCrossingNS", Vector3(4.0, 0.035, 0.58), center + Vector3(-7.25, 0.15, offset), paint, false)

func _landmark(center: Vector3, sign_text: String, accent: Color) -> void:
    var base := _material(Color(0.62, 0.57, 0.48))
    var glass := _material(Color(0.08, 0.20, 0.25), 0.24)
    _add_box(sign_text + "_Building", Vector3(17.0, 8.0, 13.0), center + Vector3(0, 4.0, 0), base, true)
    _add_box(sign_text + "_ShopGlass", Vector3(11.0, 3.0, 0.10), center + Vector3(0, 2.0, -6.56), glass, false)
    _add_box(sign_text + "_SignBoard", Vector3(14.0, 1.5, 0.32), center + Vector3(0, 6.0, -6.75), _material(accent), false)
    var sign := Label3D.new()
    sign.text = sign_text
    sign.font_size = 64
    sign.pixel_size = 0.012
    sign.position = center + Vector3(0, 5.62, -6.95)
    sign.modulate = Color.WHITE
    sign.outline_size = 8
    _attach_node(sign)
    for side in [-1.0, 1.0]:
        _add_box("ShopPillar", Vector3(0.55, 4.0, 0.55), center + Vector3(side * 7.2, 2.0, -6.6), trim_material, false)
    _add_box("ShopAwning", Vector3(17.5, 0.28, 1.7), center + Vector3(0, 4.0, -7.3), _material(accent), false)
    _add_box("RoofParapet", Vector3(17.5, 0.55, 13.5), center + Vector3(0, 8.25, 0), trim_material, false)

func _sports_ground(center: Vector3) -> void:
    var grass := _material(Color(0.12, 0.34, 0.16))
    var line := _material(Color(0.88, 0.88, 0.78))
    _add_box("SportsGround", Vector3(25.0, 0.18, 19.0), center + Vector3(0, 0.04, 0), grass, false)
    _add_box("FieldLineLong", Vector3(0.12, 0.025, 18.0), center + Vector3(0, 0.15, 0), line, false)
    _add_box("FieldLineSideA", Vector3(24.0, 0.025, 0.12), center + Vector3(0, 0.15, -9.0), line, false)
    _add_box("FieldLineSideB", Vector3(24.0, 0.025, 0.12), center + Vector3(0, 0.15, 9.0), line, false)
    for side in [-1.0, 1.0]:
        _add_box("GoalPost", Vector3(0.18, 2.2, 0.18), center + Vector3(side * 10.8, 1.1, 0), line, false)
    _add_box("GroundSign", Vector3(13.0, 1.3, 0.3), center + Vector3(0, 3.0, -10.0), _material(Color(0.12, 0.30, 0.17)), false)
    var sign := Label3D.new()
    sign.text = "SPORTS GROUND"
    sign.font_size = 56
    sign.pixel_size = 0.012
    sign.position = center + Vector3(0, 2.65, -10.2)
    sign.modulate = Color.WHITE
    _attach_node(sign)

func _add_street_props(half: float) -> void:
    var tree_mat := _material(Color(0.12, 0.34, 0.17))
    var trunk_mat := _material(Color(0.28, 0.18, 0.10))
    for i in range(36):
        var x := -half + 12.0 + float(i) * (city_blocks * block_size - 24.0) / 35.0
        var z := -half + road_width * 0.5 + 4.2
        _add_box("StreetTreeTrunk", Vector3(0.42, 2.4, 0.42), Vector3(x, 1.2, z), trunk_mat, false)
        var crown := MeshInstance3D.new()
        var sphere := SphereMesh.new()
        sphere.radius = 1.65
        sphere.height = 3.3
        crown.mesh = sphere
        crown.position = Vector3(x, 3.0, z)
        crown.material_override = tree_mat
        add_child(crown)
        if i % 2 == 0:
            _add_box("RoadsideVendorStall", Vector3(2.8, 1.6, 1.8), Vector3(x + 4.0, 0.9, z + 1.8), _material(Color(0.62, 0.25, 0.10)), false)
            _add_box("VendorCanopy", Vector3(3.1, 0.16, 2.1), Vector3(x + 4.0, 1.85, z + 1.8), _material(Color(0.83, 0.67, 0.32)), false)
            if i % 4 == 0:
                _add_box("StreetBinBody", Vector3(0.62, 0.82, 0.58), Vector3(x - 2.1, 0.41, z + 1.6), _material(Color(0.20, 0.28, 0.25)), false)
                _add_box("StreetBinLid", Vector3(0.68, 0.10, 0.64), Vector3(x - 2.1, 0.87, z + 1.6), _material(Color(0.12, 0.17, 0.16)), false)

func find_nearest_car(from_position: Vector3, max_distance: float) -> Node3D:
    var nearest: Node3D = null
    var best_distance := max_distance
    for car: Node3D in traffic_cars:
        var distance := from_position.distance_to(car.global_position)
        if distance < best_distance:
            best_distance = distance
            nearest = car
    return nearest

func react_to_punch(from_position: Vector3, forward: Vector3) -> bool:
    var nearest: Node3D = null
    var best_distance := 2.8
    for person: Node3D in pedestrians:
        var offset: Vector3 = person.global_position - from_position
        offset.y = 0.0
        var distance := offset.length()
        if distance < best_distance and distance > 0.01 and forward.dot(offset.normalized()) > 0.25:
            best_distance = distance
            nearest = person
    if nearest != null:
        _damage_person(nearest, 25.0)
        nearest.set_meta("angry", true)
        nearest.set_meta("attack_cooldown", 0.5)
        nearest.set_meta("walk_direction", (from_position - nearest.global_position).normalized())
        nearest.position += forward * 0.8
        nearest.rotation.y = atan2(-forward.x, -forward.z)
        return true
    return false

func _damage_person(person: Node3D, amount: float) -> void:
    if not is_instance_valid(person):
        return
    var health := maxf(0.0, float(person.get_meta("health", 100.0)) - amount)
    person.set_meta("health", health)
    person.set_meta("angry", true)
    if health <= 0.0:
        pedestrians.erase(person)
        person.queue_free()

func _populate_streets(half: float) -> void:
    # Pedestrians use the sidewalk strips beside the roads, not random building plots.
    for i in range(28):
        var lane_index: int = rng.randi_range(0, city_blocks)
        var lane: float = -half + lane_index * block_size
        var along: float = rng.randf_range(-half, half)
        var horizontal: bool = rng.randf() > 0.5
        var side: float = -1.0 if rng.randf() > 0.5 else 1.0
        var pos: Vector3
        var direction: Vector3
        if horizontal:
            pos = Vector3(along, 0.25, lane + side * (road_width * 0.5 + 1.65))
            direction = Vector3.RIGHT if rng.randf() > 0.5 else Vector3.LEFT
        else:
            pos = Vector3(lane + side * (road_width * 0.5 + 1.65), 0.25, along)
            direction = Vector3.FORWARD if rng.randf() > 0.5 else Vector3.BACK
        _person(pos, direction)

    # Four traffic streams use opposite lanes on the city grid.
    for i in range(5):
        var lane_index: int = rng.randi_range(0, city_blocks)
        var lane: float = -half + lane_index * block_size
        var x_pos_a: float = rng.randf_range(-half, half)
        var x_pos_b: float = rng.randf_range(-half, half)
        var z_pos_a: float = rng.randf_range(-half, half)
        var z_pos_b: float = rng.randf_range(-half, half)
        _car(Vector3(x_pos_a, 0.0, lane - 2.2), Vector3.RIGHT, -PI * 0.5)
        _car(Vector3(x_pos_b, 0.0, lane + 2.2), Vector3.LEFT, PI * 0.5)
        _car(Vector3(lane - 2.2, 0.0, z_pos_a), Vector3.BACK, PI)
        _car(Vector3(lane + 2.2, 0.0, z_pos_b), Vector3.FORWARD, 0.0)

func _person(pos: Vector3, direction: Vector3) -> void:
    var person := Node3D.new()
    person.position = pos
    person.rotation.y = atan2(-direction.x, -direction.z)
    person.set_meta("walk_direction", direction)
    person.set_meta("walk_speed", rng.randf_range(0.8, 1.55))
    person.set_meta("walk_phase", rng.randf_range(0.0, TAU))
    person.set_meta("health", 100.0)
    person.set_meta("angry", false)
    person.set_meta("attack_cooldown", 0.0)
    person.set_meta("car_hit_cooldown", 0.0)
    person.set_meta("walk_animation_player", "")
    person.set_meta("walk_animation_name", "")
    person.set_meta("walk_skeleton", "")
    add_child(person)
    pedestrians.append(person)

    # Use the same custom GLB as the player for every pedestrian.
    var character_scene := load("res://assets/characters/mumbai_player.glb") as PackedScene
    if character_scene != null:
        var character := character_scene.instantiate() as Node3D
        if character != null:
            character.name = "PedestrianCharacter"
            character.position = Vector3.ZERO
            character.scale = Vector3.ONE
            person.add_child(character)
            var npc_skeleton := _find_character_skeleton(character)
            if npc_skeleton != null:
                person.set_meta("walk_skeleton", npc_skeleton)
            var anim := _find_character_animation_player(character)
            if anim != null:
                var walk_name := ""
                for animation_name in anim.get_animation_list():
                    var clip := anim.get_animation(animation_name)
                    if clip != null and animation_name.to_lower().contains("walk"):
                        clip.loop_mode = Animation.LOOP_LINEAR
                        walk_name = animation_name
                        break
                if walk_name != "":
                    person.set_meta("walk_animation_player", anim)
                    person.set_meta("walk_animation_name", walk_name)
                    anim.play(walk_name)
                    anim.speed_scale = float(person.get_meta("walk_speed")) / 1.15
            return

    # Fallback procedural pedestrian if the custom GLB cannot be loaded.
    _build_fallback_pedestrian(person)


func _animate_pedestrian_skeleton(skeleton: Skeleton3D, phase: float, _angry: bool) -> void:
    var swing := sin(phase) * 0.38
    _set_pedestrian_bone(skeleton, "LeftUpperLeg", Vector3.RIGHT, swing)
    _set_pedestrian_bone(skeleton, "RightUpperLeg", Vector3.RIGHT, -swing)
    _set_pedestrian_bone(skeleton, "LeftLowerLeg", Vector3.RIGHT, maxf(0.0, -swing) * 0.5)
    _set_pedestrian_bone(skeleton, "RightLowerLeg", Vector3.RIGHT, maxf(0.0, swing) * 0.5)
    _set_pedestrian_bone(skeleton, "LeftUpperArm", Vector3.RIGHT, -swing * 0.7)
    _set_pedestrian_bone(skeleton, "RightUpperArm", Vector3.RIGHT, swing * 0.7)

func _set_pedestrian_bone(skeleton: Skeleton3D, bone_name: String, axis: Vector3, angle: float) -> void:
    var index := skeleton.find_bone(bone_name)
    if index >= 0:
        skeleton.set_bone_pose_rotation(index, Quaternion(axis, angle))

func _find_character_skeleton(root: Node) -> Skeleton3D:
    if root is Skeleton3D:
        return root as Skeleton3D
    for child in root.get_children():
        var found := _find_character_skeleton(child)
        if found != null:
            return found
    return null

func _find_character_animation_player(root: Node) -> AnimationPlayer:
    if root is AnimationPlayer:
        return root as AnimationPlayer
    for child in root.get_children():
        var found := _find_character_animation_player(child)
        if found != null:
            return found
    return null


func _build_fallback_pedestrian(person: Node3D) -> void:
    var shirt := _material(Color(0.18, 0.36, 0.62))
    var skin := _material(Color(0.62, 0.40, 0.29))
    var trousers := _material(Color(0.10, 0.11, 0.15))
    var hair := _material(Color(0.035, 0.027, 0.022))
    var shoe := _material(Color(0.035, 0.04, 0.045))
    _child_sphere(person, Vector3(0, 1.15, 0), Vector3(0.245, 0.38, 0.155), shirt)
    _child_sphere(person, Vector3(0, 1.78, 0), Vector3(0.235, 0.285, 0.22), skin)
    _child_sphere(person, Vector3(0, 1.91, 0.035), Vector3(0.24, 0.14, 0.225), hair)
    for side in [-1.0, 1.0]:
        var arm := Node3D.new()
        arm.name = "LeftArmPivot" if side < 0.0 else "RightArmPivot"
        arm.position = Vector3(side * 0.27, 1.39, 0)
        person.add_child(arm)
        _child_sphere(arm, Vector3(0, -0.32, 0), Vector3(0.105, 0.34, 0.105), shirt)
        var leg := Node3D.new()
        leg.name = "LeftLegPivot" if side < 0.0 else "RightLegPivot"
        leg.position = Vector3(side * 0.13, 0.82, 0)
        person.add_child(leg)
        _child_sphere(leg, Vector3(0, -0.40, 0), Vector3(0.105, 0.43, 0.115), trousers)
        _child_box(leg, Vector3(0.18, 0.10, 0.29), Vector3(0, -0.68, -0.045), shoe)

func _car(pos: Vector3, direction: Vector3, yaw: float) -> void:
    var vehicle_path := "res://assets/vehicles/mumbai_sedan.glb"
    if ResourceLoader.exists(vehicle_path):
        var packed := load(vehicle_path) as PackedScene
        if packed != null:
            var detailed_car := packed.instantiate() as Node3D
            if detailed_car != null:
                detailed_car.name = "MumbaiSedan"
                detailed_car.position = pos
                detailed_car.rotation.y = yaw
                detailed_car.set_meta("drive_direction", direction)
                detailed_car.set_meta("drive_speed", rng.randf_range(7.0, 11.5))
                add_child(detailed_car)
                traffic_cars.append(detailed_car)
                return

    # Procedural fallback if the Blender vehicle asset is not available.
    var car := Node3D.new()
    car.position = pos
    car.rotation.y = yaw
    car.set_meta("drive_direction", direction)
    car.set_meta("drive_speed", rng.randf_range(7.0, 11.5))
    add_child(car)
    traffic_cars.append(car)
    var paint_colors: Array[Color] = [Color(0.65, 0.12, 0.10), Color(0.12, 0.25, 0.58), Color(0.72, 0.70, 0.62), Color(0.12, 0.13, 0.15), Color(0.15, 0.42, 0.28)]
    var paint := _material(paint_colors[rng.randi_range(0, paint_colors.size() - 1)], 0.35)
    var glass := _material(Color(0.08, 0.16, 0.22), 0.22)
    _child_box(car, Vector3(1.85, 0.62, 3.7), Vector3(0, 0.62, 0), paint)
    _child_box(car, Vector3(1.48, 0.72, 1.85), Vector3(0, 1.22, -0.18), glass)
    _child_box(car, Vector3(1.68, 0.12, 0.12), Vector3(0, 0.54, -1.88), _material(Color(0.98, 0.90, 0.66), 0.25))
    _child_box(car, Vector3(1.68, 0.12, 0.12), Vector3(0, 0.54, 1.88), _material(Color(0.72, 0.06, 0.04), 0.3))
    for side in [-1, 1]:
        for end in [-1, 1]:
            var wheel := MeshInstance3D.new()
            var wheel_mesh := CylinderMesh.new()
            wheel_mesh.top_radius = 0.34
            wheel_mesh.bottom_radius = 0.34
            wheel_mesh.height = 0.20
            wheel.mesh = wheel_mesh
            wheel.position = Vector3(side * 0.94, 0.36, end * 1.2)
            wheel.rotation.z = PI * 0.5
            wheel.material_override = _material(Color(0.035, 0.04, 0.045))
            car.add_child(wheel)

func _streetlight(pos: Vector3) -> void:
    _add_box("LampPost", Vector3(0.12, 4.0, 0.12), pos + Vector3(0, 2, 0), _material(Color(0.16, 0.17, 0.18)), false)
    _add_box("LampArm", Vector3(0.9, 0.10, 0.12), pos + Vector3(0.38, 3.9, 0), _material(Color(0.16, 0.17, 0.18)), false)
    _add_box("Lamp", Vector3(0.38, 0.12, 0.38), pos + Vector3(0.72, 3.82, 0), _material(Color(0.95, 0.86, 0.58), 0.3), false)

func _child_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
    var mesh := BoxMesh.new()
    mesh.size = size
    var item := MeshInstance3D.new()
    item.mesh = mesh
    item.position = pos
    item.material_override = mat
    parent.add_child(item)

func _child_sphere(parent: Node3D, pos: Vector3, scale_value: Vector3, mat: Material) -> void:
    var item := MeshInstance3D.new()
    item.mesh = SphereMesh.new()
    item.position = pos
    item.scale = scale_value
    item.material_override = mat
    parent.add_child(item)

func _add_box(label: String, size: Vector3, pos: Vector3, mat: Material, collision: bool) -> void:
    var mesh := BoxMesh.new()
    mesh.size = size
    var instance := MeshInstance3D.new()
    instance.name = label
    instance.mesh = mesh
    instance.position = pos
    instance.material_override = mat
    _attach_node(instance)
    if collision:
        var body := StaticBody3D.new()
        body.name = label + "_Body"
        body.position = pos
        var shape_node := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = size
        shape_node.shape = shape
        body.add_child(shape_node)
        _attach_node(body)
