class_name TrainUnit
extends RefCounted
## Unidad ferroviaria (tren) y su estado operativo. Datos puros: la lógica
## de transición vive en RailSimulation.

enum State {
	AVAILABLE,  ## Disponible en una terminal, sin viaje asignado (en andén o en cochera).
	RUNNING,    ## En marcha entre dos estaciones.
	DWELLING,   ## Detenido en una estación intermedia (permanencia).
	LAYOVER,    ## Regulación en terminal tras completar un viaje.
}

const STATE_LABELS := {
	State.AVAILABLE: "Disponible en terminal",
	State.RUNNING: "En marcha",
	State.DWELLING: "Detenido en estación",
	State.LAYOVER: "Regulación en terminal",
}

var id: String
var line_id: String
## Número de vagones del tren (composición fija durante el día).
var cars: int = 1
var state: State = State.AVAILABLE
## LineTrack.FORWARD (+1) o LineTrack.BACKWARD (-1).
var direction: int = LineTrack.FORWARD
## Vía (índice en RailLine.tracks) sobre la que está: la de su sentido
## durante un viaje; la de su andén en una terminal.
var track_index: int = 0
## Kilometraje del frente del tren sobre su vía.
var chainage_m: float = 0.0
## Kilometraje al inicio del último paso (para interpolar el dibujo).
var previous_chainage_m: float = 0.0
var speed_mps: float = 0.0
var max_speed_mps: float = 0.0
## Última estación alcanzada (o en la que se encuentra).
var station_index: int = 0
## Estación hacia la que circula (-1 si no está en marcha).
var next_station_index: int = -1
## Terminales del viaje actual (o del último viaje).
var origin_station_id: String = ""
var destination_station_id: String = ""
## Tiempo de permanencia configurado y restante (s).
var dwell_time_s: float = 0.0
var dwell_remaining_s: float = 0.0
var layover_remaining_s: float = 0.0
## Momento (ms del día) desde el que está disponible: orden FIFO en terminal.
var available_since_ms: int = 0
var trips_completed: int = 0
## Identificador del viaje en curso ("" si no tiene).
var trip_id: String = ""
## Andén (índice de vía) que ocupa en una terminal; -1 en cochera o en viaje.
var platform: int = -1
## Andén reservado en la terminal de destino durante la aproximación (-1 si
## aún no tiene).
var reserved_platform: int = -1
## Andén del que salió en el viaje en curso (-1 si salió de cochera).
var origin_platform: int = -1
## Detenido ante una señal en rojo (cantón siguiente ocupado o sin andén
## libre en la terminal).
var held_at_signal: bool = false
## Límite de velocidad vigente sobre el tren (m/s; INF si sólo rige la
## velocidad de crucero).
var speed_limit_mps: float = INF
## Tiempo restante de una retención por incidencia (s).
var incident_remaining_s: float = 0.0
## Primer y último cantón ocupados durante un viaje (de la cola al frente;
## los mantiene RailSimulation).
var rear_block: int = 0
var front_block: int = 0


func _init(p_id: String, p_line_id: String, p_cars: int = 1) -> void:
	id = p_id
	line_id = p_line_id
	cars = p_cars


func state_label() -> String:
	return STATE_LABELS[state]


## Está asignado a un viaje (en marcha o detenido en estación intermedia).
func is_in_trip() -> bool:
	return state == State.RUNNING or state == State.DWELLING


## Disponible en la cochera de una terminal (reserva, no se dibuja).
func is_in_depot() -> bool:
	return state == State.AVAILABLE and platform < 0


## Se dibuja sobre el mapa (las unidades en cochera quedan en reserva).
func is_visible_on_track() -> bool:
	return not is_in_depot()
