class_name SceneFade extends CanvasLayer
## A full-screen fade that sits above everything. Main fades out, swaps scenes while the screen is covered
## (so instancing/_ready cost never shows), then fades back in. Blocks input while it's visible.

var _rect: ColorRect
var _tween: Tween


func _init() -> void:
	layer = 100
	_rect = ColorRect.new()
	_rect.color = Color(0.04, 0.03, 0.07, 0.0)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)

func fade_out(duration: float = 0.18) -> void:
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	await _fade_to(1.0, duration)

func fade_in(duration: float = 0.18) -> void:
	await _fade_to(0.0, duration)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _fade_to(alpha: float, duration: float) -> void:
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_rect, "color:a", alpha, duration)
	await _tween.finished
