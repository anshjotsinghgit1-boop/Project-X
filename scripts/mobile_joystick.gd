extends Control

signal vector_changed(value: Vector2)
var _touch_index := -1
var _knob := Vector2.ZERO
var _radius := 88.0

func _ready() -> void:
    custom_minimum_size = Vector2(230, 230)
    mouse_filter = Control.MOUSE_FILTER_STOP
    queue_redraw()

func _gui_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        if event.pressed and _touch_index == -1:
            _touch_index = event.index
            _update_stick(event.position)
            accept_event()
        elif not event.pressed and event.index == _touch_index:
            _touch_index = -1
            _knob = Vector2.ZERO
            vector_changed.emit(Vector2.ZERO)
            queue_redraw()
            accept_event()
    elif event is InputEventScreenDrag and event.index == _touch_index:
        _update_stick(event.position)
        accept_event()
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed and _touch_index == -1:
            _touch_index = -2
            _update_stick(event.position)
            accept_event()
        elif not event.pressed and _touch_index == -2:
            _touch_index = -1
            _knob = Vector2.ZERO
            vector_changed.emit(Vector2.ZERO)
            queue_redraw()
            accept_event()
    elif event is InputEventMouseMotion and _touch_index == -2:
        _update_stick(event.position)
        accept_event()

func _update_stick(viewport_position: Vector2) -> void:
    var local_position := get_global_transform_with_canvas().affine_inverse() * viewport_position
    var offset := local_position - size * 0.5
    if offset.length() > _radius:
        offset = offset.normalized() * _radius
    _knob = offset
    vector_changed.emit(Vector2(offset.x / _radius, offset.y / _radius).limit_length(1.0))
    queue_redraw()

func _draw() -> void:
    var center := size * 0.5
    draw_circle(center, _radius + 13.0, Color(0.025, 0.04, 0.055, 0.48))
    draw_circle(center, _radius, Color(0.12, 0.16, 0.19, 0.68))
    draw_arc(center, _radius, 0.0, TAU, 56, Color(0.86, 0.92, 0.96, 0.72), 3.0)
    draw_circle(center + _knob, 38.0, Color(0.82, 0.89, 0.94, 0.88))
    draw_arc(center + _knob, 38.0, 0.0, TAU, 40, Color(1, 1, 1, 0.95), 3.0)
