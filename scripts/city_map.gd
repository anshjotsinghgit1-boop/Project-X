extends Control
## In-game minimap and expandable world map. Uses generated OSM road data when present.

var player: Node3D
var roads: Array = []
var map_bounds := Rect2(-500.0, -500.0, 1000.0, 1000.0)
var expanded := false
var refresh_timer := 0.0
const MINI_SIZE := Vector2(174, 174)

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_STOP
    _load_map_data()
    queue_redraw()

func setup_player(value: Node3D) -> void:
    player = value

func toggle_map() -> void:
    expanded = not expanded
    set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT if expanded else Control.PRESET_TOP_RIGHT)
    if expanded:
        offset_left = 0
        offset_top = 0
        offset_right = 0
        offset_bottom = 0
    else:
        anchor_left = 1.0
        anchor_right = 1.0
        anchor_top = 0.0
        anchor_bottom = 0.0
        offset_left = -190
        offset_top = 14
        offset_right = -14
        offset_bottom = 190
    queue_redraw()

func _load_map_data() -> void:
    var path := "res://assets/cities/bandra_west/map_data.json"
    if not FileAccess.file_exists(path):
        return
    var file := FileAccess.open(path, FileAccess.READ)
    if file == null:
        return
    var parsed = JSON.parse_string(file.get_as_text())
    if typeof(parsed) != TYPE_DICTIONARY:
        return
    roads = parsed.get("roads", [])
    var manifest: Dictionary = parsed.get("manifest", {})
    var bounds: Array = manifest.get("bounds_local", [-500, -500, 500, 500])
    if bounds.size() == 4:
        map_bounds = Rect2(float(bounds[0]), float(bounds[1]), float(bounds[2])-float(bounds[0]), float(bounds[3])-float(bounds[1]))

func _process(delta: float) -> void:
    refresh_timer += delta
    if refresh_timer >= 0.12:
        refresh_timer = 0.0
        queue_redraw()

func _draw() -> void:
    var rect := Rect2(Vector2.ZERO, size)
    if expanded:
        draw_rect(rect, Color(0.025, 0.035, 0.055, 0.96), true)
        var map_rect := Rect2(Vector2(28, 58), size - Vector2(56, 94))
        _draw_map(map_rect)
        draw_string(ThemeDB.fallback_font, Vector2(28, 36), "BANDRA WEST  •  CITY MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color.WHITE)
        draw_string(ThemeDB.fallback_font, Vector2(size.x - 110, 36), "CLOSE  ×", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color.WHITE)
    else:
        var map_rect := Rect2(Vector2.ZERO, MINI_SIZE)
        draw_style_box(_panel_style(), map_rect)
        _draw_map(map_rect)
        draw_string(ThemeDB.fallback_font, Vector2(10, 19), "MAP", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

func _draw_map(map_rect: Rect2) -> void:
    draw_rect(map_rect, Color(0.10, 0.14, 0.16, 0.96), true)
    if roads.is_empty():
        # Readable temporary navigation map for the existing prototype city.
        for i in range(-7, 8):
            var p := float(i + 7) / 14.0
            var x := map_rect.position.x + p * map_rect.size.x
            var y := map_rect.position.y + p * map_rect.size.y
            draw_line(Vector2(x, map_rect.position.y), Vector2(x, map_rect.end.y), Color(0.55, 0.58, 0.55, 0.72), 2.0)
            draw_line(Vector2(map_rect.position.x, y), Vector2(map_rect.end.x, y), Color(0.55, 0.58, 0.55, 0.72), 2.0)
    else:
        for road in roads:
            var points: Array = road.get("points", [])
            if points.size() < 2:
                continue
            var previous := _world_to_map(Vector2(float(points[0][0]), float(points[0][1])), map_rect)
            for i in range(1, points.size()):
                var next := _world_to_map(Vector2(float(points[i][0]), float(points[i][1])), map_rect)
                draw_line(previous, next, Color(0.72, 0.74, 0.68, 0.86), 2.0, true)
                previous = next
    if player != null:
        var p := _world_to_map(Vector2(player.global_position.x, player.global_position.z), map_rect)
        draw_circle(p, 6.0 if expanded else 5.0, Color(0.20, 0.72, 1.0))
        var heading := Vector2(sin(player.rotation.y), -cos(player.rotation.y))
        draw_line(p, p + heading * (14.0 if expanded else 10.0), Color.WHITE, 2.5, true)
    if not expanded:
        draw_rect(map_rect, Color(0.0, 0.0, 0.0, 0.0), false, 2.0)

func _world_to_map(world_pos: Vector2, rect: Rect2) -> Vector2:
    var nx := clampf((world_pos.x - map_bounds.position.x) / maxf(map_bounds.size.x, 1.0), 0.0, 1.0)
    var ny := clampf((world_pos.y - map_bounds.position.y) / maxf(map_bounds.size.y, 1.0), 0.0, 1.0)
    return Vector2(rect.position.x + nx * rect.size.x, rect.position.y + ny * rect.size.y)

func _panel_style() -> StyleBoxFlat:
    var style := StyleBoxFlat.new()
    style.bg_color = Color(0.04, 0.07, 0.09, 0.9)
    style.set_corner_radius_all(12)
    style.set_border_width_all(2)
    style.border_color = Color(0.72, 0.78, 0.82, 0.8)
    return style

func _gui_input(event: InputEvent) -> void:
    if expanded and event is InputEventScreenTouch and event.pressed:
        if event.position.x > size.x - 150 and event.position.y < 70:
            toggle_map()
            accept_event()
    elif not expanded and event is InputEventScreenTouch and event.pressed:
        toggle_map()
        accept_event()
