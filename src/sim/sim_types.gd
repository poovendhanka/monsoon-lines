class_name SimTypes
extends RefCounted
## Core enumeration types shared across the pure Monsoon Lines simulation.

enum TileType {
	SOIL = 0,
	ROCK = 1,
	FIELD = 2,
}

enum ActionKind {
	DIG = -1,
	RAISE = 1,
}

enum PlayerId {
	NONE = 0,
	P1 = 1,
	P2 = 2,
}

enum EventKind {
	ACTION_DIG = 0,
	ACTION_RAISE = 1,
	ACTION_CANCEL = 2,
	RAIN_DROP = 3,
	WATER_MOVE = 4,
	WATER_DRAIN = 5,
	EROSION = 6,
	BUND_STRESS = 7,
	BUND_BREAK = 8,
	FIELD_DRY = 9,
	FIELD_GROW = 10,
	FIELD_HARVEST = 11,
	FIELD_FLOOD = 12,
	WATER_EVAP = 13,
	GAME_OVER = 14,
	FARMER_MOVE = 15,
	FARMER_BLOCKED = 16,
	ACTION_BLOCKED = 17,
}

enum GamePhase {
	PLANNING = 0,
	RESOLVING = 1,
	FINISHED = 2,
}

enum ParityMode {
	ODD_ASC_NESW = 0,
	EVEN_DESC_SWNE = 1,
}


static func tile_type_name(kind: int) -> String:
	match kind:
		TileType.SOIL:
			return "SOIL"
		TileType.ROCK:
			return "ROCK"
		TileType.FIELD:
			return "FIELD"
		_:
			return "UNKNOWN"


static func event_kind_name(kind: int) -> String:
	match kind:
		EventKind.ACTION_DIG:
			return "ACTION_DIG"
		EventKind.ACTION_RAISE:
			return "ACTION_RAISE"
		EventKind.ACTION_CANCEL:
			return "ACTION_CANCEL"
		EventKind.RAIN_DROP:
			return "RAIN_DROP"
		EventKind.WATER_MOVE:
			return "WATER_MOVE"
		EventKind.WATER_DRAIN:
			return "WATER_DRAIN"
		EventKind.EROSION:
			return "EROSION"
		EventKind.BUND_STRESS:
			return "BUND_STRESS"
		EventKind.BUND_BREAK:
			return "BUND_BREAK"
		EventKind.FIELD_DRY:
			return "FIELD_DRY"
		EventKind.FIELD_GROW:
			return "FIELD_GROW"
		EventKind.FIELD_HARVEST:
			return "FIELD_HARVEST"
		EventKind.FIELD_FLOOD:
			return "FIELD_FLOOD"
		EventKind.WATER_EVAP:
			return "WATER_EVAP"
		EventKind.GAME_OVER:
			return "GAME_OVER"
		EventKind.FARMER_MOVE:
			return "FARMER_MOVE"
		EventKind.FARMER_BLOCKED:
			return "FARMER_BLOCKED"
		EventKind.ACTION_BLOCKED:
			return "ACTION_BLOCKED"
		_:
			return "UNKNOWN"
