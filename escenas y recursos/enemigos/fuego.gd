class_name FireHazard
extends Area2D
## Fuego en el piso que dejan las velas del Velador: daña al jugador que lo toca (cada `tick`
## segundos) y se apaga solo al pasar `duration`. Usa un sprite animado (hoja de frames).

var texture: Texture2D = null
var hframes: int = 4
var fps: float = 8.0
var damage: float = 6.0
var tick: float = 0.7
var duration: float = 4.0
## Gravedad con la que cae si no hay piso ni plataforma debajo (px/s²)
var fall_gravity: float = 1800.0
## Capas donde se apoya: piso (capa 1) y plataformas (capa 3 = valor 4)
const GROUND_MASK := 1 | 4
## Zona que daña (centrada de la base del fuego hacia arriba)
var hit_size: Vector2 = Vector2(28, 42)
var sprite_scale: Vector2 = Vector2.ONE
## Si no es cero, el fuego sale salpicado con esta velocidad (px/s) y cae con `fall_gravity`;
## no daña ni cuenta su duración hasta apoyarse en el suelo
var launch_velocity: Vector2 = Vector2.ZERO

var _time: float = 0.0
var _tick_timer: float = 0.0
var _snapped: bool = false
var _falling: bool = false
var _airborne: bool = false
var _vel: Vector2 = Vector2.ZERO
var _fall_speed: float = 0.0
var _sprite: Sprite2D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = hit_size
	shape.shape = rect
	shape.position = Vector2(0.0, -hit_size.y * 0.5)
	add_child(shape)
	_sprite = Sprite2D.new()
	_sprite.texture = texture
	_sprite.hframes = maxi(hframes, 1)
	_sprite.scale = sprite_scale
	_sprite.frame = randi() % _sprite.hframes
	if texture != null:
		# La base del sprite queda en el origen del fuego
		_sprite.offset = Vector2(0.0, -texture.get_height() * 0.5)
	add_child(_sprite)


func _physics_process(delta: float) -> void:
	if not _snapped:
		_snapped = true
		if launch_velocity != Vector2.ZERO:
			_airborne = true
			_vel = launch_velocity
		else:
			_falling = not _snap_to_ground()
	if _airborne:
		_fly(delta)
		return
	if _falling:
		_fall(delta)
	_time += delta
	_tick_timer -= delta
	if _sprite.texture != null:
		_sprite.frame = int(_time * fps + 0.5) % _sprite.hframes
	# Se achica y desaparece en el último medio segundo
	var left := duration - _time
	if left <= 0.0:
		queue_free()
		return
	if left < 0.5:
		_sprite.modulate.a = left / 0.5
	if _tick_timer <= 0.0:
		for body in get_overlapping_bodies():
			if body.is_in_group("players") and body.has_method("take_damage"):
				body.take_damage(damage)
				_tick_timer = tick
				break


## Vuelo de la salpicadura: arco con gravedad hasta apoyarse en piso o plataforma (solo bajando).
func _fly(delta: float) -> void:
	_vel.y = minf(_vel.y + fall_gravity * delta, 1500.0)
	var step := _vel * delta
	# Una pared frena el avance horizontal
	if step.x != 0.0 and not _ray_down(global_position, global_position + Vector2(step.x, 0.0), 1).is_empty():
		_vel.x = 0.0
		step.x = 0.0
	if _vel.y > 0.0:
		var hit := _ray_down(global_position + Vector2(0.0, -4.0), global_position + step)
		if not hit.is_empty():
			global_position = hit["position"]
			_airborne = false
			return
	global_position += step
	_sprite.frame = int(Time.get_ticks_msec() / 1000.0 * fps) % _sprite.hframes
	if global_position.y > 5000.0:
		queue_free()


## Apoya el fuego sobre el piso o plataforma que tenga debajo (ignora jugador y enemigos).
## Devuelve false si no encontró nada cerca: entonces el fuego cae con gravedad (_fall).
func _snap_to_ground() -> bool:
	var hit := _ray_down(global_position + Vector2(0.0, -40.0), global_position + Vector2(0.0, 360.0))
	if hit.is_empty():
		return false
	global_position = hit["position"]
	return true


## Cae con gravedad hasta apoyarse en el piso o en una plataforma (las plataformas solo lo frenan desde arriba).
func _fall(delta: float) -> void:
	_fall_speed = minf(_fall_speed + fall_gravity * delta, 1500.0)
	var step := _fall_speed * delta
	var hit := _ray_down(global_position + Vector2(0.0, -4.0), global_position + Vector2(0.0, step))
	if hit.is_empty():
		global_position.y += step
		if global_position.y > 5000.0:
			queue_free()
	else:
		global_position = hit["position"]
		_falling = false


## Primer piso/plataforma entre `from` y `to` (ignora jugador y enemigos). Vacío si no hay.
func _ray_down(from: Vector2, to: Vector2, mask: int = GROUND_MASK) -> Dictionary:
	var space := get_world_2d().direct_space_state
	var exclude: Array[RID] = []
	for i in 5:
		var query := PhysicsRayQueryParameters2D.create(from, to, mask)
		query.exclude = exclude
		var hit := space.intersect_ray(query)
		if hit.is_empty():
			return {}
		var collider: Object = hit["collider"]
		if collider is CharacterBody2D or collider is RigidBody2D:
			exclude.append(hit["rid"])
			continue
		return hit
	return {}
