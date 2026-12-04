class_name EnemyBase
extends CharacterBody2D
## Base de los enemigos del modo un jugador (pollito, murciélago, cangrejo, velador...).
##
## Ya trae lo común:
##  - Recibir daño (las balas llaman take_damage): destello blanco y barra de vida.
##  - Cada golpe alarga el combo del jugador (register_hit) y cada muerte suma un kill (register_kill).
##  - Daño por contacto opcional (nodo Area2D "Contacto" + contact_damage > 0).
##  - Atraviesa al jugador (no se empujan): solo el daño/retroceso lo afecta.
##  - Reproduce animaciones del AnimationPlayer del enemigo (_play / _play_loop).
##
## Estructura esperada de la escena: CharacterBody2D (este script) con un nodo "Visual" (Node2D con
## los sprites; se voltea según hacia dónde mira), un AnimationPlayer en cualquier lado, un
## CollisionShape2D para el cuerpo y, si hace daño por contacto, un Area2D "Contacto".
## Para hacer un enemigo nuevo: extender esta clase y sobreescribir _ai().

const BleedEffect := preload("res://escenas y recursos/weapon/bleed_effect.gd")
## Shader de líquido de la barra de vida (el mismo estilo que los corazones del HUD)
const BAR_SHADER := preload("res://escenas y recursos/hud/bar_liquid.gdshader")

signal died(enemy: EnemyBase)

@export var max_health: float = 40.0
@export var gravity: float = 1800.0
@export_group("Subir a plataformas")
## Si salta para subirse a las plataformas cuando el jugador está más arriba (solo enemigos terrestres)
@export var can_climb: bool = true
## Velocidad del salto hacia arriba (negativa = sube). La altura que alcanza es v² / (2 × gravedad)
@export var jump_velocity: float = -900.0
## Cuánto más alto (px) tiene que estar el jugador para que intente subir
@export var climb_min_height: float = 80.0
## Más alto que esto (px) no lo intenta: el salto no llega
@export var climb_max_height: float = 220.0
## Solo sube si el jugador está a menos de esta distancia horizontal (px)
@export var climb_range: float = 450.0
## Qué tan alineado tiene que estar horizontalmente con el jugador para saltar (px)
@export var climb_align: float = 40.0
## Velocidad a la que camina para acomodarse debajo del jugador
@export var climb_walk_speed: float = 140.0
## Espera (s) entre un salto y el siguiente
@export var jump_cooldown: float = 1.0
@export_group("Daño por contacto")
## Daño al tocar al jugador (0 = no daña por contacto)
@export var contact_damage: float = 0.0
## Segundos entre un daño por contacto y el siguiente
@export var contact_cooldown: float = 0.8
## Multiplicador del retroceso que le da al jugador
@export var knockback_scale: float = 1.0
@export_group("Aspecto")
## El sprite original mira a la derecha (false = mira a la izquierda)
@export var faces_right: bool = true
@export var show_health_bar: bool = true
@export var health_bar_size: Vector2 = Vector2(70, 7)
## Posición de la barra de vida (relativa a los pies del enemigo)
@export var health_bar_offset: Vector2 = Vector2(0, -150)
@export var health_bar_color: Color = Color("ffbf00")
@export var health_bar_surface_color: Color = Color("a346a0ff")
## Cuánto ondula el borde del líquido (px)
@export var health_bar_wave: float = 2
@export_group("")

var health: float = 0.0
## true mientras recibe daño que NO alarga el combo (carta The Death): ni el golpe ni el kill suman tiempo
var combo_silent: bool = false
var dead: bool = false
## Hacia dónde mira: 1 = derecha, -1 = izquierda
var facing: float = 1.0
## false para enemigos voladores
var uses_gravity: bool = true

var _visual: Node2D
var _anim: AnimationPlayer
var _contact_area: Area2D
var _bar_rect: ColorRect
var _bar_material: ShaderMaterial
## Modificador "Pelea con cuchillos": lo que golpea te hace sangrar
var knife_bleed: bool = false
var _contact_timer: float = 0.0
var _ignored: Dictionary = {}
var _jump_timer: float = 0.0
## Aturdimiento (parry del jugador): no actúa ni hace daño por contacto mientras dura
var _stun_timer: float = 0.0
const STUN_TINT := Color(1.0, 0.749, 0.0, 1.0)

## Capa de las plataformas (capa 3 = valor 4): se suma a lo que colisiona para poder pararse encima
const PLATFORM_LAYER := 4


func _ready() -> void:
	# "targets": Panchu y otras cosas lo persiguen
	add_to_group("targets")
	add_to_group("enemies")
	health = max_health
	# Los que caminan (con gravedad) pueden pararse sobre las plataformas aunque no salten (can_climb solo controla el salto)
	if uses_gravity:
		collision_mask |= PLATFORM_LAYER
	_visual = get_node_or_null("Visual") as Node2D
	_anim = find_child("AnimationPlayer", true, false) as AnimationPlayer
	_contact_area = get_node_or_null("Contacto") as Area2D
	_setup_health_bar()


func _physics_process(delta: float) -> void:
	if dead:
		return
	_contact_timer = maxf(_contact_timer - delta, 0.0)
	var player := _find_player()
	if player != null:
		_ignore_player(player)
	if uses_gravity:
		velocity.y = minf(velocity.y + gravity * delta, 1200.0)
	_jump_timer = maxf(_jump_timer - delta, 0.0)
	if _stun_timer > 0.0:
		_update_stun(delta)
		move_and_slide()
		return
	_ai(delta, player)
	_climb_assist(player)
	move_and_slide()
	if player != null:
		_check_contact()


## Aturde al enemigo `duration` segundos y lo empuja con `knockback` (px/s). Lo usa el parry.
## Aturdido no actúa (no ejecuta _ai) ni daña por contacto; se tiñe de amarillo.
func apply_stun(duration: float, knockback: Vector2 = Vector2.ZERO) -> void:
	if dead:
		return
	var first := _stun_timer <= 0.0
	_stun_timer = maxf(_stun_timer, duration)
	velocity = knockback if uses_gravity else Vector2(knockback.x, 0.0)
	if first:
		_on_stunned()


## Se llama al empezar el aturdimiento (para cancelar ataques en curso)
func _on_stunned() -> void:
	pass


func _update_stun(delta: float) -> void:
	_stun_timer -= delta
	velocity.x = move_toward(velocity.x, 0.0, 1400.0 * delta)
	if not uses_gravity:
		velocity.y = move_toward(velocity.y, 0.0, 1400.0 * delta)
	if _visual != null:
		_visual.modulate = STUN_TINT if _stun_timer > 0.0 else Color.WHITE


## Lógica del enemigo (la escribe cada enemigo). Solo cambia `velocity`: el movimiento lo aplica la base.
func _ai(_delta: float, _player: Node2D) -> void:
	pass


## true si ahora mismo puede acomodarse y saltar hacia una plataforma (el cangrejo no lo hace
## mientras embiste, el velador no mientras lanza la vela)
func _can_climb_now() -> bool:
	return true


## Si el jugador está más arriba (en una plataforma a su alcance), camina hasta quedar debajo de él
## y salta; en el aire sigue hacia él para aterrizar arriba. Pisa el movimiento horizontal de _ai
## solo mientras sube.
func _climb_assist(player: Node2D) -> void:
	if not can_climb or not uses_gravity or player == null or not _can_climb_now():
		return
	var up := global_position.y - player.global_position.y  # > 0 = el jugador está más alto
	var dx := player.global_position.x - global_position.x
	if up < climb_min_height or up > climb_max_height or absf(dx) > climb_range:
		return
	if not is_on_floor():
		# Ya está saltando: sigue hacia el jugador para caer arriba de la plataforma
		velocity.x = signf(dx) * climb_walk_speed
		return
	face(dx)
	if absf(dx) > climb_align:
		velocity.x = signf(dx) * climb_walk_speed
	elif _jump_timer <= 0.0:
		velocity.y = jump_velocity
		velocity.x = signf(dx) * climb_walk_speed
		_jump_timer = jump_cooldown


## true si ahora mismo puede dañar por contacto (el cangrejo solo daña al embestir)
func _can_hurt_on_contact() -> bool:
	return true


## Se llama después de dañar al jugador por contacto
func _on_contact_hit(_player: Node) -> void:
	pass


## Se llama cuando recibe un golpe sin morir
func _on_hurt() -> void:
	pass


## Se llama al morir (antes de desaparecer)
func _on_died() -> void:
	pass


# ---------------------------------------------------------------- Daño

func take_damage(amount: float) -> void:
	if dead:
		return
	DamageNumber.spawn(self, amount, health_bar_offset + Vector2(0.0, 10.0))
	health -= amount
	_update_health_bar()
	_flash()
	# Cada golpe alarga el combo del jugador
	get_tree().call_group("players", "register_hit", self)
	if health <= 0.0:
		_die()
		return
	_on_hurt()


func _die() -> void:
	dead = true
	velocity = Vector2.ZERO
	_update_health_bar()
	died.emit(self)
	# Suma un kill al combo del jugador
	get_tree().call_group("players", "register_kill", self)
	for child in get_children():
		if child is CollisionShape2D:
			child.set_deferred("disabled", true)
	if _contact_area != null:
		_contact_area.set_deferred("monitoring", false)
	_on_died()
	var target: CanvasItem = _visual if _visual != null else self
	var tween := create_tween().set_parallel(true)
	tween.tween_property(target, "modulate:a", 0.0, 0.35)
	tween.tween_property(target, "scale", target.scale * 0.8, 0.35)
	await tween.finished
	queue_free()


## Daña al jugador (con retroceso desde la posición del enemigo)
func hurt_player(player: Node, amount: float, knockback_mult: float = 1.0) -> void:
	if player.has_method("take_damage"):
		player.take_damage(amount, global_position, knockback_mult, self)


## Sangrado (carta Justice): daño cada `interval` s durante `duration` s, con tinte rojo.
func apply_bleed(damage: float, duration: float, interval: float) -> void:
	if dead:
		return
	var effect := get_node_or_null("BleedEffect")
	if effect == null:
		effect = BleedEffect.new()
		effect.name = "BleedEffect"
		effect.refresh(damage, duration, interval)
		add_child(effect)
	else:
		effect.refresh(damage, duration, interval)


func _check_contact() -> void:
	if _contact_area == null or contact_damage <= 0.0 or _contact_timer > 0.0 or not _can_hurt_on_contact():
		return
	for body in _contact_area.get_overlapping_bodies():
		if body.is_in_group("players"):
			hurt_player(body, contact_damage, knockback_scale)
			_contact_timer = contact_cooldown
			_on_contact_hit(body)
			break


func _flash() -> void:
	if _visual == null:
		return
	_visual.modulate = Color(2, 2, 2)
	await get_tree().create_timer(0.06).timeout
	if is_instance_valid(self) and not dead:
		_visual.modulate = Color.WHITE


# ---------------------------------------------------------------- Utilidades

## Mira hacia `dir` (<0 izquierda, >0 derecha): voltea el nodo Visual
func face(dir: float) -> void:
	if is_zero_approx(dir):
		return
	facing = signf(dir)
	if _visual != null:
		var sign_x := facing if faces_right else -facing
		_visual.scale.x = absf(_visual.scale.x) * sign_x


## Reproduce una animación del AnimationPlayer (si existe). `speed` = velocidad de reproducción.
func _play(anim_name: StringName, speed: float = 1.0) -> void:
	if _anim == null or not _anim.has_animation(anim_name):
		return
	_anim.speed_scale = speed
	if _anim.current_animation != anim_name or not _anim.is_playing():
		_anim.play(anim_name)


## Igual que _play pero fuerza que la animación se repita
func _play_loop(anim_name: StringName, speed: float = 1.0) -> void:
	if _anim != null and _anim.has_animation(anim_name):
		var animation := _anim.get_animation(anim_name)
		if animation.loop_mode == Animation.LOOP_NONE:
			animation.loop_mode = Animation.LOOP_LINEAR
	_play(anim_name, speed)


func _pause_anim() -> void:
	if _anim != null:
		_anim.pause()


## Jugador vivo más cercano (modo un jugador: el único)
func _find_player() -> Node2D:
	var player := get_tree().get_first_node_in_group("players") as Node2D
	if player == null or ("is_dead" in player and player.is_dead):
		return null
	return player


## El enemigo y el jugador se atraviesan (no se empujan ni se traban)
func _ignore_player(player: Node2D) -> void:
	if not _ignored.has(player):
		_ignored[player] = true
		add_collision_exception_with(player)


## Barra de vida con el líquido del HUD de corazones. Es un ColorRect hijo con shader
## (bar_liquid.gdshader); solo se ve cuando el enemigo está herido y vivo.
func _setup_health_bar() -> void:
	if not show_health_bar:
		return
	_bar_rect = ColorRect.new()
	_bar_rect.name = "BarraVida"
	_bar_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar_rect.size = health_bar_size
	_bar_rect.position = health_bar_offset - Vector2(health_bar_size.x * 0.5, 0.0)
	_bar_material = ShaderMaterial.new()
	_bar_material.shader = BAR_SHADER
	_bar_material.set_shader_parameter("bar_size", health_bar_size)
	_bar_material.set_shader_parameter("liquid_color", health_bar_color)
	_bar_material.set_shader_parameter("surface_color", health_bar_surface_color)
	_bar_material.set_shader_parameter("wave_amp", health_bar_wave)
	_bar_rect.material = _bar_material
	add_child(_bar_rect)
	_update_health_bar()


func _update_health_bar() -> void:
	if _bar_rect == null:
		return
	_bar_rect.visible = not dead and health < max_health
	_bar_material.set_shader_parameter("fill", clampf(health / max_health, 0.0, 1.0))
