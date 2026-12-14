class_name EventQueue
extends RefCounted
## Cola de prioridad de eventos discretos (montículo binario).
##
## Cada evento tiene un instante (ms absolutos), un tipo y dos enteros de
## datos. El orden es total y determinista: instante, después tipo (la
## prioridad de los tipos la fija quien los define) y, por último, el orden
## de inserción. Los datos viven en arreglos empaquetados paralelos: no se
## crea ningún objeto por evento.

## Tipos admitidos por instante (el tipo forma parte de la clave).
const KIND_SLOTS := 16

var _key := PackedInt64Array()   # instante * KIND_SLOTS + tipo
var _seq := PackedInt64Array()
var _a := PackedInt32Array()
var _b := PackedInt32Array()
var _size := 0
var _next_seq := 0

## Último evento extraído con pop().
var popped_time := 0
var popped_kind := 0
var popped_a := 0
var popped_b := 0


func clear() -> void:
	_size = 0
	_next_seq = 0


func size() -> int:
	return _size


func is_empty() -> bool:
	return _size == 0


## Instante del próximo evento (o un valor enorme si la cola está vacía).
func peek_time() -> int:
	return _key[0] / KIND_SLOTS if _size > 0 else 0x7FFFFFFFFFFFFFFF


func push(time_ms: int, kind: int, a: int = 0, b: int = 0) -> void:
	assert(kind >= 0 and kind < KIND_SLOTS)
	if _size == _key.size():
		var cap := maxi(64, _size * 2)
		_key.resize(cap)
		_seq.resize(cap)
		_a.resize(cap)
		_b.resize(cap)
	var key := time_ms * KIND_SLOTS + kind
	var seq := _next_seq
	_next_seq += 1
	# Sube el hueco hasta su sitio y escribe el evento una sola vez.
	var i := _size
	_size += 1
	while i > 0:
		var parent := (i - 1) >> 1
		var pk := _key[parent]
		if pk < key or (pk == key and _seq[parent] < seq):
			break
		_key[i] = pk
		_seq[i] = _seq[parent]
		_a[i] = _a[parent]
		_b[i] = _b[parent]
		i = parent
	_key[i] = key
	_seq[i] = seq
	_a[i] = a
	_b[i] = b


## Extrae el evento más próximo y lo deja en popped_*. Devuelve false si la
## cola está vacía.
func pop() -> bool:
	if _size == 0:
		return false
	popped_time = _key[0] / KIND_SLOTS
	popped_kind = _key[0] % KIND_SLOTS
	popped_a = _a[0]
	popped_b = _b[0]
	_size -= 1
	if _size == 0:
		return true
	var key := _key[_size]
	var seq := _seq[_size]
	var a := _a[_size]
	var b := _b[_size]
	var i := 0
	var half := _size >> 1
	while i < half:
		var child := 2 * i + 1
		var right := child + 1
		if right < _size and (_key[right] < _key[child] or (_key[right] == _key[child] and _seq[right] < _seq[child])):
			child = right
		var ck := _key[child]
		if key < ck or (key == ck and seq < _seq[child]):
			break
		_key[i] = ck
		_seq[i] = _seq[child]
		_a[i] = _a[child]
		_b[i] = _b[child]
		i = child
	_key[i] = key
	_seq[i] = seq
	_a[i] = a
	_b[i] = b
	return true
