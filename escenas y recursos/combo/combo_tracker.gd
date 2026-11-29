class_name ComboTracker
extends Node
## Combo de kills estilo Pizza Tower. Es hijo del jugador (lo crea player.gd).
##
## - Cada enemigo que muere suma al combo y le suma tiempo a la barra (kill_time_bonus).
## - Cada kill da sus puntos DIRECTO al score (player.add_points): `points_per_kill` (1 por enemigo),
##   multiplicados por `combo_multiplier` (x2) si el combo ya estaba activo al matarlo.
## - Cada golpe a un enemigo (aunque no lo mate) suma tiempo a la barra, hasta `max_time`
##   (que es más que el tiempo base: así, mientras seguís pegando, el combo aguanta más).
## - Cuando la barra de tiempo se acaba, el combo TERMINA (los puntos ya se cobraron kill a kill).
##   También se ve un RANGO (D a S).
## - Si el jugador recibe daño, la barra pierde `damage_time_penalty` segundos (si llega a 0 el combo
##   termina). Si el jugador muere, el combo se ROMPE (no se pierden puntos).
## - `manual_hold` pausa la barra (lo usa el RunManager en la tienda, la sala del tesoro y al cambiar de sala).
##
## Los enemigos avisan con get_tree().call_group("players", "register_kill", self).

## Todos los cambios de estado relevantes para el HUD
signal combo_changed(kills: int, pot: int)
signal combo_ended(kills: int, points: int, rank: String)
signal combo_broken(kills: int, lost_points: int)
## Un golpe a un enemigo sumó tiempo a la barra
signal time_extended(time_left: float)
## El jugador recibió daño y la barra perdió tiempo
signal time_reduced(time_left: float)

## Rangos según la cantidad de kills (de mayor a menor)
const RANKS := [
	{"min": 12, "rank": "E"},
	{"min": 8, "rank": "M"},
	{"min": 5, "rank": "O"},
	{"min": 3, "rank": "I"},
	{"min": 1, "rank": "C"},
]

## Segundos que dura el combo desde el último kill (la barra se llena hasta acá con cada kill)
@export var combo_time: float = 3.0
## Segundos que suma a la barra cada golpe a un enemigo (con el combo activo)
@export var hit_time_bonus: float = 1.0
## Tope de tiempo de la barra: los golpes pueden alargarla por encima de combo_time hasta acá
@export var max_time: float = 5.0
## Segundos que suma a la barra cada kill (con el combo ya activo), hasta max_time
@export var kill_time_bonus: float = 1.0
## Puntos que da cada enemigo al morir (van directo al score)
@export var points_per_kill: int = 1
## Multiplicador de puntos de los kills hechos con el combo ya activo (el combo duplica los puntos)
@export var combo_multiplier: int = 2
## Segundos que pierde la barra cada vez que el jugador recibe daño
@export var damage_time_penalty: float = 1.0

var kills: int = 0
## Puntos ganados en este combo (solo informativo para el HUD: ya se sumaron al score)
var pot: int = 0
var time_left: float = 0.0
var player: Node = null
## Segundos que le quedan al combo congelado (carta The World): la barra no baja ni recibe penalización
var _freeze_left: float = 0.0
## true mientras hay enemigos por aparecer (marca de spawn visible): la barra de tiempo se pausa
var spawn_hold: bool = false
## true mientras el combo está pausado a mano (tienda, sala del tesoro, cambio de sala)
var manual_hold: bool = false

## FULL COMBO (rango "FC"), por RUN: al empezar la run se calcula cuántos enemigos van a aparecer en
## TODAS las fases y oleadas (fc_total). Hay que matarlos a todos en un único combo, sin cortarlo.
##  - fc_total = enemigos de toda la run; fc_spawned = los que ya aparecieron; fc_kills = kills hechos en el combo.
##  - Es full combo mientras no se haya cortado el combo y se hayan matado todos los que aparecieron.
## Al limpiar una fase con full combo el combo SIGUE (se queda con sus kills), el tiempo se renueva y queda
## congelado hasta que arranque la siguiente, y se canjean TODOS los puntos acumulados (el pozo vuelve a 0).
## Si en la última fase se llega a fc_kills == fc_total, se completó el full combo de la run.
signal phase_full_combo(run_completed: bool)
## Se canjearon los puntos del pozo al cerrar una fase con full combo (el combo sigue)
signal phase_points_cashed(points: int)

var fc_phase_open: bool = false
var fc_total: int = 0
var fc_spawned: int = 0
var fc_kills: int = 0
var _fc_failed: bool = false
var _fc_done: bool = false
## true entre que se limpia una oleada y aparecen los enemigos de la siguiente: el tiempo no baja
var _clear_hold: bool = false


func _ready() -> void:
	player = get_parent()
	var hud := ComboHud.new()
	hud.tracker = self
	add_child(hud)


func _process(delta: float) -> void:
	if kills <= 0:
		return
	if _freeze_left > 0.0:
		_freeze_left -= delta
		return
	if spawn_hold or _clear_hold or manual_hold:
		return
	time_left -= delta
	if time_left <= 0.0:
		_finish()


func is_active() -> bool:
	return kills > 0


## `extend_time` = false: el kill cuenta (kills y puntos) pero NO le suma tiempo a la barra
## (lo usa la carta The Death).
func register_kill(extend_time: bool = true) -> void:
	var was_active := kills > 0
	kills += 1
	# Los puntos van directo al score; el combo duplica los de los kills hechos con el combo activo
	var gained := points_per_kill * (combo_multiplier if was_active else 1)
	pot += gained
	if player != null and player.has_method("add_points"):
		player.add_points(gained)
	if fc_phase_open:
		fc_kills += 1
	if not extend_time:
		if not was_active:
			time_left = combo_time
		combo_changed.emit(kills, pot)
		return
	if was_active:
		# Cada kill suma tiempo extra (sin pasar de max_time ni achicar la barra)
		time_left = maxf(time_left, minf(time_left + kill_time_bonus, maxf(max_time, combo_time)))
		time_left = maxf(time_left, combo_time)
	else:
		time_left = combo_time
	combo_changed.emit(kills, pot)
	if was_active:
		time_extended.emit(time_left)


## Golpeaste a un enemigo: alarga el combo (sin pasar de max_time).
func register_hit() -> void:
	if kills > 0 and _freeze_left <= 0.0:
		time_left = minf(time_left + hit_time_bonus, maxf(max_time, combo_time))
		time_extended.emit(time_left)


## Rango actual del combo ("" si no hay)
func current_rank() -> String:
	if is_full_combo():
		return "FC"
	return rank_for(kills)


## true si no se cortó el combo desde el inicio de la run y mataste a TODOS los enemigos que aparecieron
func is_full_combo() -> bool:
	return (fc_phase_open or _fc_done) and not _fc_failed and kills > 0 \
			and fc_spawned > 0 and fc_kills == fc_spawned


## Empieza la run: `total` es la cantidad de enemigos de todas las fases y oleadas (la calcula el WaveDirector).
func begin_run(total: int) -> void:
	fc_total = total
	fc_spawned = 0
	fc_kills = 0
	_fc_failed = false
	_fc_done = false
	fc_phase_open = false
	_clear_hold = false


## Empieza una fase. El full combo sigue de la fase anterior (si el combo no se cortó).
func begin_phase() -> void:
	fc_phase_open = true
	_fc_done = false
	combo_changed.emit(kills, pot)


## Apareció un enemigo (lo avisa el WaveDirector). Descongela el combo y, si hay una fase en curso,
## entra a la cuenta del full combo.
func register_fc_spawn() -> void:
	_clear_hold = false
	if fc_phase_open:
		fc_spawned += 1
		combo_changed.emit(kills, pot)


## Se mataron todos los enemigos de una oleada: el tiempo del combo se congela hasta que aparezcan los de
## la siguiente. En la última oleada de la fase: si sigue el full combo, el combo se queda, el tiempo se
## renueva (y sigue congelado hasta la próxima fase) y se canjean todos los puntos; si no, el tiempo corre normal
## y el full combo de la run se pierde.
func wave_cleared(is_phase_end: bool) -> void:
	if not fc_phase_open:
		return
	if not is_phase_end:
		_clear_hold = kills > 0
		return
	fc_phase_open = false
	if is_full_combo():
		_fc_done = true
		time_left = maxf(max_time, combo_time)
		_clear_hold = true
		var cashed := _cash_phase_points()
		time_extended.emit(time_left)
		combo_changed.emit(kills, pot)
		if cashed > 0:
			phase_points_cashed.emit(cashed)
		phase_full_combo.emit(fc_kills >= fc_total)
	else:
		_fc_failed = true
		_clear_hold = false


## Los puntos ya se cobran en cada kill: acá solo se reinicia el contador del HUD (el combo no se toca).
## Devuelve 0 (no hay nada que canjear).
func _cash_phase_points() -> int:
	pot = 0
	return 0


static func rank_for(kill_count: int) -> String:
	for entry in RANKS:
		if kill_count >= entry["min"]:
			return entry["rank"]
	return ""


## El jugador recibió daño: la barra baja, pero el combo no se rompe (si se queda sin tiempo, termina).
func on_player_hit() -> void:
	if kills <= 0 or _freeze_left > 0.0:
		return
	time_left -= damage_time_penalty
	if time_left <= 0.0:
		_finish()
	else:
		time_reduced.emit(time_left)


## (Carta The Fool) Ya no hay nada que cobrar: los puntos se suman directo en cada kill. Devuelve 0.
func cash_out() -> int:
	return 0


## Suma `amount` al contador "xN" del combo actual (carta The Hermit). No da puntos ni tiempo.
func add_multiplier(amount: int) -> void:
	if kills <= 0:
		return
	kills += amount
	combo_changed.emit(kills, pot)


## Congela el combo `seconds` segundos (carta The World). Si ya estaba congelado, se queda con el mayor.
func freeze(seconds: float) -> void:
	if kills <= 0:
		return
	_freeze_left = maxf(_freeze_left, seconds)
	time_extended.emit(time_left)


func is_frozen() -> bool:
	return _freeze_left > 0.0


## Rompe el combo sin cobrar nada.
func break_combo() -> void:
	if kills <= 0:
		return
	var count := kills
	_reset()
	# No se pierden puntos: ya estaban sumados al score
	combo_broken.emit(count, 0)


## Se acabó el tiempo: el combo termina (los puntos ya se sumaron kill a kill).
func _finish() -> void:
	var count := kills
	var points := pot
	var rank := current_rank()
	_reset()
	combo_ended.emit(count, points, rank)


func _reset() -> void:
	_freeze_left = 0.0
	# Con el combo cortado ya no hay full combo en esta run
	_fc_failed = true
	_fc_done = false
	_clear_hold = false
	kills = 0
	pot = 0
	time_left = 0.0
