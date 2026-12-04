class_name Velador
extends EnemyBase
## Velador: enemigo a distancia. Se queda en su lugar mirando al jugador y le lanza su vela en
## arco. Si el jugador se le acerca, pega un saltito hacia el lado contrario; si atrás tiene una
## pared, salta por encima del jugador y cae a su espalda.
## La vela hace daño al impactar y deja fuegos en el piso que dañan un tiempo (vela_proyectil.gd y
## fuego.gd). Usa las animaciones "idle" y "shot" de su escena.
## Subir a plataformas: lo hace la clase base (EnemyBase), igual que todos los enemigos terrestres.

enum State { IDLE, THROW, HOP }

## Distancia máxima a la que lanza
@export var throw_range: float = 800.0
@export var throw_cooldown: float = 2.5
## Segundos desde que empieza la animación "shot" hasta que suelta la vela
@export var throw_delay: float = 0.35
## Velocidad aproximada de la vela (define cuánto tarda en llegar)
@export var throw_speed: float = 600.0
@export var candle_gravity: float = 900.0
@export var candle_damage: float = 15.0
## Segundos que vive la vela en el aire; al cumplirse desaparece (0 = sin límite)
@export var candle_lifetime: float = 3.0
@export_group("Fuego")
@export var fire_count: int = 3
## Separación horizontal entre los fuegos
@export var fire_spacing: float = 45.0
@export var fire_damage: float = 6.0
@export var fire_tick: float = 0.7
@export var fire_duration: float = 4.0
## Sprite del fuego (hoja de frames en horizontal). Vacío = sprites/enemigos/velador/fuego.png
@export var fire_texture: Texture2D
@export var fire_hframes: int = 4
## Tamaño del sprite del fuego (y de su zona de daño)
@export var fire_scale: Vector2 = Vector2(1, 1)
@export_subgroup("Salpicadura")
## Velocidad horizontal con la que sale despedido cada fuego al impactar la vela (px/s)
@export var splash_speed: float = 240.0
## Impulso hacia arriba (px/s)
@export var splash_lift: float = 420.0
## Gravedad con la que caen los fuegos (px/s²)
@export var splash_gravity: float = 1200.0
@export_group("Escape")
## Si el jugador se acerca más que esto (px, en horizontal), salta para escapar
@export var keep_distance: float = 110.0
## Espera (s) entre un salto de escape y el siguiente
@export var hop_cooldown: float = 0.8
## Mini salto hacia atrás: impulso hacia arriba (px/s) y distancia que recorre (px)
@export var hop_jump: float = 420.0
@export var hop_distance: float = 150.0
## Salto por encima del jugador (cuando hay pared atrás): impulso y cuánto más allá de él cae
@export var vault_jump: float = 800.0
@export var vault_behind: float = 200.0
@export_group("")

const DEFAULT_FIRE := "res://sprites/enemigos/velador/fuego.png"
const DEFAULT_CANDLE := "res://sprites/enemigos/velador/vela.png"

var _state: State = State.IDLE
var _timer: float = 0.0
var _cooldown: float = 1.0
var _thrown: bool = false
var _hand_candle: Node2D = null
var _hop_wait: float = 0.0
## Velocidad horizontal del salto en curso
var _hop_speed: float = 0.0


func _ready() -> void:
	super._ready()
	if _visual != null:
		_hand_candle = _visual.get_node_or_null("Vela") as Node2D
	if fire_texture == null and ResourceLoader.exists(DEFAULT_FIRE):
		fire_texture = load(DEFAULT_FIRE)
	_play_loop(&"idle")


func _ai(delta: float, player: Node2D) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_hop_wait = maxf(_hop_wait - delta, 0.0)
	match _state:
		State.IDLE:
			velocity.x = 0.0
			if player == null:
				return
			face(player.global_position.x - global_position.x)
			var dist := global_position.distance_to(player.global_position)
			if _should_hop(player):
				_start_hop(player)
				return
			if _cooldown <= 0.0 and dist < throw_range and _can_see(player):
				_start_throw()
		State.THROW:
			velocity.x = 0.0
			_timer += delta
			if not _thrown and _timer >= throw_delay:
				_thrown = true
				if player != null:
					_throw_at(player)
			var shot_length := _anim.get_animation(&"shot").length if _anim != null and _anim.has_animation(&"shot") else 0.6
			if _timer >= maxf(shot_length, throw_delay + 0.1):
				_end_throw()
		State.HOP:
			_timer += delta
			velocity.x = _hop_speed
			if player != null:
				face(player.global_position.x - global_position.x)
			# Termina al tocar el piso (o por las dudas, a los 2 s)
			if (_timer > 0.1 and is_on_floor()) or _timer > 2.0:
				velocity.x = 0.0
				_state = State.IDLE
				_hop_wait = hop_cooldown


## Solo se acomoda y salta hacia las plataformas cuando no está lanzando la vela
func _can_climb_now() -> bool:
	return _state == State.IDLE


## Salta si el jugador está cerca y a su altura (si está más arriba, lo sigue como siempre)
func _should_hop(player: Node2D) -> bool:
	var offset := player.global_position - global_position
	return _hop_wait <= 0.0 and is_on_floor() and absf(offset.x) < keep_distance \
			and absf(offset.y) < climb_min_height


func _start_hop(player: Node2D) -> void:
	var dx := player.global_position.x - global_position.x
	# Hacia el lado contrario del jugador (si están en el mismo punto, hacia atrás)
	var away := -signf(dx) if not is_zero_approx(dx) else -facing
	var jump := hop_jump
	var direction := away
	var distance := hop_distance
	if _wall_in_direction(away, hop_distance):
		# Acorralado: salta atravesando al jugador y cae a su espalda
		jump = vault_jump
		direction = -away
		distance = absf(dx) + vault_behind
	var air_time := 2.0 * jump / maxf(gravity, 1.0)
	_hop_speed = direction * distance / maxf(air_time, 0.1)
	velocity = Vector2(_hop_speed, -jump)
	_state = State.HOP
	_timer = 0.0


## true si hay pared o escenario fijo a menos de `distance` px del borde del cuerpo, hacia `direction`
func _wall_in_direction(direction: float, distance: float) -> bool:
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null or shape_node.shape == null:
		return false
	var body := shape_node.global_transform * shape_node.shape.get_rect()
	var exclude: Array[RID] = [get_rid()]
	for group in ["players", "enemies", "pushables"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is CollisionObject2D:
				exclude.append(node.get_rid())
	var space := get_world_2d().direct_space_state
	# Un rayo a media altura y otro cerca de la cabeza
	for height in [0.5, 0.15]:
		var from := Vector2(body.get_center().x, body.position.y + body.size.y * height)
		var to := from + Vector2(direction * (body.size.x * 0.5 + distance), 0.0)
		var query := PhysicsRayQueryParameters2D.create(from, to, 1, exclude)
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and (hit.collider is StaticBody2D or hit.collider is TileMapLayer):
			return true
	return false


## true si no hay una pared entre él y el jugador. Las plataformas (de un solo sentido) no
## tapan la vista, solo el escenario fijo (paredes y tiles con colisión).
func _can_see(player: Node2D) -> bool:
	var from := global_position + Vector2(0.0, -45.0)
	var to := player.global_position + Vector2(0.0, -40.0)
	var exclude: Array[RID] = [get_rid()]
	for group in ["players", "enemies", "pushables"]:
		for node in get_tree().get_nodes_in_group(group):
			if node is CollisionObject2D:
				exclude.append(node.get_rid())
	var query := PhysicsRayQueryParameters2D.create(from, to, 1, exclude)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or not (hit.collider is StaticBody2D or hit.collider is TileMapLayer)


## El parry corta el salto
func _on_stunned() -> void:
	if _state == State.HOP:
		_state = State.IDLE
		_hop_wait = hop_cooldown


func _start_throw() -> void:
	_state = State.THROW
	_timer = 0.0
	_thrown = false
	if _anim != null and _anim.has_animation(&"shot"):
		_anim.speed_scale = 1.0
		_anim.play(&"shot")


func _end_throw() -> void:
	_state = State.IDLE
	_cooldown = throw_cooldown
	# Vuelve a tener una vela en la mano
	if _hand_candle != null:
		_hand_candle.show()
	_play_loop(&"idle")


## Lanza la vela en arco para que caiga sobre la posición actual del jugador
func _throw_at(player: Node2D) -> void:
	var start := global_position + Vector2(facing * 27.0, -45.0)
	var texture: Texture2D = null
	var candle_scale := _visual.scale if _visual != null else Vector2.ONE
	if _hand_candle != null:
		start = _hand_candle.global_position
		candle_scale = _hand_candle.global_scale.abs()
		if _hand_candle is Sprite2D:
			texture = (_hand_candle as Sprite2D).texture
		_hand_candle.hide()
	if texture == null and ResourceLoader.exists(DEFAULT_CANDLE):
		texture = load(DEFAULT_CANDLE)
	var target := player.global_position + Vector2(0.0, -40.0)
	var flight := clampf(start.distance_to(target) / throw_speed, 0.45, 1.5)
	# Trayectoria balística: llega al objetivo en `flight` segundos
	var vel := Vector2((target.x - start.x) / flight,
			(target.y - start.y - 0.5 * candle_gravity * flight * flight) / flight)

	var candle := CandleProjectile.new()
	candle.thrower = self
	candle.velocity = vel
	candle.fall_gravity = candle_gravity
	candle.damage = candle_damage
	candle.texture = texture
	candle.sprite_scale = candle_scale
	candle.fire_count = fire_count
	candle.fire_spacing = fire_spacing
	candle.fire_damage = fire_damage
	candle.fire_tick = fire_tick
	candle.fire_duration = fire_duration
	candle.fire_texture = fire_texture
	candle.fire_hframes = fire_hframes
	candle.fire_scale = fire_scale
	candle.splash_speed = splash_speed
	candle.splash_lift = splash_lift
	candle.splash_gravity = splash_gravity
	candle.lifetime = candle_lifetime
	get_parent().add_child(candle)
	candle.global_position = start


func _on_died() -> void:
	if _hand_candle != null:
		_hand_candle.show()
