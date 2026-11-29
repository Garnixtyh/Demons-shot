@tool
class_name RoomDoor
extends Area2D
## Puerta de una sala. Ponela en la escena de la sala (puerta.tscn) y movela donde quieras:
## el RunManager la abre o la cierra solo, según si del otro lado hay una sala.
##  - Abierta: al tocarla el jugador pasa a la sala vecina (en la dirección `side`).
##  - Cerrada: puerta cerrada y sólida (hay sala del otro lado pero está bloqueada).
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
## Distancia del origen del jugador al piso (para que aparezca apoyado en el suelo)
const PLAYER_FLOOR_GAP := 41.67

## Hacia dónde lleva esta puerta. Al cambiarla se ajustan la rotación (90° arriba/abajo)
## y `entry_offset`; el sprite y las colisiones giran junto con la puerta.
@export var side: RoomDoor.Side = Side.LEFT:
	set(value):
		side = value
		rotation_degrees = side_rotation(side)
		size = SIZE_TILES * TILE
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

## Píxeles extra que la colisión sólida (cerrada / sin habitación) sobresale del sprite
## en cada eje (total, repartido a ambos lados). 0 = exactamente del tamaño del sprite.
@export var seal_margin: Vector2 = Vector2.ZERO:
	set(value):
		seal_margin = value
		_apply_size()

@export_group("Sprites")
@export var open_texture: Texture2D = preload("res://sprites/tilemaps/puerta_abierta.png")
@export var closed_texture: Texture2D = preload("res://sprites/tilemaps/puerta_cerrada.png")
## Pared que reemplaza la puerta cuando no hay sala de ese lado
@export var wall_texture: Texture2D = preload("res://sprites/tilemaps/bloque_prision.png")


func _ready() -> void:
	_apply_size()
	_apply_state()
	if Engine.is_editor_hint():
		return
	add_to_group("room_doors")
	body_entered.connect(_on_body_entered)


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


## true si el jugador puede cruzar
func is_open() -> bool:
	return state == State.OPEN


## Posición global donde aparece el jugador al llegar por esta puerta
func entry_position() -> Vector2:
	return to_global(entry_offset)


func _on_body_entered(body: Node) -> void:
	if state == State.OPEN and body.is_in_group("players"):
		player_entered.emit(self)


func _apply_size() -> void:
	var zone := get_node_or_null("Zona") as CollisionShape2D
	if zone != null and zone.shape is RectangleShape2D:
		(zone.shape as RectangleShape2D).size = size
	_update_sprite()
	_apply_seal_size()
	queue_redraw()


func _apply_state() -> void:
	var seal := get_node_or_null("Cierre/Forma") as CollisionShape2D
	if seal != null:
		seal.set_deferred("disabled", state == State.OPEN)
	_update_sprite()
	_apply_seal_size()
	queue_redraw()


## La colisión sólida mide lo mismo que el sprite que se ve (más `seal_margin`)
func _apply_seal_size() -> void:
	var seal := get_node_or_null("Cierre/Forma") as CollisionShape2D
	if seal != null and seal.shape is RectangleShape2D:
		(seal.shape as RectangleShape2D).size = _sprite_size() + seal_margin
		seal.position = Vector2.ZERO


## Tamaño en pantalla del sprite actual (en el eje de la puerta, antes de rotarla)
func _sprite_size() -> Vector2:
	var sprite := get_node_or_null("Sprite") as Sprite2D
	if sprite == null or sprite.texture == null:
		return size
	if sprite.region_enabled:
		return sprite.region_rect.size * sprite.scale
	return sprite.texture.get_size() * sprite.scale


## Cambia el sprite según el estado y lo ajusta al tamaño de la puerta
func _update_sprite() -> void:
	var sprite := get_node_or_null("Sprite") as Sprite2D
	if sprite == null:
		return
	sprite.centered = true
	sprite.position = Vector2.ZERO
	if state == State.NO_ROOM:
		# La pared se repite tile a tile (64x64) para cubrir todo el hueco
		sprite.texture = wall_texture
		sprite.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		sprite.region_enabled = true
		sprite.region_rect = Rect2(Vector2.ZERO, size)
		sprite.scale = Vector2.ONE
		return
	var tex := open_texture if state == State.OPEN else closed_texture
	sprite.texture = tex
	sprite.region_enabled = false
	if tex != null:
		sprite.scale = size / tex.get_size()


func _draw() -> void:
	if Engine.is_editor_hint():
		var rect := Rect2(-size * 0.5, size)
		draw_rect(rect, Color(0.95, 0.8, 0.3, 0.8), false, 2.0)
		# Punto de aparición del jugador
		draw_line(Vector2.ZERO, entry_offset, Color(0.3, 1, 0.5, 0.7), 2.0)
		draw_circle(entry_offset, 10.0, Color(0.3, 1, 0.5, 0.9))
