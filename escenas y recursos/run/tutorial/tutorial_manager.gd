class_name TutorialManager
extends DungeonManager
## Nivel tutorial. Es una mazmorra armada a mano (tutorial.tscn) que se recorre de abajo hacia
## arriba: reusa del DungeonManager las puertas, el altar, la lava, el portal y los resultados.
## Lo que cambia:
##  - Los enemigos son maniquíes (y pollitos en la sala de las puertas). Salen en cada Marker2D del nodo "Pollitos" de la sala
##    (movelos o agregá más en el editor). Las puertas se cierran hasta matarlos.
##  - Durante el escape vuelven a salir, igual que en la mazmorra.
##  - Al morir no hay pantalla de muerte: se reaparece en la entrada de la sala. Si es durante el
##    escape, se reaparece en la sala final y la lava vuelve a empezar desde arriba.

## Segundos entre la muerte y la reaparición
const RETRY_DELAY := 1.0


## Las salas ya están puestas en la escena: solo se anota el tipo de cada una (sin oleadas al azar).
func _use_placed_rooms(rooms: Array) -> void:
	for node in rooms:
		var room := node as Room
		_kind[room.grid_coord] = KIND_BY_ROOM.get(room.kind, "enemigos")


func _enter_enemy_room(coord: Vector2i, room: Room) -> void:
	# Cada Marker2D es un enemigo: "Pollito..." = pollito, cualquier otro nombre = maniquí
	var spawns: Array = []
	var holder := room.get_node_or_null("Pollitos")
	if holder != null:
		for marker in holder.get_children():
			var id := "pollito" if marker.name.begins_with("Pollito") else "maniqui"
			spawns.append([id, (marker as Node2D).position])
	if spawns.is_empty():
		return
	if _escaping:
		# Reaparecen, pero las puertas quedan abiertas
		if not _escape_spawned.has(coord):
			_escape_spawned[coord] = true
			_spawn_enemies(room, spawns)
		return
	if _spawned.has(coord):
		return
	_spawned[coord] = true
	_locked_room = room
	_refresh_doors()
	await _spawn_enemies(room, spawns).cleared
	if not is_inside_tree():
		return
	if _locked_room == room:
		_locked_room = null
	_refresh_doors()


## Hace aparecer cada enemigo ([id, posición]) con la misma marca de aparición de la mazmorra.
func _spawn_enemies(room: Room, spawns: Array) -> DungeonDirector.WaveRun:
	var run := DungeonDirector.WaveRun.new()
	run.alive = spawns.size()
	for entry in spawns:
		_dungeon._spawn_enemy(room, entry[0], entry[1], run)
	return run


# ---------------------------------------------------------------- Reintento

func _on_player_died() -> void:
	await get_tree().create_timer(RETRY_DELAY).timeout
	if not is_inside_tree() or _level_done:
		return
	if _escaping:
		_restart_escape()
	else:
		_player.respawn()


## Vuelve al altar con la lava otra vez arriba.
func _restart_escape() -> void:
	var coord := current_coord
	for key: Vector2i in layout:
		if _kind.get(key, "") == "final":
			coord = key
	var room: Room = layout[coord]
	_escape_left = escape_time
	_lava_front = _lava_top
	_escape_spawned.clear()
	for enemy in get_tree().get_nodes_in_group("wave_enemies"):
		enemy.queue_free()
	if room != current_room:
		room.set_active(true)
		current_room.set_active(false)
		current_room = room
		current_coord = coord
	var start := room.start_position()
	_player.spawn_position = start
	_player.fall_death_y = room.global_position.y + room.size.y + 800.0
	_camera.zoom = _zoom_for(room)
	_camera.global_position = _camera_target(room, start)
	get_tree().call_group("players", "set_combo_pause", false)
	_player.respawn()
