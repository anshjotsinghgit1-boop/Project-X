extends Node3D
## Loads nearby Bandra OSM chunks and their generated GLB building meshes.

@export var chunk_size := 200.0
@export var load_radius := 1
@export var unload_radius := 2
var player: Node3D
var loaded: Dictionary = {}
var timer := 0.0
var busy := false
var half_extent := 500.0
var road_material: StandardMaterial3D
var park_material: StandardMaterial3D
var ground_material: StandardMaterial3D

func _ready() -> void:
    player = get_parent().get_node_or_null("../Player") as Node3D
    road_material = _make_material(Color(0.105, 0.115, 0.12), 0.96)
    park_material = _make_material(Color(0.12, 0.31, 0.16), 0.95)
    ground_material = _make_material(Color(0.22, 0.27, 0.21), 1.0)
    var ground := MeshInstance3D.new()
    var plane := PlaneMesh.new()
    plane.size = Vector2(1000.0, 1000.0)
    ground.mesh = plane
    ground.position.y = -0.12
    ground.material_override = ground_material
    add_child(ground)
    if player == null:
        player = get_node_or_null("../../Player") as Node3D
    _stream()

func _process(delta: float) -> void:
    timer += delta
    if timer >= 0.5 and not busy:
        timer = 0.0
        _stream()

func _stream() -> void:
    if busy or player == null:
        return
    busy = true
    var centre_x := clampi(int(floor((player.global_position.x + half_extent) / chunk_size)), 0, 4)
    var centre_z := clampi(int(floor((player.global_position.z + half_extent) / chunk_size)), 0, 4)
    for key in loaded.keys():
        var coords: Vector2i = key
        if maxi(absi(coords.x-centre_x), absi(coords.y-centre_z)) > unload_radius:
            var old: Node3D = loaded[key]
            if is_instance_valid(old):
                old.queue_free()
            loaded.erase(key)
    for ring in range(load_radius + 1):
        for x in range(maxi(0, centre_x-ring), mini(5, centre_x+ring+1)):
            for z in range(maxi(0, centre_z-ring), mini(5, centre_z+ring+1)):
                if maxi(absi(x-centre_x), absi(z-centre_z)) != ring:
                    continue
                var key := Vector2i(x,z)
                if loaded.has(key):
                    continue
                await _load_chunk(key)
    busy = false

func _load_chunk(key: Vector2i) -> void:
    var folder := "res://assets/cities/bandra_west/chunks/"
    var stem := "%d_%d" % [key.x,key.y]
    var json_path := folder + stem + ".json"
    var root := Node3D.new()
    root.name = "BandraChunk_" + stem
    add_child(root)
    if FileAccess.file_exists(json_path):
        var file := FileAccess.open(json_path, FileAccess.READ)
        if file != null:
            var data = JSON.parse_string(file.get_as_text())
            if typeof(data) == TYPE_DICTIONARY:
                _build_roads(root, data.get("roads", []))
                _build_green_areas(root, data.get("greens", []))
    var glb_path := folder + stem + ".glb"
    if ResourceLoader.exists(glb_path):
        var packed := load(glb_path) as PackedScene
        if packed != null:
            var buildings := packed.instantiate()
            root.add_child(buildings)
            _add_collision_recursive(buildings)
    loaded[key] = root
    await get_tree().process_frame

func _build_roads(parent: Node3D, road_list: Array) -> void:
    var st := SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var count := 0
    for road in road_list:
        var points: Array = road.get("points", [])
        var width := clampf(float(road.get("width", 5.0)), 2.5, 28.0)
        for i in range(points.size()-1):
            var a := Vector2(float(points[i][0]), float(points[i][1]))
            var b := Vector2(float(points[i+1][0]), float(points[i+1][1]))
            var direction := b-a
            if direction.length() < 0.1:
                continue
            var side := Vector2(-direction.y, direction.x).normalized() * width * 0.5
            var a1 := Vector3(a.x+side.x, 0.015, a.y+side.y)
            var a2 := Vector3(a.x-side.x, 0.015, a.y-side.y)
            var b1 := Vector3(b.x+side.x, 0.015, b.y+side.y)
            var b2 := Vector3(b.x-side.x, 0.015, b.y-side.y)
            st.add_vertex(a1); st.add_vertex(b1); st.add_vertex(a2)
            st.add_vertex(b1); st.add_vertex(b2); st.add_vertex(a2)
            count += 1
    if count > 0:
        st.generate_normals()
        var mesh := st.commit()
        var roads := MeshInstance3D.new()
        roads.name = "OSMRoads"
        roads.mesh = mesh
        roads.material_override = road_material
        parent.add_child(roads)

func _build_green_areas(parent: Node3D, areas: Array) -> void:
    for area in areas:
        var ring: Array = area.get("footprint", [])
        if ring.size() < 3:
            continue
        var polygon := PackedVector2Array()
        for point in ring:
            polygon.append(Vector2(float(point[0]), float(point[1])))
        var indices := Geometry2D.triangulate_polygon(polygon)
        if indices.is_empty():
            continue
        var st := SurfaceTool.new()
        st.begin(Mesh.PRIMITIVE_TRIANGLES)
        for tri in range(0, indices.size(), 3):
            var p0 := polygon[indices[tri]]
            var p1 := polygon[indices[tri + 2]]
            var p2 := polygon[indices[tri + 1]]
            st.add_vertex(Vector3(p0.x, 0.025, p0.y))
            st.add_vertex(Vector3(p1.x, 0.025, p1.y))
            st.add_vertex(Vector3(p2.x, 0.025, p2.y))
        st.generate_normals()
        var mesh := st.commit()
        var item := MeshInstance3D.new()
        item.mesh = mesh
        item.material_override = park_material
        parent.add_child(item)

func _add_collision_recursive(node: Node) -> void:
    if node is MeshInstance3D:
        var mesh_instance := node as MeshInstance3D
        if mesh_instance.mesh != null:
            mesh_instance.create_trimesh_collision()
    for child in node.get_children():
        _add_collision_recursive(child)

func _make_material(color: Color, roughness: float) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    return material
