extends Node
## MOLDE de habilidad especial (tecla E).
##
## Cada personaje tiene su propia habilidad: se crea un script nuevo que
## EXTIENDE este y sobrescribe _activate(). Ejemplo:
##
##   extends "ability.gd"
##
##   func _init() -> void:
##       ability_name = "Mi habilidad"
##       cooldown = 8.0
##
##   func _activate() -> void:
##       # lo que haga la habilidad (usá `player` para acceder al jugador)
##
## Después se asigna a cada personaje en el Inspector del jugador:
## grupo "Habilidad especial" > ability_script_path.
##
## HABILIDADES CON USOS Y CARGA (opcional): poniendo `max_uses` > 0 en _init(), la habilidad
## tiene esa cantidad de usos, con `cooldown` segundos de espera entre uno y otro. Al gastarlos todos
## hay que cargarla haciendo daño con el disparo básico (carga = daño × stats.charge_ratio);
## al juntar `charge_required` vuelven todos los usos.
## Con `max_uses` = 0 funciona como siempre (solo cooldown).
##
## Este script se encarga del cooldown, de los usos y la carga, de las señales y del texto en pantalla.

signal activated
signal cooldown_started(duration: float)
signal ready_again
## Se completó la carga y volvieron todos los usos
signal charge_completed

@export var ability_name: String = "Habilidad"
## Segundos de espera entre usos
@export var cooldown: float = 5.0
## Usos antes de tener que cargarla (0 = no usa usos ni carga, solo cooldown)
@export var max_uses: int = 0
## Carga necesaria para recuperar los usos (con charge_ratio = 1 es el daño que hay que hacer)
@export var charge_required: float = 100.0
## Icono que se ve en el HUD de habilidades (vacío = el icono de Godot de placeholder)
@export var icon: Texture2D
## Muestra el texto viejo de nombre y cooldown abajo en pantalla (el HUD de iconos ya lo reemplaza)
@export var show_hud: bool = false

## El jugador dueño de la habilidad (el nodo padre)
var player: Node2D
## Usos que quedan (solo si max_uses > 0)
var uses_left: int = 0
## Carga juntada (solo sube cuando no quedan usos)
var charge: float = 0.0

var _cooldown_left: float = 0.0
var _hud_label: Label


func _ready() -> void:
	player = get_parent() as Node2D
	uses_left = max_uses
	if show_hud:
		_create_hud()


func _process(delta: float) -> void:
	if _cooldown_left > 0.0:
		_cooldown_left = maxf(_cooldown_left - delta, 0.0)
		if _cooldown_left == 0.0 and has_uses():
			ready_again.emit()
	_update_hud()


## La llama el jugador al apretar E. Devuelve true si se usó.
func try_activate() -> bool:
	if not can_activate():
		return false
	_activate()
	if is_charge_based():
		uses_left -= 1
		if uses_left <= 0:
			charge = 0.0
	_cooldown_left = cooldown
	activated.emit()
	cooldown_started.emit(cooldown)
	return true


func can_activate() -> bool:
	return _cooldown_left <= 0.0 and has_uses() and not player.is_dead and not player.net_frozen


## true si funciona con usos y carga
func is_charge_based() -> bool:
	return max_uses > 0


## false solo si es de usos y carga y ya los gastó todos
func has_uses() -> bool:
	return not is_charge_based() or uses_left > 0


## Suma carga (la llama el jugador cuando el disparo básico hace daño).
## Con usos disponibles no acumula nada.
func add_charge(amount: float) -> void:
	if not is_charge_based() or has_uses() or amount <= 0.0:
		return
	charge = minf(charge + amount, charge_required)
	if charge < charge_required:
		return
	charge = 0.0
	uses_left = max_uses
	charge_completed.emit()
	if _cooldown_left <= 0.0:
		ready_again.emit()


## 0 = vacía, 1 = llena
func get_charge_ratio() -> float:
	if has_uses() or charge_required <= 0.0:
		return 1.0
	return clampf(charge / charge_required, 0.0, 1.0)


## Cuánto se llena el icono del HUD: la carga si no quedan usos; si no, la espera entre usos
func get_hud_fill() -> float:
	if not has_uses():
		return get_charge_ratio()
	return 1.0 - get_cooldown_ratio()


## Acorta la espera `seconds` segundos (carta The Magician). Si llega a 0, queda lista.
func reduce_cooldown(seconds: float) -> void:
	if _cooldown_left <= 0.0:
		return
	_cooldown_left = maxf(_cooldown_left - seconds, 0.0)
	if _cooldown_left == 0.0 and has_uses():
		ready_again.emit()


## 0 = lista para usar, 1 = recién usada (sirve para barras de cooldown)
func get_cooldown_ratio() -> float:
	if cooldown <= 0.0:
		return 0.0
	return clampf(_cooldown_left / cooldown, 0.0, 1.0)


## SOBRESCRIBIR en cada personaje: lo que hace la habilidad.
func _activate() -> void:
	pass


func _create_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud_label = Label.new()
	layer.add_child(_hud_label)
	_hud_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hud_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hud_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hud_label.offset_top = -44.0
	_hud_label.offset_bottom = -16.0
	_hud_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_label.add_theme_font_size_override("font_size", 20)


func _update_hud() -> void:
	if _hud_label == null:
		return
	# En red, solo se muestra el cooldown de TU habilidad, no el de los demás jugadores
	_hud_label.visible = player != null and player.is_multiplayer_authority()
	if not has_uses():
		_hud_label.text = "%s: carga %d%%" % [ability_name, floori(get_charge_ratio() * 100.0)]
	elif _cooldown_left > 0.0:
		_hud_label.text = "%s: %.1f s" % [ability_name, _cooldown_left]
	else:
		_hud_label.text = "[E] %s" % ability_name
