class_name DataLoader
extends RefCounted
## Loads JSON balance config and map definitions from res://data/.

const DEFAULT_BALANCE_PATH: String = "res://data/balance.json"
const DEFAULT_MAPS_DIR: String = "res://data/maps"


static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("DataLoader: file not found: %s" % path)
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var parser := JSON.new()
	var err: Error = parser.parse(text)
	if err != OK:
		push_error("DataLoader: JSON parse error in %s line %d: %s" % [path, parser.get_error_line(), parser.get_error_message()])
		return {}
	if not (parser.data is Dictionary):
		push_error("DataLoader: root JSON must be a Dictionary in %s" % path)
		return {}
	return parser.data as Dictionary


static func load_balance(path: String = DEFAULT_BALANCE_PATH) -> BalanceConfig:
	var data: Dictionary = load_json(path)
	if data.is_empty():
		return BalanceConfig.new()
	return BalanceConfig.from_dict(data)


static func load_map(path: String) -> MapDefinition:
	var data: Dictionary = load_json(path)
	if data.is_empty():
		return null
	return MapDefinition.from_dict(data)


static func list_maps(dir_path: String = DEFAULT_MAPS_DIR) -> Array[String]:
	var paths: Array[String] = []
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return paths
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			paths.append(dir_path.path_join(fname))
		fname = dir.get_next()
	dir.list_dir_end()
	paths.sort()
	return paths
