extends Control
## Menú del modo DEBUG: elegí una sala (izquierda) y una de sus oleadas (derecha) y apretá "Probar".
## Dentro de la prueba: 8 = reiniciar la sala, F5 = volver a este menú.

## Se busca al lado de este script y, si no está, en la carpeta de arriba (mapa/)
const RUN_SCENE_NAME := "debug_run.tscn"
const SELECTOR_SCENE := "res://escenas y recursos/run/mapa/selector_modo.tscn"
const SPECIAL_IDS := ["inicio", "final", "tienda", "tesoro"]
## Script donde se guardan las oleadas (WavePool). El botón "Recargar oleadas" lo vuelve a leer del disco.
const WAVE_POOL_PATH := "res://escenas y recursos/run/scripts y funciones/wave_pool.gd"

var _rooms: Array[RoomData] = []
var _room_list: ItemList
var _wave_list: ItemList
var _all_waves: CheckBox
var _door_option: OptionButton
## Opciones de "Aparecer en": texto -> valor guardado en DebugSession.entry_door
const DOOR_CHOICES := [
	["Inicio de la sala", ""],
	["Puerta izquierda (left)", "left"],
	["Puerta derecha (right)", "right"],
	["Puerta de arriba (up)", "up"],
	["Puerta de abajo (down)", "down"],
]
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
	for i in DOOR_CHOICES.size():
		if DOOR_CHOICES[i][1] == DebugSession.entry_door:
			_door_option.select(i)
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

	# Puerta por la que aparece el jugador
	var door_row := HBoxContainer.new()
	door_row.add_theme_constant_override("separation", 12)
	root.add_child(door_row)
	door_row.add_child(_make_label("Aparecer en:"))
	_door_option = OptionButton.new()
	_door_option.add_theme_font_size_override("font_size", 20)
	for choice in DOOR_CHOICES:
		_door_option.add_item(choice[0])
	door_row.add_child(_door_option)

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
	var reload := Button.new()
	reload.text = "Recargar oleadas"
	reload.tooltip_text = "Vuelve a leer wave_pool.gd y las salas desde el disco (guardá el script antes)"
	reload.custom_minimum_size = Vector2(240, 52)
	reload.add_theme_font_size_override("font_size", 24)
	reload.pressed.connect(_on_reload_waves)
	buttons.add_child(reload)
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
	DebugSession.entry_door = DOOR_CHOICES[_door_option.selected][1]
	var dir: String = (get_script() as Script).resource_path.get_base_dir()
	for folder in [dir, dir.get_base_dir()]:
		var path: String = folder + "/" + RUN_SCENE_NAME
		if ResourceLoader.exists(path):
			get_tree().change_scene_to_file(path)
			return
	push_error("DebugMenu: no encuentro %s (ni en %s ni en %s)." % [RUN_SCENE_NAME, dir, dir.get_base_dir()])


## Vuelve a leer del disco wave_pool.gd (las oleadas) y los .tres de las salas (qué oleadas
## tiene cada una), sin reiniciar el juego. Hay que guardar el script en el editor antes (Ctrl+S).
## Si el script tiene un error, no se pisa nada y el menú sigue con las oleadas anteriores.
func _on_reload_waves() -> void:
	var source := FileAccess.get_file_as_string(WAVE_POOL_PATH)
	if source.is_empty():
		_info.text = "No pude leer %s (¿estás en un juego exportado?)" % WAVE_POOL_PATH
		return
	# Primero se prueba en un script aparte: si no compila, no se toca el WavePool en uso
	# (sin la línea class_name, que si no choca con la clase global WavePool)
	var test := GDScript.new()
	test.source_code = source.replace("class_name WavePool", "")
	if test.reload() != OK:
		_info.text = "wave_pool.gd tiene un error: corregilo, guardalo y volvé a probar (mirá la consola)"
		return
	var script := load(WAVE_POOL_PATH) as GDScript
	script.source_code = source
	if script.reload() != OK:
		_info.text = "No se pudo recargar wave_pool.gd (mirá la consola)"
		return
	# Los scripts que usan WavePool (DungeonGenerator, los directores...) guardan los valores viejos
	# de sus constantes ya compilados: hay que recargarlos también, si no siguen viendo lo anterior.
	var reloaded := _reload_wave_users()
	_reload_room_resources()
	# Se vuelve a armar el menú con lo nuevo, recordando la sala y la oleada elegidas
	var room_id := ""
	var index := _selected_room_index()
	if index >= 0:
		room_id = _rooms[index].id
		DebugSession.wave_id = _selected_wave()
	_load_rooms()
	_room_list.clear()
	var selected := 0
	for i in _rooms.size():
		_room_list.add_item("%s   [%s]" % [_rooms[i].id, _rooms[i].kind])
		if _rooms[i].id == room_id:
			selected = i
	_room_list.select(selected)
	_on_room_selected(selected)
	_info.text = "Oleadas recargadas (%d scripts): %d en total   ·   %s" % [reloaded, DungeonGenerator.all_wave_ids().size(), _info.text]


## Fuerza a releer del disco los .tres de las salas (guardan los ids de oleada de cada una)
func _reload_room_resources() -> void:
	for dir_path in [DungeonGenerator.DIR_SALAS, DungeonGenerator.DIR_ESPECIALES]:
		for file in DirAccess.get_files_at(dir_path):
			var clean := file.trim_suffix(".remap")
			if clean.ends_with(".tres"):
				ResourceLoader.load(dir_path + clean, "", ResourceLoader.CACHE_MODE_REPLACE)


## Recarga desde el disco todos los .gd que nombran a WavePool (menos este menú, que está en uso).
## Devuelve cuántos se recargaron. Los que tienen instancias vivas no se pueden recargar y se saltean.
func _reload_wave_users() -> int:
	var own_path: String = (get_script() as Script).resource_path
	var count := 0
	for path in _find_scripts("res://"):
		if path == own_path or path == WAVE_POOL_PATH:
			continue
		var source := FileAccess.get_file_as_string(path)
		if not _uses_wave_pool(source):
			continue
		var script := load(path) as GDScript
		if script == null:
			continue
		script.source_code = source
		if script.reload() == OK:
			count += 1
		else:
			push_warning("DebugMenu: no pude recargar %s" % path)
	return count


## Todos los .gd del proyecto (sin carpetas ocultas como .godot)
func _find_scripts(dir_path: String) -> Array[String]:
	var result: Array[String] = []
	for file in DirAccess.get_files_at(dir_path):
		if file.ends_with(".gd"):
			result.append(dir_path.path_join(file))
	for sub in DirAccess.get_directories_at(dir_path):
		if not sub.begins_with("."):
			result.append_array(_find_scripts(dir_path.path_join(sub)))
	return result


## true si el script usa WavePool en el código (nombrarlo solo en un comentario no cuenta: esos
## scripts no guardan constantes de WavePool y, además, pueden tener instancias vivas, como RoomData)
func _uses_wave_pool(source: String) -> bool:
	for line in source.split("\n"):
		var code := line.get_slice("#", 0)
		if code.contains("WavePool"):
			return true
	return false
