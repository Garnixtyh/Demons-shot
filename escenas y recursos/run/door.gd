@tool
class_name RoomDoor
extends Area2D
## Puerta de una sala. Ponela en la escena de la sala (puerta.tscn) y movela donde quieras:
## el RunManager la abre o la cierra solo, según si del otro lado hay una sala.
##  - Abierta: sólida como una pared; al tocarla (franja de disparo pegada a ella) el jugador pasa
##    a la sala vecina (en la dirección `side`).
##  - Cerrada: igual de sólida pero no pasa nada (hay sala del otro lado pero está bloqueada).
##  - Sin habitación: no se generó sala de ese lado; se reemplaza por el sprite de la pared.
##
## Al elegir `side` en el inspector, el tamaño y el offset de entrada se ajustan solos:
## arriba/abajo = 1x3 tiles, izquierda/derecha = 2x1 tiles (tile de 64 px).
##
## Al entrar a una sala, el jugador aparece en `entry_offset` de la puerta contraria
## (si cruzó hacia la derecha, aparece en la puerta izquierda de la sala nueva).
## En el editor se ve la zona y, con la puerta seleccionada, el punto de aparición.

## Se emite cuando el jugador toca una puerta abierta
signal player_entered(door: RoomDoor)

enum Side { LEFT, RIGHT, UP, DOWN }
enum State { OPEN, CLOSED, NO_ROOM }

const TILE := 64.0
## Todas las puertas miden 1x3 tiles (ancho x alto). Las de arriba/abajo se rotan 90°.
const SIZE_TILES := Vector2(1, 3)
## Separación (px) entre el borde de la puerta y el punto de aparición del jugador
const ENTRY_MARGIN := 66.0
## Profundidad (px) de la zona que dispara el cambio de sala: una franja pegada a la cara
## interior de la puerta (hacia adentro de la sala). La puerta en sí es SIEMPRE sólida (como una
## pared): el jugador la toca y, al tocar la franja, pasa a la sala vecina.
const TRIGGER_DEPTH := 16.0
## Distancia del origen del jugador al piso (para que aparezca apoyado en el suelo)
const PLAYER_FLOOR_GAP := 41.67

## Hacia dónde lleva esta puerta. Al cambiarla se ajustan la rotación (90° arriba/abajo)
## y `entry_offset`; el sprite y las colisiones giran junto con la puerta.
@export var side: RoomDoor.Side = Side.LEFT:
	set(value):
		side = value
		rotation_degrees = side_rotation(side)
		size = SIZE_TILES * TILE
		_apply_size()
		entry_offset = side_entry_offset(side)
		queue_redraw()
## Tamaño de la zona de la puerta en su propio eje (1x3 tiles, centrada en el nodo)
@export var size: Vector2 = Vector2(64, 192):
	set(value):
		size = value
		_apply_size()
## Dónde aparece el jugador al llegar por esta puerta (relativo a la puerta)
@export var entry_offset: Vector2 = Vector2(98, 54.33):
	set(value):
		entry_offset = value
		queue_redraw()
## Abierta / cerrada / sin habitación. Lo cambia el RunManager.
@export var state: RoomDoor.State = State.OPEN:
	set(value):
		state = value
		_apply_state()
## Compatibilidad con código viejo (`door.open = true/false`): abierta o cerrada.
## Para "sin habitación" usá `door.state = RoomDoor.State.NO_ROOM`.
var open: bool:
	get:
		return state == State.OPEN
	set(value):
		state = State.OPEN if value else State.CLOSED

## "" = puerta común; "treasure" o "shop" si conecta con esa sala. Lo pone el RunManager.
var link: String = "":
	set(value):
		link = value
		_update_sprite()

@export_group("Sprites")
@export var open_texture: Texture2D = preload("res://sprites/tilemaps/puerta_abierta.png")
@export var closed_texture: Texture2D = preload("res://sprites/tilemaps/puerta_cerrada.png")
## Puertas que llevan a la sala del tesoro / la tienda (o que están dentro de ellas)
@export var open_treasure_texture: Texture2D = preload("res://sprites/tilemaps/puerta_abierta-tesoro.png")
@export var closed_treasure_texture: Texture2D = preload("res://sprites/tilemaps/puerta_cerrada-tesoro.png")
@export var open_shop_texture: Texture2D = preload("res://sprites/tilemaps/puerta_abierta-tienda.png")
@export var closed_shop_texture: Texture2D = preload("res://sprites/tilemaps/puerta_cerrada-tienda.png")
## Puerta bloqueada de izquierda/derecha (1x3 tiles) cuando no hay sala de ese lado
@export var blocked_side_texture: Texture2D = preload("res://sprites/tilemaps/puerta_bloqueda_1x3.png")
## Puerta bloqueada de arriba/abajo (4x1 tiles; el sprite está guardado de pie y gira junto con la puerta)
@export var blocked_vertical_texture: Texture2D = preload("res://sprites/tilemaps/puerta_bloqueda_4x1.png")
## Pared de reemplazo si falta alguno de los sprites de arriba
@export var wall_texture: Texture2D = preload("res://sprites/tilemaps/bloque_prision.png")


func _ready() -> void:
	_apply_size()
	_apply_state()
	if Engine.is_editor_hint():
		return
	add_to_group("room_doors")


## Rotación de la puerta: 90° para arriba/abajo, 0° para izquierda/derecha
static func side_rotation(s: RoomDoor.Side) -> float:
	if s == RoomDoor.Side.UP or s == RoomDoor.Side.DOWN:
		return 90.0
	return 0.0


## Offset de aparición del jugador (en el eje local de la puerta, ya rotada) hacia
## adentro de la sala: LEFT/RIGHT hacia los lados, UP/DOWN hacia abajo/arriba en pantalla
static func side_entry_offset(s: RoomDoor.Side) -> Vector2:
	var sz := SIZE_TILES * TILE
	var dist := sz.x * 0.5 + ENTRY_MARGIN
	match s:
		RoomDoor.Side.LEFT: return Vector2(dist, sz.y * 0.5 - PLAYER_FLOOR_GAP)
		RoomDoor.Side.RIGHT: return Vector2(-dist, sz.y * 0.5 - PLAYER_FLOOR_GAP)
		RoomDoor.Side.UP: return Vector2(dist, 0)    # rotada 90°: local +x = abajo en pantalla
	return Vector2(-dist, 0)                          # DOWN: local -x = arriba en pantalla


## Dirección en la grilla (LEFT = (-1,0), RIGHT = (1,0), UP = (0,-1), DOWN = (0,1))
func direction() -> Vector2i:
	match side:
		Side.LEFT: return Vector2i.LEFT
		Side.RIGHT: return Vector2i.RIGHT
		Side.UP: return Vector2i.UP
	return Vector2i.DOWN


## Zona (en el eje local de la puerta) que dispara el cambio de sala: franja de TRIGGER_DEPTH px
## pegada a la cara interior de la puerta, de su mismo largo
func trigger_rect() -> Rect2:
	var half := size.x * 0.5
	# Hacia adentro de la sala: +x en izquierda/arriba, -x en derecha/abajo (ver side_entry_offset)
	if side == Side.LEFT or side == Side.UP:
		return Rect2(Vector2(half, -size.y * 0.5), Vector2(TRIGGER_DEPTH, size.y))
	return Rect2(Vector2(-half - TRIGGER_DEPTH, -size.y * 0.5), Vector2(TRIGGER_DEPTH, size.y))


## true si el jugador puede cruzar
func is_open() -> bool:
	return state == State.OPEN


## Posición global donde aparece el jugador al llegar por esta puerta
func entry_position() -> Vector2:
	return to_global(entry_offset)


## La puerta abierta es sólida: el jugador pasa al tocar la franja pegada a ella. Se consulta cada
## frame de física (y no solo al entrar) para que también funcione si la puerta se abre con el
## jugador ya apoyado contra ella.
func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or state != State.OPEN:
		return
	for body in get_overlapping_bodies():
		if body.is_in_group("players"):
			player_entered.emit(self)
			return


func _apply_size() -> void:
	var zone := get_node_or_null("Zona") as CollisionShape2D
	var seal := get_node_or_null("Cierre/Forma") as CollisionShape2D
	for col in [zone, seal]:
		if col != null and col.shape is RectangleShape2D:
			(col.shape as RectangleShape2D).size = size
	if seal != null:
		seal.position = Vector2.ZERO
	if zone != null and zone.shape is RectangleShape2D:
		zone.position = trigger_rect().get_center()
		(zone.shape as RectangleShape2D).size = trigger_rect().size
	_update_sprite()
	queue_redraw()


func _apply_state() -> void:
	var seal := get_node_or_null("Cierre/Forma") as CollisionShape2D
	if seal != null:
		# Sólida en cualquier estado (abierta también): no se puede cruzar sin tocar la franja de arriba
		seal.set_deferred("disabled", false)
	_update_sprite()
	queue_redraw()


## Cambia el sprite según el estado y lo ajusta al tamaño de la puerta
func _update_sprite() -> void:
	var sprite := get_node_or_null("Sprite") as Sprite2D
	if sprite == null:
		return
	sprite.centered = true
	sprite.position = Vector2.ZERO
	if state == State.NO_ROOM:
		var blocked := blocked_vertical_texture if (side == Side.UP or side == Side.DOWN) else blocked_side_texture
		if blocked != null:
			# Sprite de puerta bloqueada a su tamaño original (sin estirar)
			sprite.texture = blocked
			sprite.region_enabled = false
			sprite.scale = Vector2.ONE
			return
		# La pared se repite tile a tile (64x64) para cubrir todo el hueco
		sprite.texture = wall_texture
		sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		sprite.region_enabled = true
		sprite.region_rect = Rect2(Vector2.ZERO, size)
		sprite.scale = Vector2.ONE
		return
	var tex := _texture_for_state()
	sprite.texture = tex
	sprite.region_enabled = false
	if tex != null:
		sprite.scale = size / tex.get_size()


## Sprite de puerta abierta/cerrada según a qué sala conecta
func _texture_for_state() -> Texture2D:
	var is_open := state == State.OPEN
	match link:
		"treasure":
			return open_treasure_texture if is_open else closed_treasure_texture
		"shop":
			return open_shop_texture if is_open else closed_shop_texture
	return open_texture if is_open else closed_texture


## Tipo de enlace de una puerta: el de la sala del tesoro o tienda que toque (la propia o la vecina)
static func link_for(room_kind: String, other_kind: String) -> String:
	for k in [room_kind, other_kind]:
		if k == "treasure" or k == "shop":
			return k
	return ""


func _draw() -> void:
	if Engine.is_editor_hint():
		var rect := Rect2(-size * 0.5, size)
		draw_rect(rect, Color(0.95, 0.8, 0.3, 0.8), false, 2.0)
		# Zona que dispara el cambio de sala (franja fina en las puertas de los lados)
		draw_rect(trigger_rect(), Color(1.0, 0.3, 0.3, 0.35), true)
		# Punto de aparición del jugador
		draw_line(Vector2.ZERO, entry_offset, Color(0.3, 1, 0.5, 0.7), 2.0)
		draw_circle(entry_offset, 10.0, Color(0.3, 1, 0.5, 0.9))
