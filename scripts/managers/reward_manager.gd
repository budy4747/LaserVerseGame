extends RefCounted
## Centralizes hint reward configuration, daily grants, and duplicate-safe ad rewards.

const HintConfig = preload("res://scripts/managers/hint_config.gd")
const STARTER_HINTS := HintConfig.STARTER_HINTS
const DAILY_HINT_REWARD := HintConfig.DAILY_HINT_REWARD
const MAX_HINT_INVENTORY := HintConfig.MAX_HINT_INVENTORY
const REWARDED_AD_HINTS := HintConfig.REWARDED_AD_HINTS
const WORLD_HINT_REWARD := HintConfig.WORLD_HINT_REWARD

var _active_session_token := 0
var _reward_pending := false
var _reward_granted_for_session := false


func claim_daily_reward(save_manager, save_path: String = "", date_key: String = "") -> int:
	if save_manager == null:
		return 0
	var granted: int = save_manager.claim_daily_hint_reward(date_key)
	if granted > 0 and not save_path.is_empty():
		save_manager.save(save_path)
	return granted


func begin_rewarded_ad_session() -> int:
	_active_session_token += 1
	_reward_pending = true
	_reward_granted_for_session = false
	return _active_session_token


func is_reward_pending() -> bool:
	return _reward_pending


func cancel_rewarded_ad_session() -> void:
	_reward_pending = false


func grant_rewarded_ad_hints(save_manager, save_path: String = "", session_token: int = -1) -> Dictionary:
	if save_manager == null:
		return {"granted": false, "amount": 0, "balance": 0, "reason": "missing_save_manager"}
	if not _reward_pending or _reward_granted_for_session:
		return {
			"granted": false,
			"amount": 0,
			"balance": save_manager.hint_inventory(),
			"reason": "duplicate_or_inactive_session",
		}
	if session_token > 0 and session_token != _active_session_token:
		return {
			"granted": false,
			"amount": 0,
			"balance": save_manager.hint_inventory(),
			"reason": "stale_session",
		}
	_reward_granted_for_session = true
	_reward_pending = false
	var before: int = save_manager.hint_inventory()
	var after: int = save_manager.add_hints(REWARDED_AD_HINTS)
	if not save_path.is_empty():
		save_manager.save(save_path)
	return {
		"granted": true,
		"amount": maxi(0, after - before),
		"balance": after,
		"reason": "ok",
	}
