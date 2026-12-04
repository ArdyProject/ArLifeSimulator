extends RefCounted
class_name LeaderboardStore

const LEADERBOARD_PATH := "user://leaderboard.cfg"
const MAX_ENTRIES := 20


static func load_entries() -> Array[Dictionary]:
	var config := ConfigFile.new()
	if config.load(LEADERBOARD_PATH) != OK:
		return []
	var raw: Variant = config.get_value("scores", "entries", [])
	var out: Array[Dictionary] = []
	if raw is Array:
		for item in raw:
			if item is Dictionary:
				out.append(item)
	return _sort_entries(out)


static func record_run(
	player_name: String,
	wave_reached: int,
	waves_cleared: int,
	survival_seconds: float,
	npc_count: int,
	initial_monsters: int
) -> Dictionary:
	var clean_name := player_name.strip_edges().substr(0, 18)
	if clean_name.is_empty():
		clean_name = "Player"

	var entry_id := "%d_%d" % [Time.get_ticks_msec(), randi() % 9999]
	var entry := {
		"id": entry_id,
		"player_name": clean_name,
		"wave_reached": maxi(1, wave_reached),
		"waves_cleared": maxi(0, waves_cleared),
		"survival_seconds": snappedf(maxf(0.0, survival_seconds), 0.1),
		"npc_count": npc_count,
		"initial_monsters": initial_monsters,
		"timestamp": Time.get_unix_time_from_system(),
	}

	var entries := load_entries()
	entries.append(entry)
	entries = _sort_entries(entries)

	var rank := 1
	for i in entries.size():
		if entries[i].get("id", "") == entry_id:
			rank = i + 1
			break

	if entries.size() > MAX_ENTRIES:
		entries.resize(MAX_ENTRIES)

	_save_entries(entries)
	return {"rank": rank, "entry": entry, "entries": entries}


static func clear_all() -> Array[Dictionary]:
	_save_entries([])
	return []


static func _save_entries(entries: Array[Dictionary]) -> void:
	var config := ConfigFile.new()
	config.set_value("scores", "entries", entries)
	config.save(LEADERBOARD_PATH)


static func _sort_entries(entries: Array[Dictionary]) -> Array[Dictionary]:
	var sorted := entries.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var wa := int(a.get("wave_reached", 1))
		var wb := int(b.get("wave_reached", 1))
		if wa != wb:
			return wa > wb
		var sa := float(a.get("survival_seconds", 0.0))
		var sb := float(b.get("survival_seconds", 0.0))
		if not is_equal_approx(sa, sb):
			return sa > sb
		return float(a.get("timestamp", 0.0)) > float(b.get("timestamp", 0.0))
	)
	return sorted
