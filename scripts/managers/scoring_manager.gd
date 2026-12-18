extends RefCounted


static func stars_for_result(won: bool, moves: int, thresholds: Dictionary) -> int:
	if not won:
		return 0
	if moves <= int(thresholds.get("three", 1)):
		return 3
	if moves <= int(thresholds.get("two", 2)):
		return 2
	if moves <= int(thresholds.get("one", 2147483647)):
		return 1
	return 0
