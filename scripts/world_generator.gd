extends Node3D
## Lightweight procedural city with streets, sidewalks, detailed facades, people and parked cars.

@export var city_blocks: int = 7
@export var block_size: float = 42.0
@export var road_width: float = 12.0
@export var seed_value: int = 2026

var rng := RandomNumberGenerator.new()
var building_materials: Array[StandardMaterial3D] = []
var window_material: StandardMaterial3D
var trim_material: StandardMaterial3D
var road_material: StandardMaterial3D
var sidewalk_material: StandardMaterial3D

func _ready() -> void:
    rng.seed = seed_value
    _make_materials()
    _build_city()

func _make_materials() -> void:
    for color in [Color(0.68, 0.57, 0.43), Color(0.48, 0.52, 0.55), Color(0.72, 0.69, 0.60), Color(0.34, 0.42, 0.48), Color(0.60, 0.48, 0.38), Color(0.75, 0.73, 0.67)]:
        var mat := StandardMaterial3D.new()
        mat.albedo_color = color
        mat.roughness = 0.86
        building_materials.append(mat)
    window_material = _material(Color(0.10, 0.22, 0.29), 0.28)
    trim_material = _material(Color(0.82, 0.78, 0.68))
    road_material = _material(Color(0.105, 0.115, 0.125))
    sidewalk_material = _material(Color(0.48, 0.48, 0.45))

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
        for j in range(city_blocks):
            var lane := -half + (j + 0.5) * block_size
            _add_box("CenterLine", Vector3(4.0, 0.025, 0.16), Vector3(lane, 0.105, p), _material(Color(0.92, 0.78, 0.42)), false)
            _add_box("CenterLine", Vector3(0.16, 0.025, 4.0), Vector3(p, 0.11, lane), _material(Color(0.92, 0.78, 0.42)), false)
        _streetlight(Vector3(p + road_width * 0.5 + 2.1, 0, p + road_width * 0.5 + 2.1))

    for x in range(city_blocks):
        for z in range(city_blocks):
            var center := Vector3(-half + (x + 0.5) * block_size, 0, -half + (z + 0.5) * block_size)
            _make_block(center)
    _populate_streets(half)

func _make_block(center: Vector3) -> void:
    var count := rng.randi_range(1, 2)
    for n in range(count):
        var width := rng.randf_range(10.0, 17.0)
        var depth := rng.randf_range(10.0, 17.0)
        var height := rng.randf_range(10.0, 34.0)
        var offset := Vector3(rng.randf_range(-7, 7), height * 0.5, rng.randf_range(-7, 7))
        var building_pos := center + offset
        var mat: StandardMaterial3D = building_materials[rng.randi_range(0, building_materials.size() - 1)]
        _add_box("Building", Vector3(width, height, depth), building_pos, mat, true)
        _add_box("RoofRim", Vector3(width + 0.5, 0.35, depth + 0.5), building_pos + Vector3(0, height * 0.5, 0), trim_material, false)
        _facade(building_pos, width, height, depth)
        _add_box("Shopfront", Vector3(width * 0.55, 2.6, 0.12), building_pos + Vector3(0, -height * 0.5 + 1.45, -depth * 0.505), window_material, false)
        _add_box("Awning", Vector3(width * 0.72, 0.22, 1.1), building_pos + Vector3(0, -height * 0.5 + 3.1, -depth * 0.58), _material(Color(0.55, 0.18, 0.12)), false)

func _facade(pos: Vector3, width: float, height: float, depth: float) -> void:
    var floors: int = maxi(1, int(height / 3.2))
    var columns: int = maxi(2, int(width / 2.8))
    for floor_i in range(floors):
        var y: float = -height * 0.5 + 2.1 + floor_i * 3.0
        if y > height * 0.5 - 0.7:
            continue
        for col in range(columns):
            var x: float = -width * 0.5 + (col + 0.5) * width / float(columns)
            _add_box("FacadeWindow", Vector3(1.15, 1.35, 0.08), pos + Vector3(x, y, -depth * 0.505), window_material, false)
            _add_box("WindowSill", Vector3(1.3, 0.10, 0.14), pos + Vector3(x, y - 0.76, -depth * 0.51), trim_material, false)
            _add_box("SideWindow", Vector3(0.08, 1.25, 1.0), pos + Vector3(width * 0.505, y, x * depth / width), window_material, false)

func _populate_streets(half: float) -> void:
    for i in range(16):
        var p := rng.randf_range(-half + 8, half - 8)
        var q := rng.randf_range(-half + 8, half - 8)
        _person(Vector3(p, 0.28, q), rng.randf_range(0, TAU))
    for i in range(12):
        var p := rng.randf_range(-half + 8, half - 8)
        var q := rng.randf_range(-half + 8, half - 8)
        _car(Vector3(p, 0.12, q), rng.randf_range(0, TAU))

func _person(pos: Vector3, yaw: float) -> void:
    var person := Node3D.new()
    person.position = pos
    person.rotation.y = yaw
    add_child(person)
    var shirt := _material([Color(0.12, 0.32, 0.68), Color(0.65, 0.20, 0.15), Color(0.18, 0.48, 0.30), Color(0.68, 0.58, 0.32)][rng.randi_range(0, 3)])
    _child_box(person, Vector3(0.42, 0.68, 0.25), Vector3(0, 0.88, 0), shirt)
    _child_sphere(person, Vector3(0, 1.38, 0), Vector3(0.27, 0.29, 0.26), _material(Color(0.68, 0.49, 0.36)))
    _child_box(person, Vector3(0.17, 0.58, 0.19), Vector3(-0.12, 0.32, 0), _material(Color(0.12, 0.13, 0.16)))
    _child_box(person, Vector3(0.17, 0.58, 0.19), Vector3(0.12, 0.32, 0), _material(Color(0.12, 0.13, 0.16)))

func _car(pos: Vector3, yaw: float) -> void:
    var car := Node3D.new()
    car.position = pos
    car.rotation.y = yaw
    add_child(car)
    var paint := _material([Color(0.65, 0.12, 0.10), Color(0.12, 0.25, 0.58), Color(0.72, 0.70, 0.62), Color(0.12, 0.13, 0.15), Color(0.15, 0.42, 0.28)][rng.randi_range(0, 4)], 0.35)
    _child_box(car, Vector3(1.85, 0.62, 3.7), Vector3(0, 0.62, 0), paint)
    _child_box(car, Vector3(1.48, 0.72, 1.85), Vector3(0, 1.22, -0.18), _material(Color(0.13, 0.22, 0.28), 0.25))
    _child_box(car, Vector3(1.68, 0.12, 0.12), Vector3(0, 0.54, -1.88), _material(Color(0.92, 0.86, 0.62)))
    _child_box(car, Vector3(1.68, 0.12, 0.12), Vector3(0, 0.54, 1.88), _material(Color(0.65, 0.08, 0.06)))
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
    add_child(instance)
    if collision:
        var body := StaticBody3D.new()
        body.name = label + "_Body"
        body.position = pos
        var shape_node := CollisionShape3D.new()
        var shape := BoxShape3D.new()
        shape.size = size
        shape_node.shape = shape
        body.add_child(shape_node)
        add_child(body)
