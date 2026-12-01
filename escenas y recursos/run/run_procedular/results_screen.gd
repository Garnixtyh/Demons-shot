extends CanvasLayer
## Resultados del nivel (PLACEHOLDER): aparece al entrar al portal. Pausa el juego y muestra
## cómo te fue. La crea el DungeonManager; los datos se asignan antes de agregarla a la escena.

signal continue_pressed

## Segundos que tardó el nivel (sin contar las pausas)
var level_time: float = 0.0
var kills: int = 0
var best_combo: int = 0
var points: int = 0
## Texto del botón principal
var continue_text: String = "Continuar"
var menu_scene: String = "res://escenas y recursos/menu/main_menu.tscn"


func _ready() -> void:
	# Sigue funcionando con el juego en pausa
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	get_tree().paused = true

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.modulate.a = 0.0
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.0, 0.06, 0.88)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)  # también frena los clicks hacia el juego

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)

	var title := _make_label("NIVEL COMPLETADO", 60)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	box.add_child(title)

	var seconds := floori(level_time)
	box.add_child(_make_label("Tiempo: %d:%02d" % [floori(seconds / 60.0), seconds % 60], 28))
	box.add_child(_make_label("Enemigos derrotados: %d" % kills, 28))
	box.add_child(_make_label("Mejor combo: x%d" % best_combo, 28))
	box.add_child(_make_label("Puntos: %d" % points, 28))

	var main_button := _make_button(continue_text, _on_continue)
	box.add_child(main_button)
	box.add_child(_make_button("Menú principal", _on_menu))

	main_button.grab_focus()
	create_tween().tween_property(root, "modulate:a", 1.0, 0.6)


func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	return label


func _make_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(260, 52)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(callback)
	return button


func _on_continue() -> void:
	get_tree().paused = false
	continue_pressed.emit()


func _on_menu() -> void:
	get_tree().paused = false
	if ResourceLoader.exists(menu_scene):
		get_tree().change_scene_to_file(menu_scene)
