class_name RoomData
extends Resource
## Sala base de la mazmorra: un id, la escena y la lista de oleadas que pueden aparecer en ella.
## Las oleadas se nombran con los mismos ids de WavePool (ej. "oleada0001"): se sortea una al armar el piso.
## Salas normales -> carpeta salas/. Salas especiales (inicio, final, tienda, tesoro) -> salas_especiales/.

@export var id: String = ""
@export_enum("enemigos", "inicio", "final", "tienda", "tesoro") var kind: String = "enemigos"
@export var scene: PackedScene
## Ids de oleada (de WavePool) que pueden salir en esta sala. Vacía = sala sin enemigos.
@export var waves: Array[String] = []
