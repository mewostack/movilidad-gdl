extends TestCase
## Proyección geográfica: precisión, orientación y reversibilidad.

var proj := GeoProjection.new(AppConfig.PROJECTION_ORIGIN_LON, AppConfig.PROJECTION_ORIGIN_LAT)


func test_origin_projects_to_zero() -> void:
	var p := proj.project(AppConfig.PROJECTION_ORIGIN_LON, AppConfig.PROJECTION_ORIGIN_LAT)
	assert_almost_eq(p.x, 0.0, 0.001)
	assert_almost_eq(p.y, 0.0, 0.001)


func test_north_is_up_and_east_is_right() -> void:
	var north := proj.project(AppConfig.PROJECTION_ORIGIN_LON, AppConfig.PROJECTION_ORIGIN_LAT + 0.01)
	var east := proj.project(AppConfig.PROJECTION_ORIGIN_LON + 0.01, AppConfig.PROJECTION_ORIGIN_LAT)
	assert_true(north.y < 0.0, "el norte debe tener y negativa")
	assert_true(east.x > 0.0, "el este debe tener x positiva")


func test_round_trip_is_precise() -> void:
	for ll in [Vector2(-103.350802, 20.735333), Vector2(-103.40086, 20.607384), Vector2(-103.60, 20.40)]:
		var back := proj.unproject(proj.project(ll.x, ll.y))
		assert_almost_eq(back.x, ll.x, 0.00001, "lon")
		assert_almost_eq(back.y, ll.y, 0.00001, "lat")


func test_world_units_are_close_to_meters() -> void:
	# Auditorio -> Periférico Sur (extremos reales de la L1).
	var a := Vector2(-103.350802, 20.735333)
	var b := Vector2(-103.40086, 20.607384)
	var world := proj.project(a.x, a.y).distance_to(proj.project(b.x, b.y))
	var real := GeoProjection.haversine_m(a.x, a.y, b.x, b.y)
	assert_almost_eq(world / real, 1.0, 0.01, "1 unidad ≈ 1 m (error < 1 %)")


func test_haversine_known_distance() -> void:
	# 0.01° de latitud ≈ 1111.95 m.
	assert_almost_eq(GeoProjection.haversine_m(-103.35, 20.0, -103.35, 20.01), 1111.95, 1.0)


func test_project_bbox_is_positive_rect() -> void:
	var r := proj.project_bbox(-103.47, 20.56, -103.24, 20.76)
	assert_true(r.size.x > 0 and r.size.y > 0)
	assert_true(r.has_point(proj.project(-103.35, 20.67)))
