extends Node3D
## Deterministic procedural greybox city generator.

@export var city_blocks: int = 7
@export var block_size: float = 42.0
@export var road_width: float = 12.0
@export var seed_value: int = 2026

var rng := RandomNumberGenerator.new()
var building_materials: Array[StandardMaterial3D] = []

func _ready() -> void:
    rng.seed = seed_value
    _make_materials()
    _build_city()

func _make_materials() -> void:
    for color in [
        Color(0.34, 0.38, 0.42), Color(0.48, 0.45, 0.40),
        Color(0.62, 0.64, 0.66), Color(0.25, 0.31, 0.36),
        Color(0.52, 0.50, 0.46)
    ]:
        var mat := StandardMaterial3D.new()
        mat.albedo_color = color
        mat.roughness = 0.82
        building_materials.append(mat)

func _build_city() -> void:
    var half := city_blocks * block_size * 0.5
    _add_box("Ground", Vector3(city_blocks * block_size + road_width, 1.0, city_blocks * block_size + road_width), Vector3(0, -0.55, 0), Color(0.20, 0.27, 0.20), true)

    for i in range(city_blocks + 1):
        var p := -half + i * block_size
        _add_box("Road_X_%d" % i, Vector3(city_blocks * block_size + road_width, 0.12, road_width), Vector3(0, 0.02, p), Color(0.12, 0.13, 0.14), false)
        _add_box("Road_Z_%d" % i, Vector3(road_width, 0.12, city_blocks * block_size + road_width), Vector3(p, 0.025, 0), Color(0.12, 0.13, 0.14), false)
        for j in range(city_blocks):
            var lane_x := -half + (j + 0.5) * block_size
            _add_box("LaneMarkX", Vector3(5.0, 0.025, 0.18), Vector3(lane_x, 0.10, p), Color(0.86, 0.78, 0.48), false)
            _add_box("LaneMarkZ", Vector3(0.18, 0.025, 5.0), Vector3(p, 0.105, lane_x), Color(0.86, 0.78, 0.48), false)

    for x in range(city_blocks):
        for z in range(city_blocks):
            var center := Vector3(-half + (x + 0.5) * block_size, 0, -half + (z + 0.5) * block_size)
            _make_block(center)

func _make_block(center: Vector3) -> void:
    var count := rng.randi_range(1, 3)
    for n in range(count):
        var width := rng.randf_range(9.0, 17.0)
        var depth := rng.randf_range(9.0, 17.0)
        var height := rng.randf_range(8.0, 42.0)
        var offset := Vector3(rng.randf_range(-8, 8), height * 0.5, rng.randf_range(-8, 8))
        var mat := building_materials[rng.randi_range(0, building_materials.size() - 1)]
        _add_box("Building", Vector3(width, height, depth), center + offset, mat.albedo_color, true, mat)
        if height > 16.0:
            for floor_index in range(1, int(height / 4.0)):
                _add_box("WindowBand", Vector3(width * 0.82, 0.35, 0.04), center + offset + Vector3(0, -height * 0.5 + floor_index * 4.0, -depth * 0.501), Color(0.12, 0.22, 0.29), false)

func _add_box(label: String, size: Vector3, pos: Vector3, color: Color, collision: bool, material: Material = null) -> void:
    var mesh := BoxMesh.new()
    mesh.size = size
    var instance := MeshInstance3D.new()
    instance.name = label
    instance.mesh = mesh
    instance.position = pos
    if material == null:
        var mat := StandardMaterial3D.new()
        mat.albedo_color = color
        mat.roughness = 0.9
        instance.material_override = mat
    else:
        instance.material_override = material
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
