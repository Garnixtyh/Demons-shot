class_name DamageNumber
extends RefCounted
## Número de daño flotante (mismo estilo que los "$" de la tienda): aparece con un rebote,
## sube y se desvanece. Uso: DamageNumber.spawn(self, 2.0, Vector2(0, -90))

const COLOR := Color(1.0, 0.85, 0.2)
const RISE := 55.0
const TIME := 0.8


## `offset` es relativo a `source` (hay que ponerlo sobre la cabeza del que recibe el daño)
static func spawn(source: Node2D, amount: float, offset: Vector2 = Vector2(0.0, -90.0)) -> void:
	if amount <= 0.0 or not source.is_inside_tree():
		return
	var label := Label.new()
	label.text = str(roundi(amount)) if absf(amount - roundf(amount)) < 0.05 else "%.1f" % amount
	label.z_index = 30
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", COLOR)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 8)
	source.get_tree().current_scene.add_child(label)
	label.reset_size()
	label.pivot_offset = label.size * 0.5
	var start := source.global_position + offset + Vector2(randf_range(-16.0, 16.0), 0.0) - label.size * 0.5
	label.global_position = start
	label.scale = Vector2(0.5, 0.5)
	var tween := label.create_tween().set_parallel(true)
	tween.tween_property(label, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "global_position:y", start.y - RISE, TIME) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, TIME * 0.5).set_delay(TIME * 0.5)
	tween.chain().tween_callback(label.queue_free)
