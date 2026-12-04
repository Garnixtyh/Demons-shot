class_name AnimationManager
extends AnimationPlayer
## TEMPLATE del manejador de animaciones del jugador.
##
## - Elige la animación según el estado del jugador: idle, walk, jump o fall.
## - Da vuelta TODO el personaje (nodo Visuals) según hacia dónde mira.
## - Si falta alguna animación, crea una de reemplazo (placeholder) que anima
##   el nodo Body con estiramientos, rebote e inclinación.
##
## Para usar tus propios sprites:
##   1. Reemplazá el contenido de Visuals/Body por tu AnimatedSprite2D o Sprite2D.
##   2. Creá en este AnimationPlayer animaciones con los mismos nombres
##      ("idle", "walk", "jump", "fall"). Las que ya existan NO se pisan.
##   3. El resto (elegir animación y dar vuelta al personaje) sigue funcionando igual.
##
## Estructura esperada (hijos del jugador):
##   Player (CharacterBody2D)
##   ├─ Visuals (Node2D)      <- se da vuelta con scale.x = 1 / -1
##   │   └─ Body (Node2D)     <- lo animan los placeholders
##   └─ AnimationPlayer       <- este script

const IDLE := &"idle"
const WALK := &"walk"
const JUMP := &"jump"
const FALL := &"fall"
## Golpe melee (clic derecho). Si no existe esta animación, solo se ve el tajo blanco.
const MELEE := &"melee"

## Nodo que se da vuelta (ruta relativa a este nodo)
@export var visuals_path: NodePath = ^"../Visuals"
## Nombre del nodo hijo de Visuals que animan los placeholders
@export var body_name: String = "Body"
## true = mira hacia donde apunta el mouse (como el arma va dentro de Visuals,
## es lo que se ve bien); false = mira hacia donde camina
@export var face_aim_direction: bool = true
## Velocidad horizontal mínima para considerar que está caminando
@export var walk_threshold: float = 20.0
## Diferencia mínima para cambiar de lado (evita girar por movimientos mínimos)
@export var facing_deadzone: float = 5.0

## 1 = derecha, -1 = izquierda
var facing: int = 1

var _player: CharacterBody2D
var _visuals: Node2D
var _body: Node2D
## Pose original de Body (para devolverlo a su lugar al terminar el golpe melee)
var _body_rest: Vector2
var _was_melee: bool = false
## Pose original de cada pieza que anima el golpe: { nodo: { propiedad: valor } }
var _melee_rest: Dictionary = {}


func _ready() -> void:
	_player = get_parent() as CharacterBody2D
	_visuals = get_node(visuals_path) as Node2D
	_body = _visuals.get_node(NodePath(body_name)) as Node2D
	_body_rest = _body.position
	playback_default_blend_time = 0.08
	# Corre antes que el arma, así ella apunta con el personaje ya dado vuelta
	process_priority = -10
	_create_missing_animations()
	play(IDLE)




func _process(_delta: float) -> void:
	if _player.is_dead:
		return
	# En red, hacia dónde mira un jugador remoto llega replicado (Visuals:scale):
	# no se calcula con TU mouse
	if _player.is_multiplayer_authority():
		_update_facing()
	_update_animation()


func _update_facing() -> void:
	var direction: float
	if _is_transition_walk() and not is_zero_approx(_player.transition_dir):
		# Transición de sala: mira hacia donde lo llevan
		direction = _player.transition_dir
	elif face_aim_direction:
		direction = _player.get_aim_target().x - _player.global_position.x
	else:
		direction = _player.velocity.x
	if absf(direction) > facing_deadzone:
		facing = 1 if direction > 0.0 else -1
	# Se da vuelta todo el personaje de una vez
	_visuals.scale.x = facing


## Un jugador remoto no se mueve con física en esta PC, así que is_on_floor() no sirve:
## se usa el valor que replica su dueño.
func _is_grounded() -> bool:
	if _player.is_multiplayer_authority():
		return _player.is_on_floor()
	if "net_on_floor" in _player:
		return _player.net_on_floor
	return _player.is_on_floor()


## true mientras hace el golpe melee y existe la animación "melee"
func _is_melee_active() -> bool:
	return "melee_active" in _player and _player.melee_active and has_animation(MELEE)


## true mientras una transición de sala lo mueve solo (sin control, pero "caminando")
func _is_transition_walk() -> bool:
	return "transition_walk" in _player and _player.transition_walk


func _update_animation() -> void:
	# Golpe melee: se reproduce "melee" (si existe) hasta que termina
	if _is_melee_active():
		if not _was_melee:
			_was_melee = true
			# Dura lo mismo que el golpe (melee_duration), aunque la animación mida otra cosa
			var speed := get_animation(MELEE).length / maxf(float(_player.get("melee_duration")), 0.05)
			play(MELEE, 0.02, speed)
		return
	if _was_melee:
		_was_melee = false
		_reset_body()

	var next: StringName
	if _is_transition_walk():
		next = WALK
	elif not _is_grounded():
		next = JUMP if _player.velocity.y < 0.0 else FALL
	elif absf(_player.velocity.x) > walk_threshold:
		next = WALK
	else:
		next = IDLE

	if next != StringName(current_animation):
		play(next)

	# La caminata se acelera o frena según la velocidad real
	


# ---------------------------------------------------------------------------
# Animaciones de reemplazo (solo se crean si no existen)
# ---------------------------------------------------------------------------

func _create_missing_animations() -> void:
	var rest := _body.position
	var body_path := str(get_node(root_node).get_path_to(_body))
	var library := _get_default_library()

	if not library.has_animation(MELEE):
		var melee := _make_melee_animation()
		if melee != null:
			library.add_animation(MELEE, melee)

	if not library.has_animation(IDLE):
		library.add_animation(IDLE, _make_animation(1.2, true, body_path, {
			"scale": [[0.0, Vector2(1, 1)], [0.6, Vector2(1.02, 1.05)], [1.2, Vector2(1, 1)]],
			"rotation": [[0.0, 0.0], [1.2, 0.0]],
			"position": [[0.0, rest], [1.2, rest]],
		}))

	if not library.has_animation(WALK):
		var bob := rest + Vector2(0, -4)
		library.add_animation(WALK, _make_animation(0.5, true, body_path, {
			"scale": [
				[0.0, Vector2(1, 1)], [0.125, Vector2(0.96, 1.04)], [0.25, Vector2(1, 1)],
				[0.375, Vector2(0.96, 1.04)], [0.5, Vector2(1, 1)],
			],
			"rotation": [[0.0, 0.08], [0.25, -0.08], [0.5, 0.08]],
			"position": [
				[0.0, rest], [0.125, bob], [0.25, rest], [0.375, bob], [0.5, rest],
			],
		}))

	if not library.has_animation(JUMP):
		library.add_animation(JUMP, _make_animation(0.2, false, body_path, {
			"scale": [[0.0, Vector2(1, 1)], [0.1, Vector2(0.85, 1.2)], [0.2, Vector2(0.85, 1.2)]],
			"rotation": [[0.0, 0.0], [0.2, 0.0]],
			"position": [[0.0, rest], [0.2, rest]],
		}))

	if not library.has_animation(FALL):
		library.add_animation(FALL, _make_animation(0.3, false, body_path, {
			"scale": [[0.0, Vector2(0.85, 1.2)], [0.15, Vector2(1.08, 0.94)], [0.3, Vector2(1.08, 0.94)]],
			"rotation": [[0.0, 0.0], [0.3, 0.05]],
			"position": [[0.0, rest], [0.3, rest]],
		}))


## Animación de golpe melee de reemplazo, pieza por pieza (como el resto del personaje): se carga hacia
## atrás, se lanza hacia adelante y vuelve. Si en tu librería ya existe una "melee", esta NO se crea.
## Cada fila: [nombre del nodo, propiedad, [[fracción del golpe, cuánto se aparta de su pose normal], ...]].
## Fracciones: 0 = empieza, 0.27 = carga, 0.45-0.67 = zona que daña, 1 = vuelve a la pose normal.
## Los valores de posición están en unidades del esqueleto (≈ 0,25 px cada una).
func _make_melee_animation() -> Animation:
	var pieces := [
		["cuerpo", "rotation", [[0.0, 0.0], [0.27, -0.1], [0.45, 0.14], [0.67, 0.1], [1.0, 0.0]]],
		["Braso2", "rotation", [[0.0, 0.0], [0.27, 0.7], [0.45, -0.8], [0.67, -0.6], [1.0, 0.0]]],
		["Braso2", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(-14, 6)], [0.45, Vector2(34, 4)], [0.67, Vector2(26, 4)], [1.0, Vector2.ZERO]]],
		["Braso1", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(-10, -6)], [0.45, Vector2(14, 6)], [0.67, Vector2(8, 4)], [1.0, Vector2.ZERO]]],
		["Mano1", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(-14, -10)], [0.45, Vector2(26, 8)], [0.67, Vector2(18, 6)], [1.0, Vector2.ZERO]]],
		["Cuerpo", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(-8, 0)], [0.45, Vector2(18, 2)], [0.67, Vector2(12, 0)], [1.0, Vector2.ZERO]]],
		["Poncho1", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(-8, 0)], [0.45, Vector2(18, 2)], [0.67, Vector2(12, 0)], [1.0, Vector2.ZERO]]],
		["Cuerda", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(-8, 0)], [0.45, Vector2(18, 2)], [0.67, Vector2(12, 0)], [1.0, Vector2.ZERO]]],
		["Cabeza1", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(-14, 2)], [0.45, Vector2(26, 6)], [0.67, Vector2(18, 4)], [1.0, Vector2.ZERO]]],
		["Cara1", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(-14, 2)], [0.45, Vector2(26, 6)], [0.67, Vector2(18, 4)], [1.0, Vector2.ZERO]]],
		["Sombrero", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(-16, 2)], [0.45, Vector2(30, 6)], [0.67, Vector2(20, 4)], [1.0, Vector2.ZERO]]],
		["Pierna2", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(-6, 0)], [0.45, Vector2(14, 0)], [0.67, Vector2(10, 0)], [1.0, Vector2.ZERO]]],
		["Pierna1", "position", [[0.0, Vector2.ZERO], [0.27, Vector2(6, 0)], [0.45, Vector2(-10, 0)], [0.67, Vector2(-6, 0)], [1.0, Vector2.ZERO]]],
	]
	var length := maxf(float(_player.get("melee_duration")), 0.1)
	var animation := Animation.new()
	animation.length = length
	animation.loop_mode = Animation.LOOP_NONE
	var root := get_node(root_node)
	for piece in pieces:
		var node := _visuals.find_child(piece[0], true, false)
		if node == null:
			continue
		var property: String = piece[1]
		var rest: Variant = node.get(property)
		if not _melee_rest.has(node):
			_melee_rest[node] = {}
		_melee_rest[node][property] = rest
		var track := animation.add_track(Animation.TYPE_VALUE)
		animation.track_set_path(track, NodePath("%s:%s" % [root.get_path_to(node), property]))
		for key in piece[2]:
			animation.track_insert_key(track, key[0] * length, rest + key[1])
	if animation.get_track_count() == 0:
		return null
	return animation


## Devuelve Body a su pose normal (el golpe melee lo puede estirar o girar).
func _reset_body() -> void:
	# Las piezas que movió el golpe vuelven a su lugar (por si se cortó a la mitad)
	for node in _melee_rest:
		if is_instance_valid(node):
			for property in _melee_rest[node]:
				node.set(property, _melee_rest[node][property])
	_body.rotation = 0.0
	_body.scale = Vector2.ONE
	_body.position = _body_rest


## tracks: { "propiedad": [[tiempo, valor], ...] }
func _make_animation(length: float, loop: bool, body_path: String, tracks: Dictionary) -> Animation:
	var animation := Animation.new()
	animation.length = length
	animation.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for property in tracks:
		var track := animation.add_track(Animation.TYPE_VALUE)
		animation.track_set_path(track, NodePath("%s:%s" % [body_path, property]))
		for key in tracks[property]:
			animation.track_insert_key(track, key[0], key[1])
	return animation


func _get_default_library() -> AnimationLibrary:
	if has_animation_library(&""):
		return get_animation_library(&"")
	var library := AnimationLibrary.new()
	add_animation_library(&"", library)
	return library
