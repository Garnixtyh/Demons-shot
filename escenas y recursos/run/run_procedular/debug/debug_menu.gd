extends Control
## Menú del modo DEBUG: elegí una sala (izquierda) y una de sus oleadas (derecha) y apretá "Probar".
## Dentro de la prueba: 8 = reiniciar la sala, F5 = volver a este menú.

## Se busca al lado de este script y, si no está, en la carpeta de arriba (run_procedular/)
const RUN_SCENE_NAME := "debug_run.tscn"
const SELECTOR_SCENE := "res://escenas y recursos/run/run_procedular/selector_modo.tscn"
const SPECIAL_IDS := ["inicio", "final", "tienda", "tesoro"]

var _rooms: Array[RoomData] = []
var _room_list: ItemList
var _wave_list: ItemList
var _all_waves: CheckBox
var _info: Label
var _play: Button


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_load_rooms()
	_build_ui()
	var selected := 0
	for i in _rooms.size():
		if DebugSession.room != null and _rooms[i].id == DebugSession.room.id:
			selected = i
	_all_waves.button_pressed = DebugSession.all_waves
	_room_list.select(selected)
	_on_room_selected(selected)


func _load_rooms() -> void:
	_rooms.assign(DungeonGenerator.load_pool(DungeonGenerator.DIR_SALAS))
	for id in SPECIAL_IDS:
		var data := DungeonGenerator.special(id)
		if data != null:
			_rooms.append(data)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.05, 0.08)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 32)
	add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	margin.add_child(root)

	var title := Label.new()
	title.text = "DEBUG · probar salas y oleadas"
	title.add_theme_font_size_override("font_size", 34)
	root.add_child(title)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 24)
	root.add_child(columns)

	# Izquierda: salas
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	left.add_child(_make_label("Sala a testear"))
	_room_list = ItemList.new()
	_room_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_room_list.add_theme_font_size_override("font_size", 22)
	for data in _rooms:
		_room_list.add_item("%s   [%s]" % [data.id, data.kind])
	_room_list.item_selected.connect(_on_room_selected)
	_room_list.item_activated.connect(func(_i: int) -> void: _on_play())
	left.add_child(_room_list)

	# Derecha: oleadas de la sala elegida
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(right)
	right.add_child(_make_label("Oleadas de esa sala"))
	_wave_list = ItemList.new()
	_wave_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_wave_list.add_theme_font_size_override("font_size", 22)
	_wave_list.item_selected.connect(_on_wave_selected)
	right.add_child(_wave_list)
	_all_waves = CheckBox.new()
	_all_waves.text = "Mostrar todas las oleadas"
	_all_waves.toggled.connect(_on_all_waves_toggled)
	right.add_child(_all_waves)

	_info = _make_label("")
	root.add_child(_info)

	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	root.add_child(buttons)
	_play = Button.new()
	_play.text = "Probar"
	_play.custom_minimum_size = Vector2(220, 52)
	_play.add_theme_font_size_override("font_size", 24)
	_play.pressed.connect(_on_play)
	buttons.add_child(_play)
	var back := Button.new()
	back.text = "Volver"
	back.custom_minimum_size = Vector2(160, 52)
	back.add_theme_font_size_override("font_size", 24)
	back.pressed.connect(func() -> void: get_tree().change_scene_to_file(SELECTOR_SCENE))
	buttons.add_child(back)
	buttons.add_child(_make_label("En la prueba:  8 = reiniciar la sala   ·   F5 = volver a este menú"))


func _make_label(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 20)
	return label


func _on_room_selected(index: int) -> void:
	_fill_waves(_rooms[index])


func _on_all_waves_toggled(_pressed: bool) -> void:
	var index := _selected_room_index()
	if index >= 0:
		_fill_waves(_rooms[index])


func _selected_room_index() -> int:
	var selected := _room_list.get_selected_items()
	return selected[0] if not selected.is_empty() else -1


## Llena la lista de oleadas: las de la sala (o todas, si está tildado) + "sin enemigos"
func _fill_waves(data: RoomData) -> void:
	_wave_list.clear()
	var ids: Array = DungeonGenerator.all_wave_ids() if _all_waves.button_pressed else data.waves
	_wave_list.add_item("(sin enemigos)")
	_wave_list.set_item_metadata(0, "")
	for id in ids:
		var count := DungeonGenerator.wave_spawns(id).size()
		var i := _wave_list.add_item("%s   ·   %d enemigos" % [id, count])
		_wave_list.set_item_metadata(i, id)
	# Recuerda la oleada anterior; si no, la primera de la sala
	var pick := 1 if _wave_list.item_count > 1 else 0
	for i in _wave_list.item_count:
		if _wave_list.get_item_metadata(i) == DebugSession.wave_id and DebugSession.wave_id != "":
			pick = i
	_wave_list.select(pick)
	_on_wave_selected(pick)


func _on_wave_selected(_index: int) -> void:
	var index := _selected_room_index()
	if index < 0:
		return
	var wave := _selected_wave()
	_info.text = "Sala: %s   ·   Oleada: %s" % [_rooms[index].id, wave if wave != "" else "ninguna"]


func _selected_wave() -> String:
	var selected := _wave_list.get_selected_items()
	if selected.is_empty():
		return ""
	return _wave_list.get_item_metadata(selected[0])


func _on_play() -> void:
	var index := _selected_room_index()
	if index < 0:
		return
	DebugSession.room = _rooms[index]
	DebugSession.wave_id = _selected_wave()
	DebugSession.all_waves = _all_waves.button_pressed
	var dir: String = (get_script() as Script).resource_path.get_base_dir()
	for folder in [dir, dir.get_base_dir()]:
		var path: String = folder + "/" + RUN_SCENE_NAME
		if ResourceLoader.exists(path):
			get_tree().change_scene_to_file(path)
			return
	push_error("DebugMenu: no encuentro %s (ni en %s ni en %s)." % [RUN_SCENE_NAME, dir, dir.get_base_dir()])
