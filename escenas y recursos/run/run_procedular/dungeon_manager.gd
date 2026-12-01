class_name DungeonManager
extends RunManager
## Modo "mazmorra". Reusa del RunManager la cámara, las transiciones entre salas, la pausa y la
## pantalla de muerte; cambia cómo se arma el mapa y cómo se pelea.
##
##  - Al empezar arma un piso semi procedural (DungeonGenerator): torre vertical con la sala de
##    inicio abajo, salas de enemigos en el medio, la sala final arriba y una tienda + una sala del
##    tesoro a los costados de salas de enemigos.
##  - Cada sala de enemigos suelta su oleada UNA sola vez (puertas cerradas hasta matarlos a todos).
##  - Sala final: altar con el trago. Al beberlo una barrera de lava empieza a
##    bajar desde arriba. Los enemigos reaparecen (una vez más) pero las puertas quedan abiertas,
##    salvo las de la tienda y la sala del tesoro, que se cierran.
##  - Al volver a la sala de inicio aparece el portal al jefe. La lava sigue bajando hasta
##    llenar también esa sala: solo se detiene al entrar al portal, y ahí salen los resultados.

@export_group("Mazmorra")
## Cantidad de salas de enemigos en el piso
@export var enemy_rooms: int = 6
## Probabilidad (0-1) de que la run use uno de los pisos predeterminados (DungeonLayouts);
## si no, se arma el piso procedural (torre vertical). 1 = siempre uno predeterminado.
@export_range(0.0, 1.0, 0.05) var preset_chance: float = 1.0
## Segundos que tarda la lava en bajar desde la sala final hasta el piso de la sala de inicio
@export var escape_time: float = 90.0

const LAVA_SHADER := preload("res://escenas y recursos/run/run_procedular/lava_barrier.gdshader")
const ResultsScreen := preload("results_screen.gd")

var _rng := RandomNumberGenerator.new()
var _dungeon: DungeonDirector
## coord -> "inicio" | "enemigos" | "final" | "tienda" | "tesoro"
var _kind: Dictionary = {}
## coord -> id de oleada de esa sala
var _wave: Dictionary = {}
var _spawned: Dictionary = {}
var _escape_spawned: Dictionary = {}
## Sala con las puertas bloqueadas por una oleada (null = ninguna)
var _locked_room: Room = null
var _busy: bool = false
var _drink_spawned: bool = false
var _escaping: bool = false
var _escape_left: float = 0.0
var _portal_spawned: bool = false
var _lava: ColorRect
var _lava_top: float = 0.0
var _lava_bottom: float = 0.0
var _lava_front: float = 0.0
## Datos para la pantalla de resultados
var _level_time: float = 0.0
var _best_combo: int = 0
var _level_done: bool = false


# ---------------------------------------------------------------- Armado del piso

## Se llama desde RunManager._ready: acá se instancian las salas antes de que el RunManager las junte.
func _collect_rooms() -> void:
	_rng.randomize()
	# Mapa armado a mano en el editor (mazmorra_editor.tscn): no se genera nada, se usan sus salas.
	var placed := get_tree().get_nodes_in_group("run_rooms")
	if not placed.is_empty():
		_use_placed_rooms(placed)
		super._collect_rooms()
		return
	var holder := Node2D.new()
	holder.name = "Salas"
	add_child(holder)
	var placed_rooms: Dictionary = {}
	for entry in _make_plan():
		var data := entry["data"] as RoomData
		if data == null or data.scene == null:
			push_error("DungeonManager: falta la sala '%s' (revisá las carpetas de salas)." % entry["kind"])
			continue
		var room := data.scene.instantiate() as Room
		if room == null:
			continue
		var coord: Vector2i = entry["coord"]
		room.grid_coord = coord
		_kind[coord] = entry["kind"]
		_wave[coord] = entry["wave"]
		placed_rooms[coord] = room
	_place_flush(placed_rooms)
	for room: Room in placed_rooms.values():
		holder.add_child(room)
	super._collect_rooms()


## Al empezar la run: un piso predeterminado al azar (o el procedural, según preset_chance)
func _make_plan() -> Array[Dictionary]:
	if not DungeonLayouts.LAYOUTS.is_empty() and _rng.randf() < preset_chance:
		var rows: Array = DungeonLayouts.LAYOUTS[_rng.randi() % DungeonLayouts.LAYOUTS.size()]
		var plan := DungeonGenerator.from_layout(_rng, rows)
		if not plan.is_empty():
			return plan
		push_warning("DungeonManager: el piso predeterminado no tiene sala de inicio (I).")
	return DungeonGenerator.generate(_rng, enemy_rooms)


## Salas pegadas, sin separación, sobre la grilla: cada fila tiene el alto de su sala más alta y
## cada sala queda alineada por abajo. La tienda se pega a la izquierda de su celda y la sala del
## tesoro a la derecha, así tocan a la sala de al lado.
func _place_flush(rooms: Dictionary) -> void:
	var cell_w := 0.0
	var row_h: Dictionary = {}
	for coord: Vector2i in rooms:
		var room: Room = rooms[coord]
		cell_w = maxf(cell_w, room.size.x)
		row_h[coord.y] = maxf(row_h.get(coord.y, 0.0), room.size.y)
	var row_ys: Array = row_h.keys()
	row_ys.sort()
	var row_top: Dictionary = {}
	var y := 0.0
	for ry: int in row_ys:
		row_top[ry] = y
		y += row_h[ry]
	# La sala de inicio (0,0) queda con su origen en x = 0
	for coord: Vector2i in rooms:
		var room: Room = rooms[coord]
		var cell_x := coord.x * cell_w
		var x := cell_x + (cell_w - room.size.x) * 0.5
		match _kind.get(coord, ""):
			"tienda": x = cell_x
			"tesoro": x = cell_x + cell_w - room.size.x
		room.position = Vector2(x, row_top[coord.y] + row_h[coord.y] - room.size.y)
	# Tienda y sala del tesoro: su puerta queda a la misma altura que la de la sala de al lado
	for coord: Vector2i in rooms:
		var kind: String = _kind.get(coord, "")
		if kind != "tienda" and kind != "tesoro":
			continue
		var is_shop := kind == "tienda"
		var host: Room = rooms.get(coord + (Vector2i.LEFT if is_shop else Vector2i.RIGHT))
		if host == null:
			continue
		var room: Room = rooms[coord]
		var mine := _door_local_y(room, RoomDoor.Side.LEFT if is_shop else RoomDoor.Side.RIGHT)
		var theirs := _door_local_y(host, RoomDoor.Side.RIGHT if is_shop else RoomDoor.Side.LEFT)
		if not is_nan(mine) and not is_nan(theirs):
			room.position.y = host.position.y + theirs - mine


## Altura (en coordenadas de la sala) de su puerta del lado `side`. NAN si no tiene.
## Se calcula a mano porque la sala todavía no está en el árbol.
func _door_local_y(room: Room, side: RoomDoor.Side) -> float:
	for node in room.find_children("*", "RoomDoor", true, false):
		var door := node as RoomDoor
		if door.side != side:
			continue
		var pos := Vector2.ZERO
		var n: Node = door
		while n != room and n != null:
			pos = (n as Node2D).transform * pos
			n = n.get_parent()
		return pos.y
	return NAN


const KIND_BY_ROOM := {"main": "inicio", "normal": "enemigos", "boss": "final", "shop": "tienda", "treasure": "tesoro"}


## Salas ya puestas en la escena: el tipo sale del `kind` de la sala; la oleada de las salas de
## enemigos es el metadato "wave" de la sala (Inspector > Metadata) o, si no tiene, una al azar.
func _use_placed_rooms(rooms: Array) -> void:
	var ids := DungeonGenerator.all_wave_ids()
	for node in rooms:
		var room := node as Room
		var kind: String = KIND_BY_ROOM.get(room.kind, "enemigos")
		_kind[room.grid_coord] = kind
		if kind == "enemigos" and not ids.is_empty():
			_wave[room.grid_coord] = room.get_meta("wave", ids[_rng.randi() % ids.size()])


## En vez del WaveDirector (fases) se usa el DungeonDirector.
func _setup_waves() -> void:
	_dungeon = DungeonDirector.new()
	_dungeon.name = "DirectorMazmorra"
	_dungeon.spawn_delay = spawn_delay
	_dungeon.spawn_marker_scale = spawn_marker_scale
	_dungeon.spawn_marker_texture = spawn_marker_texture
	add_child(_dungeon)
	room_changed.connect(_on_room_changed)
	_build_lava()
	_track_best_combo()


func _is_special(coord: Vector2i) -> bool:
	var k: String = _kind.get(coord, "")
	return k == "tienda" or k == "tesoro"


## Abierta si hay sala del otro lado, salvo: la sala en combate (todo cerrado) y, durante el
## escape, las puertas que llevan a/desde la tienda y la sala del tesoro.
func _refresh_doors() -> void:
	if not is_inside_tree():
		return
	for coord: Vector2i in layout:
		var room: Room = layout[coord]
		if not is_instance_valid(room) or not room.is_inside_tree():
			continue
		for door in room.doors():
			var target: Vector2i = coord + door.direction()
			# Solo se abre si del otro lado hay una sala que también tiene la puerta que corresponde
			var other: Room = layout.get(target)
			var connected := other != null and other.door_for(-door.direction()) != null
			if not connected:
				# Sin sala de ese lado: sprite de puerta bloqueada
				door.state = RoomDoor.State.NO_ROOM
				continue
			door.link = RoomDoor.link_for(room.kind, other.kind)
			var ok := true
			if room == _locked_room:
				ok = false
			if ok and _escaping and (_is_special(coord) or _is_special(target)):
				ok = false
			door.state = RoomDoor.State.OPEN if ok else RoomDoor.State.CLOSED


# ---------------------------------------------------------------- Salas

func _on_room_changed(room: Room) -> void:
	var coord := room.grid_coord
	match _kind.get(coord, ""):
		"enemigos":
			_enter_enemy_room(coord, room)
		"final":
			_enter_final_room(room)
		"inicio":
			if _escaping:
				_spawn_portal(room)


func _enter_enemy_room(coord: Vector2i, room: Room) -> void:
	var wave_id: String = _wave.get(coord, "")
	if wave_id == "":
		return
	if _escaping:
		# Durante el escape los enemigos vuelven a aparecer, pero sin cerrar las puertas
		if not _escape_spawned.has(coord):
			_escape_spawned[coord] = true
			_dungeon.spawn_wave(room, wave_id, false)
		return
	if _spawned.has(coord):
		return
	_spawned[coord] = true
	_locked_room = room
	_refresh_doors()
	await _dungeon.spawn_wave(room, wave_id, true)
	if not is_inside_tree():
		return
	if _locked_room == room:
		_locked_room = null
	_refresh_doors()


## Primera vez en la sala final: sale el trago del altar
func _enter_final_room(room: Room) -> void:
	if _drink_spawned:
		return
	_drink_spawned = true
	var altar := room.get_node_or_null("Altar") as Node2D
	var pos := altar.position if altar != null else Vector2(room.size.x * 0.5, room.size.y - 160.0)
	var drink := REWARD_DRINK_SCENE.instantiate() as TragoPickup
	drink.position = pos + Vector2(0.0, -20.0)
	room.add_child(drink)
	drink.drunk.connect(_start_escape)


## La caja de Pandora (sala del tesoro): una oleada suelta que cierra las puertas hasta matarlos a todos
func start_event_wave(room: Room) -> bool:
	if _dungeon == null or _busy or _locked_room != null:
		return false
	var ids := DungeonGenerator.all_wave_ids()
	if ids.is_empty():
		return false
	_busy = true
	_locked_room = room
	_refresh_doors()
	await _dungeon.spawn_wave(room, ids[_rng.randi() % ids.size()], true)
	_busy = false
	if not is_inside_tree():
		return false
	if _locked_room == room:
		_locked_room = null
	_refresh_doors()
	return true


# ---------------------------------------------------------------- Escape (trago + lava)

func _start_escape() -> void:
	if _escaping:
		return
	_escaping = true
	_escape_left = escape_time
	_escape_spawned.clear()
	# Se vuelven a soltar los enemigos de las salas (la sala actual no, está vacía)
	_locked_room = null
	_refresh_doors()
	# Lava: desde el techo de la sala más alta hasta el piso de la sala de inicio
	var top_y := INF
	var bottom_y := -INF
	var min_x := INF
	var max_x := -INF
	for coord: Vector2i in layout:
		var room: Room = layout[coord]
		top_y = minf(top_y, room.global_position.y)
		bottom_y = maxf(bottom_y, room.global_position.y + room.size.y)
		min_x = minf(min_x, room.global_position.x)
		max_x = maxf(max_x, room.global_position.x + room.size.x)
	_lava_top = top_y
	_lava_bottom = bottom_y
	_lava_front = top_y
	# El rect empieza un poco más arriba para que ya haya lava sobre la sala final
	_lava.position = Vector2(min_x - 1500.0, top_y - 800.0)
	_lava.size = Vector2(max_x - min_x + 3000.0, bottom_y - top_y + 1000.0)
	var mat := _lava.material as ShaderMaterial
	mat.set_shader_parameter("rect_size", _lava.size)
	mat.set_shader_parameter("level_px", 800.0)
	_lava.modulate.a = 1.0
	_lava.show()


func _process(delta: float) -> void:
	super._process(delta)
	if not _level_done and not get_tree().paused:
		_level_time += delta
	if not _escaping or get_tree().paused:
		return
	_escape_left = maxf(_escape_left - delta, 0.0)
	var progress := 1.0 - _escape_left / escape_time
	_lava_front = lerpf(_lava_top, _lava_bottom, progress)
	(_lava.material as ShaderMaterial).set_shader_parameter("level_px", _lava_front - _lava.position.y)
	# La lava ocupa todo lo que está por encima del frente
	if _player != null and not _player.is_dead and _player.global_position.y < _lava_front:
		_player.die()


## El portal aparece la primera vez que se vuelve a la sala de inicio. La lava no se detiene.
func _spawn_portal(room: Room) -> void:
	if _portal_spawned:
		return
	_portal_spawned = true
	# El mismo portal al jefe del modo normal
	var portal := BossPortal.new()
	portal.name = "PortalJefe"
	portal.position = Vector2(room.size.x * 0.5, room.size.y - 134.0)
	portal.entered.connect(_on_boss_portal_entered)
	room.add_child(portal)


## Entró al portal: se frena la lava y se muestran los resultados del nivel.
func _on_boss_portal_entered() -> void:
	if _level_done or _player == null or _player.is_dead:
		return
	_level_done = true
	_escaping = false
	# Diferido: el aviso del portal llega en medio del cálculo de colisiones
	_show_results.call_deferred()


func _show_results() -> void:
	var screen := ResultsScreen.new()
	screen.name = "PantallaResultados"
	screen.level_time = _level_time
	screen.kills = _dungeon.kills
	screen.best_combo = _best_combo
	screen.points = _player.points
	screen.menu_scene = menu_scene
	var has_boss := boss_scene != "" and ResourceLoader.exists(boss_scene)
	screen.continue_text = "Continuar" if has_boss else "Jugar de nuevo"
	screen.continue_pressed.connect(_on_results_continue)
	add_child(screen)


## Con sala de jefe va hacia ella; mientras no exista, empieza otra run.
func _on_results_continue() -> void:
	if boss_scene != "" and ResourceLoader.exists(boss_scene):
		super._on_boss_portal_entered()
	else:
		get_tree().reload_current_scene()


## Anota el combo más alto que se logra en el nivel.
func _track_best_combo() -> void:
	var combo: ComboTracker = _player.get_combo()
	if combo != null:
		combo.combo_changed.connect(func(count: int, _pot: int) -> void:
			_best_combo = maxi(_best_combo, count))


# ---------------------------------------------------------------- Lava

func _build_lava() -> void:
	_lava = ColorRect.new()
	_lava.name = "BarreraLava"
	_lava.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lava.z_index = 50
	var mat := ShaderMaterial.new()
	mat.shader = LAVA_SHADER
	_lava.material = mat
	_lava.hide()
	add_child(_lava)
