class_name WavePool
extends RefCounted
## Lista de oleadas del modo un jugador, separadas por fase. Para agregar una oleada, sumá una línea a la fase en WAVES_BY_PHASE.
##
## Formato de cada oleada:  "id_de_la_oleada": [ ["id_del_enemigo", Vector2(x, y)], ... ]
## La posición es LOCAL a la sala donde se pelea (esquina superior izquierda = (0, 0); el piso
## de la sala principal está en y ≈ 656).
##
## Para sumar un enemigo nuevo: ponelo en ENEMIES (id -> escena) y usá ese id en las oleadas.

## id de enemigo -> escena
const ENEMIES := {
	"cangrejo": "res://escenas y recursos/enemigos/enemigo_cangrejo.tscn",
	"velador": "res://escenas y recursos/enemigos/enemigo_velador.tscn",
	"pollito": "res://escenas y recursos/enemigos/enemigo_pollito.tscn",
	"murcielago": "res://escenas y recursos/enemigos/enemigo_murcielago.tscn",
	"maniqui": "res://escenas y recursos/enemigos/maniqui.tscn",
}

## Oleadas normales de cada fase (cada oleada de la fase se sortea de su lista).
## Clave = número de fase. Si una fase no tiene lista, se usa la última que sí tenga.
const WAVES_BY_PHASE := {
	1: {
		"oleada0001": [["pollito", Vector2(520, 100)], ["pollito", Vector2(720, 100)], ["velador", Vector2(350, 600)], ["velador", Vector2(900, 600)], ],
		"oleada0002": [["pollito", Vector2(420, 380)],["cangrejo", Vector2(320, 680)], ["cangrejo", Vector2(1000, 300)], ["pollito", Vector2(820, 680)],],
		
		"oleada0003": [["cangrejo", Vector2(350, 670)], ["velador", Vector2(800, 450)],["velador", Vector2(450, 450)],["pollito", Vector2(520, 200)],["pollito", Vector2(720, 200)], ],
		"oleada0004": [["pollito", Vector2(380, 670)],["pollito", Vector2(900, 670)],["pollito", Vector2(380, 130)], ["pollito", Vector2(900, 130)],["cangrejo", Vector2(620, 450)] ],
		
		"oleada0005": [["pollito", Vector2(520, 100)], ["pollito", Vector2(720, 100)], 
		["murcielago", Vector2(250, 400)],
		["murcielago", Vector2(900, 400)], 
		["murcielago", Vector2(350, 400)],
		["murcielago", Vector2(1000, 400)], 
		],
	},
	2: {
		"oleada000": [["pollito", Vector2(520, 100)], ["pollito", Vector2(720, 100)], ["velador", Vector2(1000, 300)], ["velador", Vector2(200, 300)], ],
		"oleada00": [["cangrejo", Vector2(150, 600)], ["cangrejo", Vector2(500, 600)],["pollito", Vector2(520, 100)], ["pollito", Vector2(720, 100)], ],
		"oleada0": [["pollito", Vector2(420, 600)],["cangrejo", Vector2(320, 300)], ["cangrejo", Vector2(800, 300)], ["pollito", Vector2(620, 600)],["pollito", Vector2(820, 600)],],
	},
	3: {
		"oleada": [["pollito", Vector2(520, 100)], ["pollito", Vector2(720, 100)], ["velador", Vector2(1000, 300)], ["velador", Vector2(200, 300)], ],
		"olead": [["cangrejo", Vector2(150, 600)], ["cangrejo", Vector2(500, 600)],["pollito", Vector2(520, 100)], ["pollito", Vector2(720, 100)], ],
		"olea": [["pollito", Vector2(420, 600)],["cangrejo", Vector2(320, 300)], ["cangrejo", Vector2(800, 300)], ["pollito", Vector2(620, 600)],["pollito", Vector2(820, 600)],],
	},
}

## PARA EL FUTURO - oleadas especiales: enemigos con efectos random.
## Formato: "id": { "spawns": [ [enemigo, Vector2], ... ], "effects": ["id_efecto", ...] }
## Los efectos se le pasan a cada enemigo con enemy.apply_wave_effect(effect) (si lo tiene).
const SPECIAL_WAVES := {
}


## Oleadas de una fase (si no tiene lista, la de la fase anterior más cercana)
static func waves_for_phase(phase: int) -> Dictionary:
	var p := clampi(phase, 1, 99)
	while p >= 1:
		if WAVES_BY_PHASE.has(p):
			return WAVES_BY_PHASE[p]
		p -= 1
	return {}


## Sortea una oleada de la fase `phase`. Devuelve { "id": String, "spawns": Array, "effects": Array }.
## `exclude_id` evita repetir la oleada anterior (si hay más de una para elegir).
static func pick(rng: RandomNumberGenerator, special: bool = false, exclude_id: String = "", phase: int = 1) -> Dictionary:
	var source: Dictionary = SPECIAL_WAVES if special and not SPECIAL_WAVES.is_empty() else waves_for_phase(phase)
	var ids: Array = source.keys()
	if ids.size() > 1:
		ids.erase(exclude_id)
	if ids.is_empty():
		return {"id": "", "spawns": [], "effects": []}
	var id: String = ids[rng.randi() % ids.size()]
	var entry: Variant = source[id]
	if entry is Dictionary:
		return {"id": id, "spawns": entry.get("spawns", []), "effects": entry.get("effects", [])}
	return {"id": id, "spawns": entry, "effects": []}
