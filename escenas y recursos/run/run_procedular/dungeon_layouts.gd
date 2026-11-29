class_name DungeonLayouts
extends RefCounted
## Pisos PREDETERMINADOS de la mazmorra (no procedurales). Al empezar una run el DungeonManager
## elige uno al azar. Cada piso es una grilla de texto: la fila de arriba es la de más arriba.
##
##   I = sala de inicio (violeta, abajo)      F = sala final con el altar (violeta, arriba)
##   N = sala normal de enemigos (gris)       T = sala del tesoro (amarilla)
##   S = tienda (marrón)                      . = vacío
##
## Dos salas pegadas en la grilla quedan conectadas (si las dos tienen puerta de ese lado).
## La sala del tesoro solo tiene puerta a la derecha (va a la IZQUIERDA de una sala N) y la tienda
## solo a la izquierda (va a la DERECHA de una sala N). Para sumar un piso, agregá otra lista.
const LAYOUTS := [
	[ # 1
		".F..",
		".N..",
		".NN.",
		"..NS",
		"TNN.",
		".N..",
		".I..",
	],
	[ # 2
		"..F",
		"TNN",
		".N.",
		".NS",
		"NN.",
		"I..",
	],
	[ # 3
		"..F.",
		".NNS",
		".N..",
		"TNN.",
		"..N.",
		"..I.",
	],
	[ # 4
		"F..",
		"N..",
		"NNS",
		".N.",
		"TNN",
		"..I",
	],
	[ # 5
		".F..",
		".N..",
		"TNNS",
		"..NN",
		"...N",
		"...I",
	],
]
