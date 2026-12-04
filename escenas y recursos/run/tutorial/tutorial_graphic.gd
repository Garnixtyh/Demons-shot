@tool
extends Node2D
## Cartel animado del tutorial: explica una mecánica solo con dibujos (sin texto). Las únicas letras
## son las que están escritas en las teclas. Se dibuja por código usando los sprites del juego.
## Para moverlo, arrastralo en la escena; para cambiar qué explica, elegí `panel` en el Inspector.

enum Cartel { MOVER, SALTAR, ESQUIVAR, BAJAR, DISPARAR, MELEE, VIDA, PUERTAS, HABILIDAD, EMPUJAR,
		CONSUMIBLE, COMBO, TIENDA, ALTAR, LAVA, PORTAL, SUBIR }

@export var panel: Cartel = Cartel.MOVER:
	set(value):
		panel = value
		queue_redraw()
## OPCIONAL: tu propia imagen en lugar del dibujo animado (hoja de `custom_frames` cuadros en fila)
@export var custom_texture: Texture2D
@export var custom_frames: int = 1
@export var custom_fps: float = 4.0
## Tamaño del cartel (el dibujo está pensado para 340 x 220 y se escala para entrar)
@export var size: Vector2 = Vector2(340, 220):
	set(value):
		size = value
		queue_redraw()
## Segundos que dura una vuelta de la animación
@export var period: float = 3.0

const BASE_SIZE := Vector2(340, 220)
const BACK := Color(0.05, 0.01, 0.04, 0.55)
const BORDER := Color(0.55, 0.1, 0.25, 0.9)
const INK := Color(0.95, 0.92, 0.88)
const ACCENT := Color(1.0, 0.75, 0.1)
const DIM := Color(1, 1, 1, 0.25)
const RED := Color(0.9, 0.15, 0.25)
const PURPLE := Color(0.55, 0.2, 0.9)
const LAVA := Color(1.0, 0.35, 0.05, 0.9)

const HERO := preload("res://sprites/band/band_pose1.png")
const CHICK := preload("res://sprites/enemigos/pollito.png")
const BULLET := preload("res://sprites/band/band_bala.png")
const RELOAD := preload("res://sprites/band/band_recarga.png")
## Iconos del HUD y de los botones del mouse
const ABILITY_ICON := preload("res://sprites/hud/band/Band_habilidad.png")
const MELEE_ICON := preload("res://sprites/hud/band/band_melle_icon.png")
const CLICK_LEFT := preload("res://sprites/hud/band/click_izquierdo.png")
const CLICK_RIGHT := preload("res://sprites/hud/band/click_Derecho.png")
const KETTLE := preload("res://sprites/band/pava.png")
const BARREL := preload("res://sprites/tanque_de_gas.png")
const CARD := preload("res://sprites/recolectables/tarot/carta.png")
const ALTAR_TEX := preload("res://sprites/altar.png")
const SHOT := preload("res://sprites/tienda/shot.png")
const SHOPKEEPER := preload("res://sprites/tienda/damian.png")
const SPAWN := preload("res://sprites/penta_spawn.png")
const DOOR_OPEN := preload("res://sprites/tilemaps/puerta_abierta.png")
const DOOR_CLOSED := preload("res://sprites/tilemaps/puerta_cerrada.png")

var _time: float = 0.0


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	var k := minf(size.x / BASE_SIZE.x, size.y / BASE_SIZE.y)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))
	if panel != Cartel.SUBIR:
		_box(Rect2(-BASE_SIZE * 0.5, BASE_SIZE), BACK, BORDER, 4.0, 16.0)
	# t va de 0 a 1 en cada vuelta de la animación
	var t := fposmod(_time / maxf(period, 0.1), 1.0)
	if custom_texture != null:
		var frames := maxi(custom_frames, 1)
		var cell := Vector2(custom_texture.get_width() / float(frames), custom_texture.get_height())
		var frame := int(_time * custom_fps) % frames
		var fit := minf((BASE_SIZE.x - 20.0) / cell.x, (BASE_SIZE.y - 20.0) / cell.y)
		draw_texture_rect_region(custom_texture, Rect2(-cell * fit * 0.5, cell * fit),
				Rect2(Vector2(frame * cell.x, 0.0), cell))
		return
	match panel:
		Cartel.MOVER: _draw_move(t)
		Cartel.SALTAR: _draw_jump(t)
		Cartel.ESQUIVAR: _draw_dash(t)
		Cartel.BAJAR: _draw_drop(t)
		Cartel.DISPARAR: _draw_shoot(t)
		Cartel.MELEE: _draw_melee(t)
		Cartel.VIDA: _draw_health(t)
		Cartel.PUERTAS: _draw_doors(t)
		Cartel.HABILIDAD: _draw_ability(t)
		Cartel.EMPUJAR: _draw_push(t)
		Cartel.CONSUMIBLE: _draw_consumable(t)
		Cartel.COMBO: _draw_combo(t)
		Cartel.TIENDA: _draw_shop(t)
		Cartel.ALTAR: _draw_altar(t)
		Cartel.LAVA: _draw_lava(t)
		Cartel.PORTAL: _draw_portal(t)
		Cartel.SUBIR: _draw_up(t)


# ---------------------------------------------------------------- Movimiento

func _draw_move(t: float) -> void:
	var going_right := t < 0.5
	var x := lerpf(-90.0, 90.0, _seg(t, 0.0, 0.5)) if going_right else lerpf(90.0, -90.0, _seg(t, 0.5, 1.0))
	_floor(-5.0)
	_sprite(HERO, Vector2(x, -42), 70.0, not going_right)
	_arrow(Vector2(-35, -92), Vector2(-85, -92), INK if not going_right else DIM)
	_arrow(Vector2(35, -92), Vector2(85, -92), INK if going_right else DIM)
	_key(Vector2(-45, 55), "A", not going_right)
	_key(Vector2(45, 55), "D", going_right)


## Toque corto = salto bajo; mantener apretado = salto alto
func _draw_jump(t: float) -> void:
	_floor(25.0)
	var low := t < 0.4
	var a := _seg(t, 0.05, 0.35) if low else _seg(t, 0.5, 0.95)
	var height := 38.0 if low else 100.0
	var from_x := -125.0 if low else 0.0
	var arc := PackedVector2Array()
	for i in 17:
		var s := i / 16.0
		arc.append(Vector2(from_x + s * 110.0, 15.0 - sin(s * PI) * height))
	draw_polyline(arc, DIM, 3.0)
	_sprite(HERO, Vector2(from_x + a * 110.0, -3.0 - sin(a * PI) * height), 55.0)
	var pressed := (t >= 0.05 and t < 0.12) if low else (t >= 0.5 and t < 0.78)
	_key(Vector2(-60, 68), "", pressed, 110.0)
	# Barra de espacio y W
	draw_polyline(PackedVector2Array([Vector2(-85, 66), Vector2(-85, 74), Vector2(-35, 74), Vector2(-35, 66)]),
			Color.BLACK if pressed else INK, 3.0)
	_key(Vector2(60, 68), "W", pressed)
	# Cuánto tiempo se mantiene apretado
	var hold := 0.2 if low else _seg(t, 0.5, 0.78)
	draw_rect(Rect2(-60, 94, 120, 8), DIM)
	draw_rect(Rect2(-60, 94, 120 * hold, 8), ACCENT)


func _draw_dash(t: float) -> void:
	_floor(25.0)
	var a := _seg(t, 0.3, 0.55)
	var x := lerpf(-115.0, 110.0, a)
	_sprite(CHICK, Vector2(0, 0), 46.0, false, Color(1, 1, 1, 0.9))
	if a > 0.0 and a < 1.0:
		for i in range(1, 5):
			_sprite(HERO, Vector2(x - i * 24.0, -15), 75.0, false, Color(0.1, 0.8, 0.7, 0.6 - i * 0.13))
	_sprite(HERO, Vector2(x, -15), 75.0)
	# Escudo: mientras esquiva no recibe daño
	if a > 0.0 and a < 1.0:
		draw_arc(Vector2(x, -15), 46.0, 0.0, TAU, 32, Color(0.4, 1.0, 0.9, 0.9), 3.0)
	_shift_key(Vector2(0, 68), t >= 0.28 and t < 0.5)
	_arrow(Vector2(-110, -80), Vector2(110, -80), ACCENT if a > 0.0 and a < 1.0 else DIM)


## S sobre una plataforma: la atraviesa hacia abajo
func _draw_drop(t: float) -> void:
	var fall := _seg(t, 0.45, 0.75)
	_platform(Vector2(-40, -5), 150.0)
	_floor(85.0)
	_sprite(HERO, Vector2(-40, lerpf(-40.0, 50.0, fall * fall)), 70.0)
	_key(Vector2(100, -20), "S", t >= 0.4 and t < 0.65)
	_arrow(Vector2(100, 15), Vector2(100, 70), ACCENT)


# ---------------------------------------------------------------- Combate

## Clic izquierdo dispara hacia el mouse; R recarga
func _draw_shoot(t: float) -> void:
	var shooting := t < 0.6
	var hero := Vector2(-120, -40)
	var target := Vector2(100, -45)
	_sprite(HERO, hero, 70.0)
	_sprite(CHICK, target, 50.0, true, RED if shooting and fposmod(t * 6.0, 1.0) > 0.8 else Color.WHITE)
	_crosshair(target + Vector2(32, -24))
	if shooting:
		for i in 3:
			var s := fposmod(t * 6.0 + i / 3.0, 1.0)
			_sprite(BULLET, hero.lerp(target, 0.15 + s * 0.75), 14.0)
	_mouse(Vector2(-110, 55), 0, shooting and fposmod(t * 6.0, 0.5) < 0.25)
	# Cargador: se vacía disparando y se llena al recargar
	var ammo := 1.0 - _seg(t, 0.0, 0.6) if shooting else _seg(t, 0.68, 0.95)
	for i in 6:
		draw_rect(Rect2(-55 + i * 14, 42, 9, 26), ACCENT if i < ceili(ammo * 6.0) else DIM)
	_key(Vector2(105, 55), "R", t >= 0.62 and t < 0.75)
	if t >= 0.65 and t < 0.95:
		_sprite_rotated(RELOAD, Vector2(105, 10), 34.0, _time * TAU * 1.5)


## Clic derecho: golpe cuerpo a cuerpo
func _draw_melee(t: float) -> void:
	_floor(25.0)
	var hit := _seg(t, 0.35, 0.5)
	var away := _seg(t, 0.45, 0.85)
	_sprite(HERO, Vector2(-65, -15), 75.0)
	_sprite(CHICK, Vector2(5 + away * 90.0, 0 - sin(away * PI) * 25.0), 48.0, true,
			RED if t >= 0.4 and t < 0.55 else Color(1, 1, 1, 1.0 - _seg(t, 0.75, 0.9)))
	if hit > 0.0 and t < 0.6:
		draw_arc(Vector2(-65, -15), 62.0, -1.0, -1.0 + 2.0 * hit, 20, ACCENT, 8.0)
	_mouse(Vector2(0, 66), 2, t >= 0.35 and t < 0.55)
	_sprite(MELEE_ICON, Vector2(70, 66), 52.0)


## Tocar un enemigo saca vida (corazones)
func _draw_health(t: float) -> void:
	_floor(35.0)
	var walk := _seg(t, 0.05, 0.45)
	var hurt := t >= 0.45
	var back := _seg(t, 0.45, 0.65)
	for i in 4:
		var lost := hurt and i == 3
		var pulse := 1.0 + (0.35 * (1.0 - back) if lost else 0.0)
		_heart(Vector2(-75 + i * 50, -68), 18.0 * pulse, DIM if lost else RED)
	var blink := hurt and t < 0.8 and fposmod(_time * 10.0, 1.0) > 0.5
	_sprite(HERO, Vector2(-45 - back * 55.0, -3), 70.0, false, Color(1, 1, 1, 0.25) if blink else Color.WHITE)
	_sprite(CHICK, Vector2(lerpf(115.0, 5.0, walk), 12), 46.0, true)
	if t >= 0.45 and t < 0.6:
		_burst(Vector2(-15, 0), 24.0, RED)
	_cross(Vector2(0, 74), 16.0, RED if hurt else DIM)


## Las puertas se cierran con enemigos y se abren al derrotarlos a todos
func _draw_doors(t: float) -> void:
	var first := t < 0.35
	var second := t < 0.65
	_sprite(SPAWN, Vector2(-95, -55), 40.0, false, Color(1, 1, 1, 1.0 - _seg(t, 0.0, 0.15)))
	_chick_alive(Vector2(-95, 20), first)
	_chick_alive(Vector2(-35, 20), second)
	_floor(48.0, -145.0, 20.0)
	_sprite(DOOR_CLOSED if second else DOOR_OPEN, Vector2(110, -25), 150.0)
	if second:
		_padlock(Vector2(60, -25))
	else:
		_check(Vector2(60, -25))
		_arrow(Vector2(20, 75), Vector2(120, 75), ACCENT)


# ---------------------------------------------------------------- Habilidad y objetos

## E lanza la pava (3 usos). Sin usos, los disparos la cargan.
func _draw_ability(t: float) -> void:
	var throwing := t < 0.6
	var hero := Vector2(-120, -30)
	var target := Vector2(95, -30)
	_sprite(HERO, hero, 65.0)
	_sprite(CHICK, target + Vector2(0, 8), 46.0, true)
	var uses := 0
	var charge := 0.0
	if throwing:
		var n := floori(t / 0.2)
		var s := fposmod(t, 0.2) / 0.2
		uses = 3 - n - (1 if s > 0.05 else 0)
		var fly := _seg(s, 0.05, 0.75)
		if fly > 0.0 and fly < 1.0:
			_sprite_rotated(KETTLE, hero.lerp(target, fly) + Vector2(0, -sin(fly * PI) * 55.0), 34.0, fly * 6.0)
		elif s >= 0.75:
			_burst(target, 40.0 * _seg(s, 0.75, 1.0) + 10.0, ACCENT)
	else:
		charge = _seg(t, 0.62, 0.92)
		uses = 3 if charge >= 1.0 else 0
		if charge < 1.0:
			for i in 3:
				var s := fposmod(t * 12.0 + i / 3.0, 1.0)
				_sprite(BULLET, hero.lerp(target, 0.15 + s * 0.75), 14.0)
	_key(Vector2(-125, 55), "E", throwing and fposmod(t, 0.2) < 0.08)
	_sprite(ABILITY_ICON, Vector2(-45, 52), 52.0, false, Color(1, 1, 1, 1.0 if uses > 0 else 0.35))
	if uses <= 0:
		draw_arc(Vector2(-45, 52), 34.0, -PI * 0.5, -PI * 0.5 + TAU * charge, 32, ACCENT, 5.0)
	for i in 3:
		draw_circle(Vector2(5 + i * 24, 52), 8.0, ACCENT if i < uses else DIM)
	_mouse(Vector2(120, 55), 0, not throwing and t < 0.92 and fposmod(t * 12.0, 1.0) < 0.5)


## El golpe también empuja el tanque de gas y la pava; al explotar dañan a todos
func _draw_push(t: float) -> void:
	_floor(30.0)
	var hit := t >= 0.25 and t < 0.4
	var fly := _seg(t, 0.32, 0.65)
	_sprite(HERO, Vector2(-120, -10), 75.0)
	if hit:
		draw_arc(Vector2(-120, -10), 55.0, -0.9, -0.9 + 1.8 * _seg(t, 0.25, 0.38), 20, ACCENT, 7.0)
	var barrel := Vector2(-60, 5).lerp(Vector2(70, 5), fly) + Vector2(0, -sin(fly * PI) * 45.0)
	if t < 0.65:
		_sprite_rotated(BARREL, barrel, 52.0, fly * TAU)
	var boom := _seg(t, 0.65, 0.85)
	if t >= 0.65 and boom < 1.0:
		draw_circle(Vector2(75, 0), 20.0 + boom * 55.0, Color(1.0, 0.55, 0.1, 0.8 * (1.0 - boom)))
	_sprite(CHICK, Vector2(110, 7), 46.0, true, Color(1, 1, 1, 1.0 - _seg(t, 0.65, 0.8)))
	_sprite(KETTLE, Vector2(-5, -75), 40.0)
	_mouse(Vector2(-60, 70), 2, hit)


## Se agarra al tocarlo, se usa con Q y se tira con Control (quieto)
func _draw_consumable(t: float) -> void:
	_floor(15.0)
	var walk := _seg(t, 0.05, 0.3)
	var take := _seg(t, 0.3, 0.45)
	var use := t >= 0.65
	_sprite(HERO, Vector2(lerpf(-130.0, -70.0, walk), -20), 65.0)
	var pocket := Vector2(75, -55)
	_box(Rect2(pocket - Vector2(32, 32), Vector2(64, 64)), Color(0, 0, 0, 0.6), INK, 3.0, 8.0)
	if not use:
		var from := Vector2(-35, -5 + sin(_time * 4.0) * 4.0)
		_sprite(CARD, from.lerp(pocket, take), 44.0)
	else:
		var s := _seg(t, 0.65, 0.95)
		draw_arc(Vector2(-70, -20), 30.0 + s * 35.0, 0.0, TAU, 32, Color(ACCENT, 1.0 - s), 5.0)
		_burst(Vector2(-70, -65 - s * 20.0), 12.0, ACCENT)
	_key(Vector2(-65, 65), "Q", t >= 0.62 and t < 0.75)
	_key(Vector2(65, 65), "Ctrl", false, 80.0)
	_arrow(Vector2(95, 25), Vector2(135, 45), DIM)
	_sprite(CARD, Vector2(145, 65), 28.0, false, Color(1, 1, 1, 0.6))


## Matar seguido: la barra se renueva con cada muerte y los puntos se duplican
func _draw_combo(t: float) -> void:
	var deaths := [0.15, 0.4, 0.65]
	var kills := 0
	var last := 0.0
	for i in 3:
		var x := -90.0 + i * 90.0
		var dead: bool = t >= deaths[i]
		if dead:
			kills += 1
			last = deaths[i]
		_sprite(CHICK, Vector2(x, -55), 46.0, true, Color(1, 1, 1, 0.2) if dead else Color.WHITE)
		if dead:
			_cross(Vector2(x, -55), 14.0, RED)
			# Una moneda por el primero, dos por los que siguen dentro del combo
			for c in (1 if i == 0 else 2):
				_coin(Vector2(x + (0.0 if i == 0 else -14.0 + c * 28.0), -5))
	for i in 3:
		_star(Vector2(-40 + i * 40, 35), 15.0, ACCENT if i < kills else DIM)
	var left := 0.0 if kills == 0 else clampf(1.0 - (t - last) / 0.35, 0.0, 1.0)
	_box(Rect2(-120, 65, 240, 18), Color(0, 0, 0, 0.6), INK, 2.0, 6.0)
	draw_rect(Rect2(-117, 68, 234 * left, 12), ACCENT if left > 0.3 else RED)


## Los puntos se gastan en la tienda (a la derecha)
func _draw_shop(t: float) -> void:
	# Primer cuadro de la hoja del tendero (tiene 4 en fila)
	var keeper := Rect2(Vector2.ZERO, Vector2(SHOPKEEPER.get_width() / 4.0, SHOPKEEPER.get_height()))
	var height := 100.0
	var width := height * keeper.size.x / keeper.size.y
	draw_texture_rect_region(SHOPKEEPER, Rect2(20 - width * 0.5, -95, width, height), keeper)
	for i in 3:
		var c := _seg(t, 0.1 + i * 0.1, 0.4 + i * 0.1)
		_coin(Vector2(-120, -40).lerp(Vector2(10, 25), c) + Vector2(0, -sin(c * PI) * 40.0))
	_sprite(CARD, Vector2(-100, 45), 44.0, false, Color(1, 1, 1, 0.3 + 0.7 * _seg(t, 0.6, 0.75)))
	_key(Vector2(20, 65), "F", t >= 0.55 and t < 0.75)
	_arrow(Vector2(85, 20), Vector2(150, 20), Color(ACCENT, 0.5 + 0.5 * absf(sin(_time * 4.0))))


# ---------------------------------------------------------------- Final del nivel

## Altar: F para tomar el trago y elegir una mejora
func _draw_altar(t: float) -> void:
	_sprite(ALTAR_TEX, Vector2(-100, 5), 120.0)
	var rise := _seg(t, 0.05, 0.3)
	var drunk := t >= 0.45
	if not drunk:
		_sprite(SHOT, Vector2(-100, -35 - rise * 40.0), 44.0)
	_key(Vector2(-10, 55), "F", t >= 0.4 and t < 0.55)
	for i in 3:
		var shown := _seg(t, 0.5 + i * 0.05, 0.65 + i * 0.05)
		if shown <= 0.0:
			continue
		var chosen := i == 1 and t >= 0.8
		var pos := Vector2(10 + i * 62, -35 + (1.0 - shown) * 30.0 - (10.0 if chosen else 0.0))
		_box(Rect2(pos - Vector2(26, 36), Vector2(52, 72)), Color(0.15, 0.05, 0.1, shown),
				ACCENT if chosen else Color(INK, shown), 3.0, 6.0)
		_star(pos, 13.0, Color(ACCENT, shown))
	if t >= 0.8:
		_mouse(Vector2(110, 55), 0, t < 0.9)


## Al beber, la lava baja desde arriba: hay que volver a la sala del inicio
func _draw_lava(t: float) -> void:
	_sprite(SHOT, Vector2(-135, -65), 40.0)
	_arrow(Vector2(-135, -35), Vector2(-135, -5), ACCENT)
	var tower := Rect2(-70, -95, 100, 190)
	draw_rect(tower, Color(0, 0, 0, 0.5))
	for i in 5:
		draw_rect(Rect2(tower.position + Vector2(0, i * 38), Vector2(100, 38)), INK, false, 2.0)
	var front := lerpf(0.0, 190.0, _seg(t, 0.1, 0.95))
	var hero_y := lerpf(-60.0, 75.0, _seg(t, 0.12, 0.85))
	_sprite(HERO, Vector2(-20, hero_y), 34.0)
	if t > 0.35:
		_sprite(CHICK, Vector2(8, 80), 22.0, true)
	draw_rect(Rect2(tower.position, Vector2(100, front)), LAVA)
	var wave := PackedVector2Array()
	for i in 11:
		wave.append(tower.position + Vector2(i * 10, front + sin(_time * 8.0 + i) * 3.0))
	draw_polyline(wave, ACCENT, 3.0)
	_arrow(Vector2(65, -60), Vector2(65, 70), ACCENT)
	# La tienda se cierra durante el escape
	_sprite(DOOR_CLOSED, Vector2(120, -20), 90.0)
	_cross(Vector2(120, -20), 22.0, RED)
	_sprite(SPAWN, Vector2(120, 60), 46.0)


## En la sala del inicio aparece el portal; al entrar se ven los resultados
func _draw_portal(t: float) -> void:
	_floor(40.0)
	var walk := _seg(t, 0.1, 0.45)
	var center := Vector2(-40, -10)
	var pulse := 1.0 + sin(_time * 4.0) * 0.06
	for i in 4:
		var points := PackedVector2Array()
		for a in 24:
			var angle := TAU * a / 24.0
			points.append(center + Vector2(cos(angle) * 30.0, sin(angle) * 48.0) * (1.0 - i * 0.2) * pulse)
		draw_colored_polygon(points, Color(PURPLE, 0.35 + i * 0.15))
	if t < 0.5:
		_sprite(HERO, Vector2(lerpf(-140.0, -45.0, walk), -5), 70.0, false, Color(1, 1, 1, 1.0 - _seg(t, 0.4, 0.5)))
	_arrow(Vector2(20, -10), Vector2(50, -10), ACCENT)
	var a := _seg(t, 0.5, 0.7)
	if a <= 0.0:
		return
	_box(Rect2(62, -90, 92, 180), Color(0.03, 0.0, 0.06, 0.9 * a), Color(ACCENT, a), 3.0, 8.0)
	# Resultados: tiempo, enemigos, combo y puntos
	var clock := Vector2(85, -62)
	draw_arc(clock, 12.0, 0.0, TAU, 24, Color(INK, a), 3.0)
	draw_line(clock, clock + Vector2.from_angle(_time * 3.0) * 9.0, Color(INK, a), 2.0)
	_sprite(CHICK, Vector2(85, -22), 26.0, false, Color(1, 1, 1, a))
	_star(Vector2(85, 18), 13.0, Color(ACCENT, a))
	_coin(Vector2(85, 58))
	for i in 4:
		var fill := _seg(t, 0.6 + i * 0.07, 0.75 + i * 0.07)
		draw_rect(Rect2(106, -67 + i * 40, 36 * fill, 10), Color(ACCENT, a))


## Flechas que suben: por acá sigue el recorrido
func _draw_up(t: float) -> void:
	for i in 3:
		var s := fposmod(t * 2.0 - i / 3.0, 1.0)
		var y := 40.0 - i * 40.0
		var color := Color(ACCENT, 0.25 + 0.75 * maxf(1.0 - s * 2.0, 0.0))
		draw_polyline(PackedVector2Array([Vector2(-35, y + 20), Vector2(0, y - 10), Vector2(35, y + 20)]), color, 9.0)


# ---------------------------------------------------------------- Piezas de dibujo

## 0 antes de `from`, 1 después de `to`, y avanza parejo en el medio
func _seg(t: float, from: float, to: float) -> float:
	return clampf((t - from) / maxf(to - from, 0.001), 0.0, 1.0)


## Dibuja una textura centrada en `pos` con el alto indicado
func _sprite(texture: Texture2D, pos: Vector2, height: float, flip: bool = false, color: Color = Color.WHITE) -> void:
	var s := Vector2(texture.get_width() * height / texture.get_height(), height)
	var rect := Rect2(pos - s * 0.5, s)
	# Un ancho negativo espeja la imagen
	if flip:
		rect.size.x = -s.x
	draw_texture_rect(texture, rect, false, color)


func _sprite_rotated(texture: Texture2D, pos: Vector2, height: float, angle: float) -> void:
	var k := minf(size.x / BASE_SIZE.x, size.y / BASE_SIZE.y)
	draw_set_transform(pos * k, angle, Vector2(k, k))
	_sprite(texture, Vector2.ZERO, height)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(k, k))


func _box(rect: Rect2, fill: Color, border: Color, width: float, radius: float) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(int(width))
	style.set_corner_radius_all(int(radius))
	draw_style_box(style, rect)


## Tecla del teclado (hundida y amarilla cuando está apretada)
func _key(pos: Vector2, legend: String, pressed: bool, width: float = 46.0) -> void:
	var offset := Vector2(0, 4) if pressed else Vector2.ZERO
	var rect := Rect2(pos - Vector2(width * 0.5, 22), Vector2(width, 44))
	_box(Rect2(rect.position + Vector2(0, 6), rect.size), Color(0.2, 0.1, 0.15), Color(0.2, 0.1, 0.15), 0.0, 8.0)
	_box(Rect2(rect.position + offset, rect.size), ACCENT if pressed else Color(0.18, 0.08, 0.14), INK, 3.0, 8.0)
	if legend.is_empty():
		return
	var font := ThemeDB.fallback_font
	var font_size := 24 if legend.length() == 1 else 18
	var baseline := pos.y + offset.y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(font, Vector2(pos.x - width * 0.5, baseline), legend, HORIZONTAL_ALIGNMENT_CENTER, width,
			font_size, Color.BLACK if pressed else INK)


## Tecla Shift: ancha, con la flecha hueca
func _shift_key(pos: Vector2, pressed: bool) -> void:
	_key(pos, "", pressed, 110.0)
	var p := pos + (Vector2(0, 4) if pressed else Vector2.ZERO)
	var shape := PackedVector2Array([Vector2(0, -13), Vector2(17, 3), Vector2(8, 3), Vector2(8, 13),
			Vector2(-8, 13), Vector2(-8, 3), Vector2(-17, 3), Vector2(0, -13)])
	for i in shape.size():
		shape[i] += p
	draw_polyline(shape, Color.BLACK if pressed else INK, 3.0)


## Mouse con el botón indicado (0 = izquierdo, 2 = derecho): más claro y grande mientras se aprieta
func _mouse(pos: Vector2, button: int, pressed: bool) -> void:
	var icon := CLICK_LEFT if button == 0 else CLICK_RIGHT
	_sprite(icon, pos, 78.0 if pressed else 68.0, false, Color.WHITE if pressed else Color(1, 1, 1, 0.65))


func _arrow(from: Vector2, to: Vector2, color: Color) -> void:
	var dir := (to - from).normalized()
	var side := dir.orthogonal()
	draw_line(from, to - dir * 10.0, color, 5.0)
	draw_colored_polygon(PackedVector2Array([to, to - dir * 14.0 + side * 10.0, to - dir * 14.0 - side * 10.0]), color)


func _floor(y: float, from_x: float = -150.0, to_x: float = 150.0) -> void:
	draw_line(Vector2(from_x, y), Vector2(to_x, y), Color(INK, 0.6), 4.0)


func _platform(center: Vector2, width: float) -> void:
	_box(Rect2(center - Vector2(width * 0.5, 0), Vector2(width, 12)), Color(0.55, 0.4, 0.25), INK, 2.0, 4.0)


func _crosshair(pos: Vector2) -> void:
	draw_arc(pos, 10.0, 0.0, TAU, 20, ACCENT, 2.0)
	draw_line(pos - Vector2(16, 0), pos + Vector2(16, 0), ACCENT, 2.0)
	draw_line(pos - Vector2(0, 16), pos + Vector2(0, 16), ACCENT, 2.0)


func _burst(pos: Vector2, radius: float, color: Color) -> void:
	for i in 8:
		var dir := Vector2.from_angle(TAU * i / 8.0)
		draw_line(pos + dir * radius * 0.4, pos + dir * radius, color, 4.0)


func _cross(pos: Vector2, r: float, color: Color) -> void:
	draw_line(pos + Vector2(-r, -r), pos + Vector2(r, r), color, 6.0)
	draw_line(pos + Vector2(-r, r), pos + Vector2(r, -r), color, 6.0)


func _check(pos: Vector2) -> void:
	draw_polyline(PackedVector2Array([pos + Vector2(-16, 0), pos + Vector2(-4, 13), pos + Vector2(18, -14)]),
			Color(0.35, 0.9, 0.4), 7.0)


func _padlock(pos: Vector2) -> void:
	draw_arc(pos + Vector2(0, -6), 10.0, PI, TAU, 16, INK, 5.0)
	_box(Rect2(pos + Vector2(-16, -6), Vector2(32, 26)), RED, INK, 2.0, 5.0)


func _chick_alive(pos: Vector2, alive: bool) -> void:
	_sprite(CHICK, pos, 46.0, true, Color.WHITE if alive else Color(1, 1, 1, 0.2))
	if not alive:
		_cross(pos, 14.0, RED)


func _heart(pos: Vector2, r: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 32:
		var a := TAU * i / 32.0
		var p := Vector2(16.0 * pow(sin(a), 3.0),
				-(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a)))
		points.append(pos + p * r / 16.0)
	draw_colored_polygon(points, color)


func _star(pos: Vector2, r: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in 10:
		var radius := r if i % 2 == 0 else r * 0.45
		points.append(pos + Vector2.from_angle(TAU * i / 10.0 - PI * 0.5) * radius)
	draw_colored_polygon(points, color)


func _coin(pos: Vector2) -> void:
	draw_circle(pos, 12.0, ACCENT)
	draw_arc(pos, 7.0, 0.0, TAU, 20, Color(0.6, 0.35, 0.0), 2.0)
