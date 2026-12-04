class_name CandleProjectile
extends Area2D
## Vela lanzada por el Velador. Vuela en arco (gravedad propia); al tocar al jugador le hace daño
## y, al impactar contra algo (jugador, piso o pared), se apaga y deja fuegos (FireHazard).

var thrower: Node = null
var velocity: Vector2 = Vector2.ZERO
var fall_gravity: float = 900.0
var damage: float = 15.0
## Vueltas por segundo que gira en el aire (radianes/s)
var spin: float = 12.0
var texture: Texture2D = null
## Tamaño del sprite (igual al de la vela que tenía en la mano)
var sprite_scale: Vector2 = Vector2.ONE
var fire_count: int = 3
var fire_spacing: float = 70.0
var fire_damage: float = 6.0
var fire_tick: float = 0.7
var fire_duration: float = 4.0
var fire_texture: Texture2D = null
var fire_hframes: int = 4
var fire_scale: Vector2 = Vector2.ONE
## Salpicadura del fuego al impactar: velocidad horizontal, impulso hacia arriba y gravedad (px/s)
var splash_speed: float = 240.0
var splash_lift: float = 420.0
var splash_gravity: float = 1200.0
## Segundos de vida en el aire; al cumplirse desaparece (0 = sin límite)
var lifetime: float = 0.0

const PLATFORM_LAYER := 4

var _impacted: bool = false
var _age: float = 0.0
## true después de un parry del jugador: ahora daña a los enemigos en vez de al jugador
var reflected: bool = false
## Daño que hace a un enemigo al volver
var reflect_damage: float = 20.0


## El parry del jugador la manda de vuelta hacia quien la lanzó
func deflect() -> void:
	if _impacted or reflected:
		return
	reflected = true
	var target := global_position + Vector2(-signf(velocity.x) * 400.0, -80.0)
	if is_instance_valid(thrower) and thrower is Node2D:
		target = (thrower as Node2D).global_position + Vector2(0.0, -40.0)
	var flight := clampf(global_position.distance_to(target) / 700.0, 0.3, 1.2)
	velocity = Vector2((target.x - global_position.x) / flight,
			(target.y - global_position.y - 0.5 * fall_gravity * flight * flight) / flight)


func _ready() -> void:
	add_to_group("enemy_projectiles")
	collision_layer = 0
	# Solo piso y paredes (capa 1): las plataformas de un solo sentido las atraviesa
	collision_mask = 1
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 14.0 * maxf(sprite_scale.x, sprite_scale.y)
	shape.shape = circle
	add_child(shape)
	var sprite := Sprite2D.new()
	sprite.texture = texture
	sprite.scale = sprite_scale
	add_child(sprite)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	velocity.y += fall_gravity * delta
	global_position += velocity * delta
	rotation += spin * delta
	_age += delta
	if lifetime > 0.0 and _age >= lifetime:
		queue_free()
		return
	if global_position.y > 5000.0:
		queue_free()


func _on_body_entered(body: Node) -> void:
	if _impacted:
		return
	if reflected:
		# Devuelta: no toca al jugador; le pega al primer enemigo (o se apaga contra el piso)
		if body.is_in_group("players"):
			return
		if _is_platform_only(body) and velocity.y <= 0.0:
			return
		if body.is_in_group("enemies") and body.has_method("take_damage"):
			body.take_damage(reflect_damage)
		_impact()
		return
	if body == thrower or body.is_in_group("enemies"):
		return
	if _is_platform_only(body) and velocity.y <= 0.0:
		# Sube y toca una plataforma desde abajo: la atraviesa (solo se apoya cayendo desde arriba)
		return
	if body.is_in_group("players") and body.has_method("take_damage"):
		body.take_damage(damage, global_position)
	_impact()


## true si es una plataforma (capa 3) y no piso ni pared (capa 1)
func _is_platform_only(body: Node) -> bool:
	if not "collision_layer" in body:
		return false
	var layer: int = body.collision_layer
	return (layer & PLATFORM_LAYER) != 0 and (layer & 1) == 0


func _impact() -> void:
	_impacted = true
	set_physics_process(false)
	var parent := get_parent()
	var origin := global_position
	for i in fire_count:
		# Cada fuego salta hacia un lado distinto (el del medio, casi recto hacia arriba)
		var dir := i - (fire_count - 1) * 0.5
		if is_zero_approx(dir):
			dir = 0.25 if randf() < 0.5 else -0.25
		var fire := FireHazard.new()
		fire.texture = fire_texture
		fire.hframes = fire_hframes
		fire.sprite_scale = fire_scale
		fire.hit_size = Vector2(28, 42) * fire_scale
		fire.damage = fire_damage
		fire.tick = fire_tick
		fire.duration = fire_duration
		fire.fall_gravity = splash_gravity
		fire.launch_velocity = Vector2(dir * splash_speed * randf_range(0.75, 1.25), -splash_lift * randf_range(0.7, 1.2))
		fire.position = parent.to_local(origin + Vector2(0.0, -8.0))
		# Se agrega recién cuando termina el paso de física (acá todavía se están procesando choques)
		parent.add_child.call_deferred(fire)
	queue_free()
