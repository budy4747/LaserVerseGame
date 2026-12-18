extends RefCounted
## Produces one solver recommendation and suppresses duplicate charges on an unchanged board.

const PuzzleSolverScript = preload("res://scripts/managers/puzzle_solver.gd")
const HintConfig = preload("res://scripts/managers/hint_config.gd")

const STARTER_HINTS := HintConfig.STARTER_HINTS
const DAILY_HINT_REWARD := HintConfig.DAILY_HINT_REWARD
const MAX_HINT_INVENTORY := HintConfig.MAX_HINT_INVENTORY

var solver = PuzzleSolverScript.new()
var last_delivered_state_key := ""
var solver_requests := 0
var _request_in_flight := false


func is_request_in_flight() -> bool:
	return _request_in_flight


func set_request_in_flight(pending: bool) -> void:
	_request_in_flight = pending


func request_hint(live_level: Dictionary, move_budget: int) -> Dictionary:
	# Make a private snapshot here and again inside the solver boundary. Nothing returned
	# by the solver contains a live object dictionary or a mutable reference into the board.
	var snapshot: Dictionary = live_level.duplicate(true)
	solver_requests += 1
	var recommendation: Dictionary = solver.next_action(snapshot, move_budget)
	if not bool(recommendation.get("ok", false)):
		return recommendation
	recommendation["repeat_state"] = str(recommendation.get("state_key", "")) == last_delivered_state_key
	return recommendation


func mark_delivered(state_key: String) -> void:
	last_delivered_state_key = state_key


func clear_session_state() -> void:
	last_delivered_state_key = ""
	_request_in_flight = false
