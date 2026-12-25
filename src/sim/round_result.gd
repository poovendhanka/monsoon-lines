class_name RoundResult
extends RefCounted
## Output bundle returned by Simulation.resolve_round and Simulation.preview_round.

var state: GameState = null
var events: Array[SimEvent] = []
var finished: bool = false
var winner: int = SimTypes.PlayerId.NONE
var reason: String = ""
var tie_break: String = ""
var outflow_counts: PackedByteArray = PackedByteArray()
var flow_steps: int = 0
var rain_added: int = 0
var drained_this_round: int = 0
var crops_consumed_this_round: int = 0
var evaporated_this_round: int = 0
