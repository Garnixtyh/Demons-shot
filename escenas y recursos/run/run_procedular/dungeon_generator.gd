class_name DungeonGenerator
extends RefCounted
## Arma el piso de la mazmorra: una torre vertical. Sala de inicio abajo (0,0), salas de enemigos
## encima (0,-1), (0,-2)... y la sala final arriba de todo.
## La tienda (derecha) y la sala del tesoro (izquierda) se pegan al costado de una sala de enemigos:
## hay UNA de cada una por piso, asegurada (pueden caer en la misma sala o en salas distintas).
## (La sala del tesoro tiene su puerta a la derecha y la tienda a la izquierda, igual que en mapa_run.)

const DIR_SALAS := "res://escenas y recursos/run/run_procedular/salas/"
const DIR_ESPECIALES := "res://escenas y recursos/run/run_procedular/salas_especiales/"


## Devuelve una lista de { "coord": Vector2i, "kind": String, "data": RoomData, "wave": String }
static func generate(rng: RandomNumberGenerator, enemy_rooms: int) -> Array[Dictionary]:
	var plan: Array[Dictionary] = []
	var pool := load_pool(DIR_SALAS)
	enemy_rooms = maxi(enemy_rooms, 1)
	plan.append(_entry(Vector2i(0, 0), "inicio", special("inicio"), rng))
	var last: RoomData = null
	for i in enemy_rooms:
		var data := _pick_room(pool, last, rng)
		last = data
		plan.append(_entry(Vector2i(0, -(i + 1)), "enemigos", data, rng))
	plan.append(_entry(Vector2i(0, -(enemy_rooms + 1)), "final", special("final"), rng))
	# Una tienda y un tesoro por piso, cada una al costado de alguna sala de enemigos
	var treasure_at := rng.randi() % enemy_rooms
	var shop_at := rng.randi() % enemy_rooms
	plan.append(_entry(Vector2i(-1, -(treasure_at + 1)), "tesoro", special("tesoro"), rng))
	plan.append(_entry(Vector2i(1, -(shop_at + 1)), "tienda", special("tienda"), rng))
	return plan


## Arma el piso a partir de una grilla de texto de DungeonLayouts (I, F, N, T, S).
## Las coordenadas quedan relativas a la sala de inicio, que es (0,0). Devuelve [] si no tiene inicio.
static func from_layout(rng: RandomNumberGenerator, rows: Array) -> Array[Dictionary]:
	var cells: Array = []
	var start := Vector2i(-1, -1)
	for r in rows.size():
		var line: String = rows[r]
		for c in line.length():
			var ch := line[c]
			if ch == "." or ch == " ":
				continue
			cells.append([Vector2i(c, r), ch])
			if ch == "I":
				start = Vector2i(c, r)
	var plan: Array[Dictionary] = []
	if start.x < 0:
		return plan
	var pool := load_pool(DIR_SALAS)
	var last: RoomData = null
	for cell in cells:
		var coord: Vector2i = cell[0] - start
		match cell[1]:
			"I":
				plan.append(_entry(coord, "inicio", special("inicio"), rng))
			"F":
				plan.append(_entry(coord, "final", special("final"), rng))
			"T":
				plan.append(_entry(coord, "tesoro", special("tesoro"), rng))
			"S":
				plan.append(_entry(coord, "tienda", special("tienda"), rng))
			"N":
				var data := _pick_room(pool, last, rng)
				last = data
				plan.append(_entry(coord, "enemigos", data, rng))
	return plan


static func _entry(coord: Vector2i, kind: String, data: RoomData, rng: RandomNumberGenerator) -> Dictionary:
	var wave := ""
	if kind == "enemigos" and data != null and not data.waves.is_empty():
		wave = data.waves[rng.randi() % data.waves.size()]
	return {"coord": coord, "kind": kind, "data": data, "wave": wave}


static func _pick_room(pool: Array[RoomData], last: RoomData, rng: RandomNumberGenerator) -> RoomData:
	var options := pool.filter(func(d: RoomData) -> bool: return d != last)
	if options.is_empty():
		options = pool
	if options.is_empty():
		return null
	return options[rng.randi() % options.size()]


## Todas las salas (.tres de RoomData) de una carpeta
static func load_pool(dir_path: String) -> Array[RoomData]:
	var result: Array[RoomData] = []
	for file in DirAccess.get_files_at(dir_path):
		# En el juego exportado los recursos aparecen como "x.tres.remap"
		var clean := file.trim_suffix(".remap")
		if not clean.ends_with(".tres"):
			continue
		var res := load(dir_path + clean) as RoomData
		if res != null and res.scene != null:
			result.append(res)
	return result


## Sala especial por id ("inicio", "final", "tienda", "tesoro")
static func special(id: String) -> RoomData:
	return load(DIR_ESPECIALES + id + ".tres") as RoomData


## Busca las posiciones de enemigos de una oleada por id (las mismas oleadas del modo normal)
static func wave_spawns(wave_id: String) -> Array:
	for phase: int in WavePool.WAVES_BY_PHASE:
		var waves: Dictionary = WavePool.WAVES_BY_PHASE[phase]
		if waves.has(wave_id):
			return waves[wave_id]
	return []


## Ids de todas las oleadas de WavePool (para la caja de Pandora)
static func all_wave_ids() -> Array:
	var ids: Array = []
	for phase: int in WavePool.WAVES_BY_PHASE:
		for id in WavePool.WAVES_BY_PHASE[phase]:
			if not ids.has(id):
				ids.append(id)
	return ids
