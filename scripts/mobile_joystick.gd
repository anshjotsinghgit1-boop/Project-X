extends Control

signal vector_changed(value: Vector2)
var _touch_index := -1
var _knob := Vector2.ZERO
var _radius := 66.0

func _ready() -> void:
    custom_minimum_size = Vector2(180, 180)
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

func _update_stick(position: Vector2) -> void:
    var offset := position - size * 0.5
    if offset.length() > _radius:
        offset = offset.normalized() * _radius
    _knob = offset
    vector_changed.emit(Vector2(offset.x / _radius, offset.y / _radius))
    queue_redraw()

func _draw() -> void:
    var center := size * 0.5
    draw_circle(center, _radius + 10.0, Color(0.04, 0.06, 0.08, 0.28))
    draw_circle(center, _radius, Color(0.12, 0.16, 0.19, 0.48))
    draw_arc(center, _radius, 0.0, TAU, 48, Color(0.8, 0.88, 0.92, 0.55), 2.0)
    draw_circle(center + _knob, 29.0, Color(0.78, 0.86, 0.91, 0.78))
    draw_arc(center + _knob, 29.0, 0.0, TAU, 32, Color(1, 1, 1, 0.8), 2.0)
