extends RefCounted

## A mission-local policy. Never modify the shared WaveScript resources.
enum Mode { CLASSIC, ADAPTIVE, CHALLENGE, ENDLESS }

var mode: Mode = Mode.CLASSIC
var clean_streak: int = 0
var early_streak: int = 0
var breaches: int = 0
var delay_scale: float = 1.0


func configure(modifiers: PackedStringArray, arguments: PackedStringArray) -> void:
	mode = Mode.CLASSIC
	for option: String in modifiers + arguments:
		match option:
			"waves_adaptive", "--waves=adaptive": mode = Mode.ADAPTIVE
			"waves_challenge", "--waves=challenge": mode = Mode.CHALLENGE
			"waves_endless", "--waves=endless": mode = Mode.ENDLESS
			"waves_classic", "--waves=classic": mode = Mode.CLASSIC
	clean_streak = 0
	early_streak = 0
	breaches = 0
	delay_scale = 1.0


func script_number(wave: int, count: int) -> int:
	if mode == Mode.ENDLESS and count > 0 and wave > count:
		return 1 + (wave - 1) % count
	return wave


func finish_wave(forced: bool) -> void:
	clean_streak = mini(3, clean_streak + 1) if breaches == 0 and not forced else 0
	if clean_streak == 0:
		early_streak = 0
	if mode == Mode.ADAPTIVE:
		# Ease pressure immediately after a breach. Ramp back in small steps.
		delay_scale = 1.0 + minf(0.2, 0.08 * breaches) if breaches > 0 else 1.0 - 0.04 * clean_streak
	breaches = 0


func delay(authored: float, wave: int) -> float:
	match mode:
		Mode.CHALLENGE: return authored * 0.85
		Mode.ENDLESS: return authored * maxf(0.65, 1.0 - 0.015 * (wave - 1))
		Mode.ADAPTIVE: return authored * delay_scale
	return authored


func preview_early_multiplier() -> float:
	if mode == Mode.CLASSIC:
		return 1.0
	return 1.0 + 0.1 * mini(clean_streak, early_streak + 1)


func early_multiplier(called: bool) -> float:
	var bonus: float = preview_early_multiplier() if called else 1.0
	early_streak = mini(clean_streak, early_streak + 1) if called else 0
	return bonus
