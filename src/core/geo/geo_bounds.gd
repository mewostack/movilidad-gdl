class_name GeoBounds
extends RefCounted
## Rectángulo geográfico (lon/lat en grados). Inmutable por convención.

var lon_min: float
var lat_min: float
var lon_max: float
var lat_max: float


func _init(p_lon_min: float, p_lat_min: float, p_lon_max: float, p_lat_max: float) -> void:
	lon_min = p_lon_min
	lat_min = p_lat_min
	lon_max = p_lon_max
	lat_max = p_lat_max


func contains(lon: float, lat: float) -> bool:
	return lon >= lon_min and lon <= lon_max and lat >= lat_min and lat <= lat_max


func _to_string() -> String:
	return "[%.4f, %.4f, %.4f, %.4f]" % [lon_min, lat_min, lon_max, lat_max]
