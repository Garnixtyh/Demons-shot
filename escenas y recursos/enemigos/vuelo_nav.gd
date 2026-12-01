extends RefCounted
## Navegación para enemigos voladores: una grilla por sala que marca dónde NO entra el cuerpo
## del enemigo y busca caminos (A*) rodeando las paredes.
##
## Solo cuenta el escenario fijo (StaticBody2D y tiles con colisión). Jugadores, enemigos,
## barriles y la pava no son obstáculos. Las plataformas de un solo sentido tampoco, porque
## están en otra capa de colisión y los voladores las atraviesan.
##
## La grilla se comparte entre los enemigos iguales de una misma sala y se rehace cada
## REFRESH_MSEC (así se entera de puertas o paredes que cambian).

## Tamaño de cada celda (px). Más chico = caminos más finos pero más costosos
const CELL := 32.0
const REFRESH_MSEC := 1000
## Aire extra que se deja entre el cuerpo y las paredes (px)
const CLEARANCE := 5.0
## Si el padre no es una Room, margen de la grilla alrededor del enemigo y su objetivo (px)
const FREE_MARGIN := 384.0
## Cuántos anillos de celdas se revisan para encontrar una libre
const SEARCH_RINGS := 8

## Grillas compartidas: clave -> instancia de este script
static var _cache: Dictionary = {}

var _grid: AStarGrid2D
var _region: Rect2i
var _built_msec: int = 0
var _owner_ref: WeakRef


## La grilla que le sirve a `body` para ir hasta `target` (la crea o la rehace si hace falta).
## Devuelve null si el cuerpo no tiene colisión.
static func get_for(body: CharacterBody2D, shape_node: CollisionShape2D, target: Vector2) -> RefCounted:
	if shape_node == null or shape_node.shape == null:
		return null
	var parent := body.get_parent()
	var room := parent as Room
	var needed: Rect2
	if room != null:
		needed = Rect2(room.global_position, room.size)
	else:
		needed = Rect2(body.global_position, Vector2.ZERO).expand(target)
	var size := shape_node.shape.get_rect().size * shape_node.global_scale.abs()
	var key := "%d_%d_%d" % [parent.get_instance_id(), roundi(size.x), roundi(size.y)]
	var now := Time.get_ticks_msec()
	var nav: RefCounted = _cache.get(key)
	if nav != null and now - nav._built_msec < REFRESH_MSEC and nav._covers(needed):
		return nav
	# Se tiran las grillas de salas que ya no existen
	for old_key in _cache.keys():
		if _cache[old_key]._owner_ref.get_ref() == null:
			_cache.erase(old_key)
	nav = new()
	nav._owner_ref = weakref(parent)
	nav._build(body, shape_node, needed if room != null else needed.grow(FREE_MARGIN))
	_cache[key] = nav
	return nav


## true si el cuerpo puede ir en línea recta de `from` a `to` sin tocar paredes.
func line_clear(from: Vector2, to: Vector2) -> bool:
	var distance := from.distance_to(to)
	var steps := ceili(distance / (CELL * 0.5))
	for i in range(1, steps + 1):
		var t := float(i) / float(steps)
		# El primer tramo no cuenta: pegado a una pared, la celda propia puede figurar ocupada
		if distance * t < CELL * 0.75:
			continue
		if is_blocked(from.lerp(to, t)):
			return false
	return true


## true si en ese punto el cuerpo chocaría. Fuera de la grilla cuenta como libre.
func is_blocked(point: Vector2) -> bool:
	var id := _to_cell(point)
	return _region.has_point(id) and _grid.is_point_solid(id)


## Camino (puntos del mundo) de `from` a `to` rodeando paredes. Si no se puede llegar,
## devuelve el que más se acerca. Vacío si no hay ninguno.
func find_path(from: Vector2, to: Vector2) -> PackedVector2Array:
	var path := PackedVector2Array()
	var start := _free_cell_near(from)
	var goal := _free_cell_near(to)
	if not _region.has_point(start) or not _region.has_point(goal):
		return path
	for id in _grid.get_id_path(start, goal, true):
		path.append(_to_world(id))
	return path


func _build(body: CharacterBody2D, shape_node: CollisionShape2D, area: Rect2) -> void:
	_built_msec = Time.get_ticks_msec()
	var first := _to_cell(area.position)
	var last := _to_cell(area.end - Vector2.ONE)
	_region = Rect2i(first, last - first + Vector2i.ONE)
	_grid = AStarGrid2D.new()
	_grid.region = _region
	_grid.cell_size = Vector2(CELL, CELL)
	# En diagonal solo si no roza una esquina
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()

	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape_node.shape
	query.collision_mask = body.collision_mask
	query.margin = CLEARANCE
	var xform := shape_node.global_transform
	var offset := shape_node.global_position - body.global_position
	# Lo que se mueve no es obstáculo (y así no tapa los resultados de las paredes)
	var exclude: Array[RID] = []
	for group in ["players", "enemies", "pushables"]:
		for node in body.get_tree().get_nodes_in_group(group):
			if node is CollisionObject2D:
				exclude.append(node.get_rid())
	query.exclude = exclude
	var space := body.get_world_2d().direct_space_state
	for x in range(_region.position.x, _region.end.x):
		for y in range(_region.position.y, _region.end.y):
			var id := Vector2i(x, y)
			xform.origin = _to_world(id) + offset
			query.transform = xform
			for hit in space.intersect_shape(query, 8):
				var collider: Object = hit.collider
				if collider is StaticBody2D or collider is TileMapLayer:
					_grid.set_point_solid(id, true)
					break


func _covers(area: Rect2) -> bool:
	return _region.has_point(_to_cell(area.position)) \
			and _region.has_point(_to_cell(area.end - Vector2.ONE))


## La celda libre más cercana a `point` (si no encuentra, devuelve la del punto).
func _free_cell_near(point: Vector2) -> Vector2i:
	var center := _to_cell(point).clamp(_region.position, _region.end - Vector2i.ONE)
	if not _grid.is_point_solid(center):
		return center
	for ring in range(1, SEARCH_RINGS + 1):
		var best := center
		var best_distance := INF
		for x in range(-ring, ring + 1):
			for y in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) != ring:
					continue
				var id := center + Vector2i(x, y)
				if not _region.has_point(id) or _grid.is_point_solid(id):
					continue
				var distance := point.distance_squared_to(_to_world(id))
				if distance < best_distance:
					best_distance = distance
					best = id
		if best_distance < INF:
			return best
	return center


func _to_cell(point: Vector2) -> Vector2i:
	return Vector2i((point / CELL).floor())


## Centro de la celda en el mundo
func _to_world(id: Vector2i) -> Vector2:
	return (Vector2(id) + Vector2(0.5, 0.5)) * CELL
