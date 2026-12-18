extends RefCounted
## Single source of truth for hint inventory, grants, and campaign hint limits.

const STARTER_HINTS := 5
const DAILY_HINT_REWARD := 3
const MAX_HINT_INVENTORY := 20
const REWARDED_AD_HINTS := 2
const WORLD_HINT_REWARD := 5


static func limit_for_level(level_id: int) -> int:
	if level_id <= 50:
		return 2
	if level_id <= 100:
		return 3
	if level_id <= 200:
		return 4
	if level_id <= 300:
		return 5
	if level_id <= 400:
		return 6
	if level_id <= 499:
		return 7
	return 8
