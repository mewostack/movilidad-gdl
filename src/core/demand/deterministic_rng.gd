class_name DeterministicRng
extends RefCounted
## Generador pseudoaleatorio determinista y portable (xoshiro128**).
##
## Sólo usa enteros de 32 bits (guardados en enteros de 64 bits) con
## multiplicaciones que no desbordan, de modo que una implementación en Rust
## (u otro lenguaje) produce exactamente la misma secuencia. No depende del
## generador del motor ni del reloj: la misma semilla y el mismo flujo dan
## siempre los mismos números.
##
## Cada estación usa su propio flujo (`stream`), así que la demanda de una
## estación no cambia si cambia la de otra o el orden de los eventos.

const MASK := 0xFFFFFFFF
const _TWO_32 := 4294967296.0
## Umbral entre el método de Knuth y PTRS (Hörmann, 1993) para Poisson.
const POISSON_PTRS_THRESHOLD := 30.0

var _s0 := 0
var _s1 := 0
var _s2 := 0
var _s3 := 0

static var _log_factorial_table := PackedFloat64Array()


func _init(p_seed: int = 1, stream: int = 0) -> void:
	set_seed(p_seed, stream)


## Inicializa el estado a partir de una semilla y un número de flujo.
func set_seed(p_seed: int, stream: int = 0) -> void:
	var sm := (p_seed + _mul32(stream + 1, 0x632BE5AB)) & MASK
	var out := PackedInt64Array()
	for i in 4:
		sm = (sm + 0x9E3779B9) & MASK
		var z := sm
		z = _mul32(z ^ (z >> 16), 0x85EBCA6B)
		z = _mul32(z ^ (z >> 13), 0xC2B2AE35)
		out.append(z ^ (z >> 16))
	_s0 = out[0]
	_s1 = out[1]
	_s2 = out[2]
	_s3 = out[3]
	if (_s0 | _s1 | _s2 | _s3) == 0:
		_s0 = 1


## Siguiente entero sin signo de 32 bits.
func next_u32() -> int:
	var result := _mul32(_rotl((_s1 * 5) & MASK, 7), 9)
	var t := (_s1 << 9) & MASK
	_s2 ^= _s0
	_s3 ^= _s1
	_s1 ^= _s2
	_s0 ^= _s3
	_s2 ^= t
	_s3 = _rotl(_s3, 11)
	return result


## Uniforme en [0, 1).
func randf() -> float:
	return next_u32() / _TWO_32


## Uniforme en (0, 1) (nunca 0: apto para logaritmos).
func randf_open() -> float:
	return (next_u32() + 0.5) / _TWO_32


## Entero uniforme en [0, n).
func randi_below(n: int) -> int:
	if n <= 1:
		return 0
	return int(randf() * n) % n


## Muestra de una distribución de Poisson de media `lam` (exacta).
func poisson(lam: float) -> int:
	if lam <= 0.0:
		return 0
	if lam < POISSON_PTRS_THRESHOLD:
		var limit := exp(-lam)
		var k := 0
		var p := randf_open()
		while p > limit:
			k += 1
			p *= randf_open()
		return k
	return _poisson_ptrs(lam)


## PTRS: transformación con rechazo (Hörmann, 1993) para medias grandes.
func _poisson_ptrs(lam: float) -> int:
	var slam := sqrt(lam)
	var loglam := log(lam)
	var b := 0.931 + 2.53 * slam
	var a := -0.059 + 0.02483 * b
	var inv_alpha := 1.1239 + 1.1328 / (b - 3.4)
	var vr := 0.9277 - 3.6224 / (b - 2.0)
	while true:
		var u := randf_open() - 0.5
		var v := randf_open()
		var us := 0.5 - absf(u)
		var k := int(floor((2.0 * a / us + b) * u + lam + 0.43))
		if us >= 0.07 and v <= vr:
			return k
		if k < 0 or (us < 0.013 and v > us):
			continue
		if log(v) + log(inv_alpha) - log(a / (us * us) + b) <= -lam + k * loglam - log_factorial(k):
			return k
	return 0


## ln(n!) exacto en tabla hasta 255 y por la serie de Stirling después.
static func log_factorial(n: int) -> float:
	if _log_factorial_table.is_empty():
		_log_factorial_table.resize(256)
		var acc := 0.0
		_log_factorial_table[0] = 0.0
		for i in range(1, 256):
			acc += log(float(i))
			_log_factorial_table[i] = acc
	if n < 256:
		return _log_factorial_table[maxi(n, 0)]
	var x := float(n)
	return x * log(x) - x + 0.5 * log(TAU * x) + 1.0 / (12.0 * x) - 1.0 / (360.0 * x * x * x)


## Producto módulo 2³² sin desbordar enteros de 64 bits.
static func _mul32(a: int, b: int) -> int:
	return ((a * (b & 0xFFFF)) + (((a * (b >> 16)) & 0xFFFF) << 16)) & MASK


static func _rotl(x: int, k: int) -> int:
	return ((x << k) | (x >> (32 - k))) & MASK
