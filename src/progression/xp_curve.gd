class_name XpCurve
extends RefCounted

## XP required to go from `level` to `level + 1`.

static func xp_for_level(level: int) -> int:
	return int(round(10.0 * pow(float(maxi(level, 1)), 1.25)))
