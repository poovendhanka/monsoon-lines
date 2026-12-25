class_name SaveManager
extends RefCounted
## Atomic JSON persistence for Monsoon Lines settings, tutorial progress, stats, and active match.

const SCHEMA_VERSION: int = 2
const DEFAULT_SAVE_PATH: String = "user://save_v1.json"
const DEFAULT_TMP_PATH: String = "user://save_v1.tmp"

var save_path: String = DEFAULT_SAVE_PATH
var tmp_path: String = DEFAULT_TMP_PATH

var data: Dictionary = {}
var last_load_recovered: bool = false
var last_backup_path: String = ""
var last_migrated_from_version: int = 0


func _init(p_save_path: String = DEFAULT_SAVE_PATH) -> void:
	save_path = p_save_path
	tmp_path = _derive_tmp_path(p_save_path)
	data = default_data()


static func _derive_tmp_path(path: String) -> String:
	if path.ends_with(".json"):
		return path.substr(0, path.length() - 5) + ".tmp"
	return path + ".tmp"


static func default_settings() -> Dictionary:
	return {
		"sfx_enabled": true,
		"music_enabled": true,
		"haptics_enabled": true,
		"anim_speed": 1,
		"show_height_numerals": false,
		"auto_mask_on_pause": true,
		"camera_sensitivity": 1.0,
	}


static func default_stats() -> Dictionary:
	return {
		"matches_played": 0,
		"matches_won_p1": 0,
		"matches_won_p2": 0,
		"draws": 0,
		"rivers_carved": 0,
		"bunds_broken": 0,
		"crops_harvested": 0,
	}


static func default_data() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"tutorial_completed": [],
		"live_tour_completed": false,
		"first_launch_seen": false,
		"settings": default_settings(),
		"active_match": null,
		"stats": default_stats(),
	}


func load_save() -> Dictionary:
	last_load_recovered = false
	last_backup_path = ""
	last_migrated_from_version = 0
	if not FileAccess.file_exists(save_path):
		data = default_data()
		return data

	var raw_text: String = FileAccess.get_file_as_string(save_path)
	if raw_text.strip_edges() == "":
		_recover_corrupt_file("empty")
		return data

	var parser := JSON.new()
	var err: Error = parser.parse(raw_text)
	if err != OK or not (parser.data is Dictionary):
		_recover_corrupt_file("parse_error")
		return data

	var parsed: Dictionary = parser.data as Dictionary
	var ver: int = int(parsed.get("schema_version", -1))
	if ver == 1:
		# Graceful v1 -> v2 migration: preserve progress, settings, stats; drop v1 mid-match draft.
		data = _sanitize_data(parsed)
		data["active_match"] = null
		data["schema_version"] = SCHEMA_VERSION
		last_migrated_from_version = 1
		return data
	if ver != SCHEMA_VERSION:
		_recover_corrupt_file("schema_mismatch")
		return data

	data = _sanitize_data(parsed)
	return data


func _sanitize_data(raw: Dictionary) -> Dictionary:
	var clean: Dictionary = default_data()

	var tut_raw: Variant = raw.get("tutorial_completed", [])
	var tut_clean: Array[String] = []
	if tut_raw is Array:
		for item: Variant in tut_raw:
			var s: String = str(item)
			if s != "" and not tut_clean.has(s):
				tut_clean.append(s)
	clean["tutorial_completed"] = tut_clean
	clean["live_tour_completed"] = bool(raw.get("live_tour_completed", false))
	clean["first_launch_seen"] = bool(raw.get("first_launch_seen", false))

	var settings_clean: Dictionary = default_settings()
	var settings_raw: Variant = raw.get("settings", {})
	if settings_raw is Dictionary:
		var sr: Dictionary = settings_raw
		for key: String in settings_clean.keys():
			if sr.has(key):
				if key == "anim_speed":
					settings_clean[key] = 2 if int(sr[key]) >= 2 else 1
				elif key == "camera_sensitivity":
					settings_clean[key] = clampf(float(sr[key]), 0.4, 2.0)
				else:
					settings_clean[key] = bool(sr[key])
	clean["settings"] = settings_clean

	var stats_clean: Dictionary = default_stats()
	var stats_raw: Variant = raw.get("stats", {})
	if stats_raw is Dictionary:
		var st: Dictionary = stats_raw
		for key: String in stats_clean.keys():
			if st.has(key):
				stats_clean[key] = maxi(0, int(st[key]))
	clean["stats"] = stats_clean

	var active_raw: Variant = raw.get("active_match", null)
	if active_raw is Dictionary and (active_raw as Dictionary).has("state"):
		clean["active_match"] = (active_raw as Dictionary).duplicate(true)
	else:
		clean["active_match"] = null

	return clean


func _recover_corrupt_file(reason: String) -> void:
	last_load_recovered = true
	var src_abs: String = ProjectSettings.globalize_path(save_path)
	var backup_abs: String = "%s.corrupt_%d" % [src_abs, Time.get_unix_time_from_system()]
	if FileAccess.file_exists(save_path):
		var err: Error = DirAccess.rename_absolute(src_abs, backup_abs)
		if err == OK:
			last_backup_path = backup_abs
		else:
			push_warning("SaveManager: failed to back up corrupt save (%s), err=%d" % [reason, err])
	data = default_data()
	push_warning("SaveManager: recovered from corrupt save (%s) at %s" % [reason, save_path])


func save_now() -> bool:
	var dir_path: String = save_path.get_base_dir()
	var dir_abs: String = ProjectSettings.globalize_path(dir_path)
	if not DirAccess.dir_exists_absolute(dir_abs):
		var mk_err: Error = DirAccess.make_dir_recursive_absolute(dir_abs)
		if mk_err != OK and mk_err != ERR_ALREADY_EXISTS:
			push_error("SaveManager: could not create save dir %s (err=%d)" % [dir_abs, mk_err])
			return false

	var json_text: String = JSON.stringify(data, "\t")
	var f: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_error("SaveManager: could not open tmp save %s (err=%d)" % [tmp_path, FileAccess.get_open_error()])
		return false
	f.store_string(json_text)
	f.flush()
	f.close()

	var tmp_abs: String = ProjectSettings.globalize_path(tmp_path)
	var dst_abs: String = ProjectSettings.globalize_path(save_path)
	# Atomic replace on POSIX; remove destination first only if rename fails (e.g., Windows).
	var ren_err: Error = DirAccess.rename_absolute(tmp_abs, dst_abs)
	if ren_err != OK:
		if FileAccess.file_exists(save_path):
			DirAccess.remove_absolute(dst_abs)
		ren_err = DirAccess.rename_absolute(tmp_abs, dst_abs)
	if ren_err != OK:
		push_error("SaveManager: atomic rename failed %s -> %s (err=%d)" % [tmp_abs, dst_abs, ren_err])
		return false
	return true


func get_setting(key: String, fallback: Variant = null) -> Variant:
	var s: Dictionary = data.get("settings", {})
	return s.get(key, fallback)


func set_setting(key: String, value: Variant, persist: bool = true) -> void:
	if not (data.get("settings", null) is Dictionary):
		data["settings"] = default_settings()
	var s: Dictionary = data["settings"]
	if key == "anim_speed":
		s[key] = 2 if int(value) >= 2 else 1
	else:
		s[key] = value
	if persist:
		save_now()


func get_settings() -> Dictionary:
	return (data.get("settings", default_settings()) as Dictionary).duplicate(true)


func has_active_match() -> bool:
	var m: Variant = data.get("active_match", null)
	return m is Dictionary and (m as Dictionary).has("state")


func get_active_match() -> Dictionary:
	var m: Variant = data.get("active_match", null)
	if m is Dictionary:
		return (m as Dictionary).duplicate(true)
	return {}


func get_active_match_round() -> int:
	if not has_active_match():
		return 0
	var st: Variant = (data["active_match"] as Dictionary).get("state", {})
	if st is Dictionary:
		return int((st as Dictionary).get("round_index", 1))
	return 1


func save_active_match(payload: Dictionary) -> bool:
	data["active_match"] = payload.duplicate(true)
	return save_now()


func clear_active_match() -> bool:
	data["active_match"] = null
	return save_now()


func mark_tutorial_completed(tutorial_id: String) -> void:
	if tutorial_id == "":
		return
	var list: Array = data.get("tutorial_completed", [])
	var typed_list: Array[String] = []
	for item: Variant in list:
		var s: String = str(item)
		if not typed_list.has(s):
			typed_list.append(s)
	if not typed_list.has(tutorial_id):
		typed_list.append(tutorial_id)
	data["tutorial_completed"] = typed_list
	save_now()


func is_tutorial_completed(tutorial_id: String) -> bool:
	var list: Array = data.get("tutorial_completed", [])
	for item: Variant in list:
		if str(item) == tutorial_id:
			return true
	return false


func get_tutorial_completed_count() -> int:
	var list: Array = data.get("tutorial_completed", [])
	return list.size()


func is_live_tour_completed() -> bool:
	return bool(data.get("live_tour_completed", false))


func mark_live_tour_completed() -> void:
	data["live_tour_completed"] = true
	save_now()


func is_first_launch_seen() -> bool:
	return bool(data.get("first_launch_seen", false))


func mark_first_launch_seen() -> void:
	data["first_launch_seen"] = true
	save_now()


func record_match_stats(winner: int, rivers_carved: int, bunds_broken: int, crops_harvested: int) -> void:
	var st: Dictionary = data.get("stats", default_stats())
	st["matches_played"] = int(st.get("matches_played", 0)) + 1
	if winner == SimTypes.PlayerId.P1:
		st["matches_won_p1"] = int(st.get("matches_won_p1", 0)) + 1
	elif winner == SimTypes.PlayerId.P2:
		st["matches_won_p2"] = int(st.get("matches_won_p2", 0)) + 1
	else:
		st["draws"] = int(st.get("draws", 0)) + 1
	st["rivers_carved"] = int(st.get("rivers_carved", 0)) + maxi(0, rivers_carved)
	st["bunds_broken"] = int(st.get("bunds_broken", 0)) + maxi(0, bunds_broken)
	st["crops_harvested"] = int(st.get("crops_harvested", 0)) + maxi(0, crops_harvested)
	data["stats"] = st
	save_now()
