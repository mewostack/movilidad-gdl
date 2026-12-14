extends SceneTree
## Mide el rendimiento del modelo de pasajeros sobre un día completo de la
## Línea 1 con la simulación ferroviaria real (pasos de 100 ms).
##
##   godot --headless --path . -s res://tools/benchmark_passengers.gd
##   godot --headless --path . -s res://tools/benchmark_passengers.gd -- --sizes=0,10000,145000
##
## Para cada tamaño (pasajeros del día laborable; 0 = sólo trenes, como
## referencia) informa el tiempo total del día, el tiempo dedicado a los
## pasajeros, la memoria estática añadida (pico), los grupos activos (pico),
## los grupos creados y los eventos procesados. La memoria sólo es
## comparable entre tamaños si cada uno se mide en un proceso propio
## (--sizes=N): dentro de un proceso, el asignador reutiliza lo liberado.

const BASE_DAILY_TRIPS := 145_000.0


## Adaptador que cronometra el avance de los pasajeros en cada paso.
class TimedAdapter extends RailDemandAdapter:
	var passenger_us := 0

	func on_step(sim: RailSimulation) -> void:
		var t := Time.get_ticks_usec()
		super.on_step(sim)
		passenger_us += Time.get_ticks_usec() - t


func _initialize() -> void:
	var sizes := [0, 10_000, 50_000, 100_000, 145_000]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--sizes="):
			sizes.clear()
			for s in arg.trim_prefix("--sizes=").split(","):
				sizes.append(int(s))
	var net_res := TransportRepository.load_network(AppConfig.TRANSPORT_INDEX_PATH, AppConfig.data_bounds())
	var line := net_res.network.get_line("L1")
	var lines: Array[TransitLine] = [line]
	var rail := RailLine.build(line, AppConfig.create_projection()).rail
	var ops := OperationsRepository.load_config(AppConfig.OPERATIONS_PATH).config
	var demand := DemandRepository.load_scenario(AppConfig.DEMAND_PATH)
	var catalog := VehicleTypeCatalog.load_file(AppConfig.VEHICLE_TYPES_PATH).catalog
	var vehicle := catalog.get_type(ops.vehicle_type_id)

	print("Movilidad GDL · rendimiento del modelo de pasajeros (día laborable, L1)")
	print("Godot %s · %s · %d núcleos" % [Engine.get_version_info().string, OS.get_processor_name(), OS.get_processor_count()])
	if not OS.get_cmdline_user_args().has("--no-header"):
		print("")
		print("| Pasajeros objetivo | Generados | Día completo (s) | Pasajeros (s) | Memoria (MiB) | Grupos pico | Grupos creados | Eventos |")
		print("|---:|---:|---:|---:|---:|---:|---:|---:|")

	for target: int in sizes:
		var mem0 := OS.get_static_memory_usage()
		var t0 := Time.get_ticks_usec()
		if target <= 0:
			# Referencia: sólo trenes.
			var plain := RailSimulation.new(rail, ops)
			var peak := 0
			for hh in range(6, 25, 2):
				plain.run_until(mini(hh * SimTime.MS_PER_HOUR, SimTime.MS_PER_DAY - SimulationClock.STEP_MS))
				peak = maxi(peak, OS.get_static_memory_usage() - mem0)
			print("| sólo trenes | — | %.1f | — | %.2f | — | — | — |" % [(Time.get_ticks_usec() - t0) / 1e6, peak / 1048576.0])
			continue
		var cfg := demand.config.duplicate_config()
		cfg.intensity = target / BASE_DAILY_TRIPS
		var sim := RailSimulation.new(rail, ops)
		var ps := PassengerSimulation.new(ServiceNetwork.from_lines(lines), demand.scenario, cfg)
		var adapter := TimedAdapter.new(ps, sim, vehicle)
		var peak_mem := 0
		var h := 6
		while h <= 24:
			sim.run_until(mini(h * SimTime.MS_PER_HOUR, SimTime.MS_PER_DAY - SimulationClock.STEP_MS))
			peak_mem = maxi(peak_mem, OS.get_static_memory_usage() - mem0)
			h += 2
		var total_s := (Time.get_ticks_usec() - t0) / 1e6
		assert(ps.conservation_gap() == 0)
		print("| %d | %d | %.1f | %.2f | %.2f | %d | %d | %d |" % [target, ps.generated_total(), total_s,
			adapter.passenger_us / 1e6, peak_mem / 1048576.0, ps.store.peak_alive_cohorts,
			ps.store.cohorts_created, ps.events_processed])
		sim.remove_listener(adapter)
	quit()
