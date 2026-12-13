class_name SimTime
extends RefCounted
## Utilidades de tiempo de simulación. Todo el tiempo interno se expresa en
## milisegundos enteros (determinista y sin errores de redondeo acumulados).

const MS_PER_SECOND := 1000
const MS_PER_MINUTE := 60 * MS_PER_SECOND
const MS_PER_HOUR := 60 * MS_PER_MINUTE
const MS_PER_DAY := 24 * MS_PER_HOUR

const WEEKDAYS := ["dom", "lun", "mar", "mié", "jue", "vie", "sáb"]
const MONTHS := ["ene", "feb", "mar", "abr", "may", "jun", "jul", "ago", "sep", "oct", "nov", "dic"]


## "HH:MM" o "HH:MM:SS" -> ms desde medianoche; -1 si el formato es inválido.
static func parse_clock(text: String) -> int:
	var parts := text.strip_edges().split(":")
	if parts.size() < 2 or parts.size() > 3:
		return -1
	var values: Array[int] = []
	for p in parts:
		if not p.is_valid_int():
			return -1
		values.append(p.to_int())
	var h := values[0]
	var m := values[1]
	var s := values[2] if values.size() == 3 else 0
	if h < 0 or h > 23 or m < 0 or m > 59 or s < 0 or s > 59:
		return -1
	return h * MS_PER_HOUR + m * MS_PER_MINUTE + s * MS_PER_SECOND


## ms desde medianoche -> "HH:MM:SS".
static func format_hms(time_ms: int) -> String:
	var t := posmod(time_ms, MS_PER_DAY) / MS_PER_SECOND
	return "%02d:%02d:%02d" % [t / 3600, (t / 60) % 60, t % 60]


## ms desde medianoche -> "HH:MM".
static func format_hm(time_ms: int) -> String:
	var t := posmod(time_ms, MS_PER_DAY) / MS_PER_MINUTE
	return "%02d:%02d" % [t / 60, t % 60]


## Duración en segundos -> "m:ss" (o "h:mm:ss" si supera una hora).
static func format_duration(seconds: float) -> String:
	var s := int(round(seconds))
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]


## Valida una fecha "AAAA-MM-DD".
static func is_valid_date(text: String) -> bool:
	var parts := text.split("-")
	if parts.size() != 3 or not (parts[0].is_valid_int() and parts[1].is_valid_int() and parts[2].is_valid_int()):
		return false
	var y := parts[0].to_int()
	var m := parts[1].to_int()
	var d := parts[2].to_int()
	if m < 1 or m > 12 or d < 1:
		return false
	var days_in_month := [31, 29 if (y % 4 == 0 and y % 100 != 0) or y % 400 == 0 else 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
	return d <= days_in_month[m - 1]


## Fecha "AAAA-MM-DD" desplazada `days` días.
static func add_days(date: String, days: int) -> String:
	var parts := date.split("-")
	var unix := Time.get_unix_time_from_datetime_dict({"year": parts[0].to_int(), "month": parts[1].to_int(), "day": parts[2].to_int(), "hour": 12, "minute": 0, "second": 0})
	var d := Time.get_datetime_dict_from_unix_time(unix + days * 86400)
	return "%04d-%02d-%02d" % [d.year, d.month, d.day]


## "2027-01-04" -> "lun 4 ene 2027".
static func format_date(date: String) -> String:
	var parts := date.split("-")
	var unix := Time.get_unix_time_from_datetime_dict({"year": parts[0].to_int(), "month": parts[1].to_int(), "day": parts[2].to_int(), "hour": 12, "minute": 0, "second": 0})
	var d := Time.get_datetime_dict_from_unix_time(unix)
	return "%s %d %s %d" % [WEEKDAYS[d.weekday], d.day, MONTHS[d.month - 1], d.year]
