extends Control
## PLACEHOLDER: elegir el modo de juego antes de empezar la partida (por oleada o mazmorra).

@export_file("*.tscn") var wave_scene: String = "res://escenas y recursos/run/mapa_run.tscn"
@export_file("*.tscn") var dungeon_scene: String = "res://escenas y recursos/run/run_procedular/mazmorra.tscn"
@export_file("*.tscn") var debug_scene: String = "res://escenas y recursos/run/run_procedular/debug/debug_menu.tscn"
@export_file("*.tscn") var menu_scene: String = "res://escenas y recursos/menu/main_menu.tscn"


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.06, 0.03, 0.09)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	center.add_child(box)
	var title := Label.new()
	title.text = "Elegí el modo"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 40)
	box.add_child(title)
	_add_button(box, "Por oleada", wave_scene)
	_add_button(box, "Mazmorra", dungeon_scene)
	_add_button(box, "Debug (probar salas y oleadas)", debug_scene)
	_add_button(box, "Volver", menu_scene)


func _add_button(parent: Control, text: String, path: String) -> void:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(320, 56)
	button.add_theme_font_size_override("font_size", 24)
	button.pressed.connect(_go_to.bind(path))
	parent.add_child(button)


func _go_to(path: String) -> void:
	if ResourceLoader.exists(path):
		get_tree().change_scene_to_file(path)
	else:
		push_warning("SelectorModo: no existe la escena '%s'." % path)
