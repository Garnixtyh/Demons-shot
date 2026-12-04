class_name Murcielago
extends EnemyBase
## Murciélago: enemigo volador. Patrulla de izquierda a derecha hasta que ve al jugador;
## entonces se acerca describiendo un arco y hace daño por contacto. Después de pegar se aleja
## un instante y vuelve a atacar curvando para el otro lado.
## Si hay una pared en el medio, busca un camino para rodearla (ver vuelo_nav.gd).
## Al escapar atraviesa a los demás enemigos, y cada vez que te hace daño se cura.
## Animaciones del AnimationPlayer: "fly" y "hurt" (al recibir un golpe).

const VueloNav := preload("vuelo_nav.gd")

enum State { IDLE, TRACK, RETREAT }

@export var detect_range: float = 520.0
@export var approach_speed: float = 240.0
## Qué tanto se curva la trayectoria (radianes, cuando está lejos)
@export var arc_angle: float = 1.0
## Segundos que se aleja después de pegar
@export var retreat_time: float = 0.9
@export var retreat_speed: float = 260.0
## Vida que recupera cada vez que le hace daño al jugador (sin pasar de su vida máxima)
@export var heal_on_hit: float = 8.0
## Color del destello al curarse
@export var heal_color: Color = Color(0.45, 1.6, 0.55)
## Altura (px) de lo que flota en reposo
@export var hover_amplitude: float = 10.0
## A qué altura del jugador apunta (negativo = más arriba de sus pies)
@export var aim_offset: Vector2 = Vector2(0, -60)
@export_group("Patrulla")
## Distancia (px) que recorre hacia cada lado de su lugar mientras no ve al jugador
@export var patrol_distance: float = 180.0
@export var patrol_speed: float = 90.0
@export_group("Esquivar paredes")
## Segundos entre un recálculo del camino y el siguiente
@export var repath_time: float = 0.25
## Distancia (px) hacia adelante que revisa antes de curvar o de alejarse
@export var look_ahead: float = 110.0
## Distancia (px) a la que los murciélagos se empiezan a separar entre sí (0 = no se separan)
@export var separation_radius: float = 90.0
@export var separation_speed: float = 110.0
@export_group("")

var _state: State = State.IDLE
var _arc_sign: float = 1.0
var _timer: float = 0.0
var _time: float = 0.0
var _home: Vector2 = Vector2.ZERO
var _body_shape: CollisionShape2D
var _path: PackedVector2Array = PackedVector2Array()
## true si la última revisión encontró el camino recto despejado
var _direct: bool = true
var _repath_timer: float = 0.0
## Sentido de la patrulla: 1 = derecha, -1 = izquierda
var _patrol_dir: float = 1.0
## Para detectar que quedó trabado: dónde estaba y hace cuánto casi no se mueve
var _stuck_origin: Vector2 = Vector2.ZERO
var _stuck_time: float = 0.0
## Enemigos que está atravesando (se vuelve a chocar con cada uno cuando ya no se superponen)
var _ghosted: Array[PhysicsBody2D] = []


func _ready() -> void:
	# Vuela: sin gravedad ANTES de la base, así no colisiona con las plataformas (las atraviesa)
	uses_gravity = false
	super._ready()
	_home = global_position
	_stuck_origin = global_position
	_body_shape = get_node_or_null("CollisionShape2D") as CollisionShape2D
	# Repartidos, para que no calculen todos el camino en el mismo cuadro
	_repath_timer = randf() * repath_time
	_patrol_dir = 1.0 if randf() < 0.5 else -1.0
	_play_loop(&"fly")


func _ai(delta: float, player: Node2D) -> void:
	_time += delta
	if _state == State.RETREAT:
		_ignore_enemies()
	else:
		_restore_enemy_collisions()
	match _state:
		State.IDLE:
			_patrol(delta)
			if player != null and global_position.distance_to(player.global_position) < detect_range:
				_arc_sign = 1.0 if randf() < 0.5 else -1.0
				_state = State.TRACK
		State.TRACK:
			if player == null or global_position.distance_to(player.global_position) > detect_range * 1.8:
				_home = global_position
				_state = State.IDLE
				return
			_track(delta, player)
		State.RETREAT:
			_timer -= delta
			var away := Vector2.ZERO
			if player != null:
				away = (global_position - player.global_position).normalized()
			away = (away + Vector2(0.0, -0.7)).normalized()
			away = _open_direction(away, player)
			velocity = velocity.lerp(away * retreat_speed, 1.0 - exp(-5.0 * delta))
			face(velocity.x)
			if _timer <= 0.0:
				_arc_sign = -_arc_sign
				_state = State.TRACK


## Sin jugador a la vista: va y viene en horizontal alrededor de su lugar, aleteando.
## Da la vuelta al llegar al límite o si tiene una pared adelante.
func _patrol(delta: float) -> void:
	var offset_x := global_position.x - _home.x
	if offset_x * _patrol_dir >= patrol_distance or _wall_ahead(_patrol_dir):
		_patrol_dir = -_patrol_dir
	# Mantiene la altura de su lugar, con el sube y baja del aleteo
	var target_y := _home.y + sin(_time * 4.0) * hover_amplitude
	var wanted := Vector2(_patrol_dir * patrol_speed, (target_y - global_position.y) * 4.0)
	velocity = velocity.lerp(wanted + _separation(), 1.0 - exp(-5.0 * delta))
	face(_patrol_dir)


## true si en esa dirección (1 o -1) está por chocar contra una pared.
func _wall_ahead(dir: float) -> bool:
	for i in get_slide_collision_count():
		if get_slide_collision(i).get_normal().x * dir < -0.7:
			return true
	var nav: RefCounted = VueloNav.get_for(self, _body_shape, global_position)
	return nav != null and not nav.line_clear(global_position, global_position + Vector2(dir * look_ahead * 0.5, 0.0))


## Persigue al jugador: en arco si tiene el camino despejado, rodeando las paredes si no.
func _track(delta: float, player: Node2D) -> void:
	var target := player.global_position + aim_offset
	var nav: RefCounted = VueloNav.get_for(self, _body_shape, target)
	_repath_timer -= delta
	_check_stuck(delta)
	if nav != null and _repath_timer <= 0.0:
		_repath_timer = repath_time
		_direct = _stuck_time <= 0.0 and nav.line_clear(global_position, target)
		_path = PackedVector2Array() if _direct else nav.find_path(global_position, target)

	var dir: Vector2
	var turn_rate := 6.0
	if _direct or _path.is_empty():
		dir = _arc_direction(nav, target)
	elif global_position.distance_to(_path[_path.size() - 1]) < VueloNav.CELL * 1.5:
		# Llegó al final del camino (por ejemplo, el jugador está pegado a una pared): va derecho a él
		dir = global_position.direction_to(target)
	else:
		dir = global_position.direction_to(_next_waypoint(nav))
		# Siguiendo un camino dobla más rápido, para no abrirse en las esquinas
		turn_rate = 12.0
	var wanted := dir * approach_speed + _separation()
	velocity = velocity.lerp(wanted.limit_length(approach_speed), 1.0 - exp(-turn_rate * delta))
	face(velocity.x)


## Lejos curva mucho, cerca va derecho. Si la curva lo manda contra una pared, curva para el
## otro lado; si tampoco se puede, va recto.
func _arc_direction(nav: RefCounted, target: Vector2) -> Vector2:
	var to_target := target - global_position
	var straight := to_target.normalized()
	var bend := arc_angle * clampf(to_target.length() / detect_range, 0.0, 1.0)
	var curved := straight.rotated(_arc_sign * bend)
	if nav == null:
		return curved
	var reach := minf(look_ahead, to_target.length())
	if nav.line_clear(global_position, global_position + curved * reach):
		return curved
	var mirrored := straight.rotated(-_arc_sign * bend)
	if nav.line_clear(global_position, global_position + mirrored * reach):
		_arc_sign = -_arc_sign
		return mirrored
	return straight


## El punto más lejano del camino al que puede ir en línea recta (recorta las esquinas de más).
func _next_waypoint(nav: RefCounted) -> Vector2:
	for i in range(_path.size() - 1, 0, -1):
		if nav.line_clear(global_position, _path[i]):
			return _path[i]
	# Ninguno se ve: avanza celda por celda
	while _path.size() > 1 and global_position.distance_to(_path[0]) < VueloNav.CELL * 0.6:
		_path.remove_at(0)
	return _path[0]


## Para alejarse: la dirección más parecida a `wanted` que no termine contra una pared.
func _open_direction(wanted: Vector2, player: Node2D) -> Vector2:
	if player == null:
		return wanted
	var nav: RefCounted = VueloNav.get_for(self, _body_shape, player.global_position + aim_offset)
	if nav == null:
		return wanted
	for angle in [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8, 2.5, -2.5]:
		var dir := wanted.rotated(angle)
		if nav.line_clear(global_position, global_position + dir * look_ahead):
			return dir
	return wanted


## Empuje para alejarse de los otros murciélagos que estén muy cerca.
func _separation() -> Vector2:
	if separation_radius <= 0.0:
		return Vector2.ZERO
	var push := Vector2.ZERO
	for other in get_tree().get_nodes_in_group("enemies"):
		if other == self or not other is Murcielago or other.dead:
			continue
		var offset: Vector2 = global_position - other.global_position
		var distance := offset.length()
		if distance < separation_radius and distance > 0.01:
			push += offset / distance * (1.0 - distance / separation_radius)
	return push.limit_length(1.0) * separation_speed


## Si en medio segundo casi no se movió, durante un rato sigue el camino aunque la línea parezca libre.
func _check_stuck(delta: float) -> void:
	if _stuck_time > 0.0:
		_stuck_time -= delta
		return
	_stuck_time -= delta
	if _stuck_time > -0.5:
		return
	var moved := global_position.distance_to(_stuck_origin)
	_stuck_origin = global_position
	if moved < 20.0:
		_stuck_time = 0.8
		_repath_timer = 0.0
		_arc_sign = -_arc_sign
	else:
		_stuck_time = 0.0


func _on_contact_hit(_player: Node) -> void:
	_state = State.RETREAT
	_timer = retreat_time
	# Ya en este mismo cuadro puede escapar a través de los demás
	_ignore_enemies()


## Se cura solo si el golpe le sacó vida de verdad (el parry, el dash o un escudo lo evitan).
func hurt_player(player: Node, amount: float, knockback_mult: float = 1.0) -> void:
	var before: float = player.health if "health" in player else 0.0
	super(player, amount, knockback_mult)
	if "health" in player and player.health < before:
		_heal(heal_on_hit)


func _heal(amount: float) -> void:
	if dead or amount <= 0.0 or health >= max_health:
		return
	health = minf(health + amount, max_health)
	_update_health_bar()
	if _visual == null:
		return
	_visual.modulate = heal_color
	create_tween().tween_property(_visual, "modulate", Color.WHITE, 0.35)


## Reproduce "hurt" desde el principio y después vuelve a volar.
func _on_hurt() -> void:
	if _anim == null or not _anim.has_animation(&"hurt"):
		return
	_anim.stop()
	_anim.play(&"hurt")
	_anim.queue(&"fly")


## Deja de chocar con los demás enemigos (también con los que aparezcan mientras escapa).
func _ignore_enemies() -> void:
	for other in get_tree().get_nodes_in_group("enemies"):
		if other != self and other is PhysicsBody2D and not _ghosted.has(other):
			_ghosted.append(other)
			add_collision_exception_with(other)


## Vuelve a chocar con cada enemigo recién cuando se separaron, para no salir empujado de golpe.
func _restore_enemy_collisions() -> void:
	for i in range(_ghosted.size() - 1, -1, -1):
		if not is_instance_valid(_ghosted[i]):
			_ghosted.remove_at(i)
		elif not _overlaps(_ghosted[i]):
			remove_collision_exception_with(_ghosted[i])
			_ghosted.remove_at(i)


func _overlaps(other: Node) -> bool:
	var other_shape := other.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if _body_shape == null or other_shape == null or other_shape.disabled:
		return false
	var mine: Rect2 = _body_shape.global_transform * _body_shape.shape.get_rect()
	var theirs: Rect2 = other_shape.global_transform * other_shape.shape.get_rect()
	return mine.grow(4.0).intersects(theirs)
