class_name GameState
extends RefCounted
## Состояние партии: дни и часы, сон, бег, приседания, подтягивания,
## разовый дебаф грузоподъёмности и сохранение прогресса между запусками.
## Все методы и поля статические: состояние переживает смену сцен.

const SAVE_PATH := "user://dno_save.cfg"
const MINUTES_PER_REAL_SECOND := 1.0
const MINUTES_PER_DAY := 1440.0
const START_MINUTES := 8.0 * 60.0
const SLEEP_MINUTES := 480.0
const SLEEP_FOOD_LOSS_RATIO := 0.25
const SLEEP_DRAIN_PER_GAME_MINUTE := 1.0 / 840.0  # 14 игровых часов бодрствования
const SLEEPY_THRESHOLD := 0.2
const GROGGY_MINUTES := 120.0  # 2 игровых часа после сна
const GROGGY_REGEN_MULTIPLIER := 0.5  # вдвое медленнее восстанавливается стамина
const SLEEPY_RUN_SPEED_MULTIPLIER := 0.88  # сонный бежит заметно медленнее
const SLEEPY_STAMINA_DRAIN_MULTIPLIER := 1.35  # и тратит стамину быстрее
const FATIGUE_LIFT_PENALTY := 0.35  # забитые мышцы снижают силу подъёма до -35%
const FATIGUE_STAMINA_MAX_PENALTY := 0.35  # усталость входит в показатель стамины: запас сил до -35%
const FATIGUE_STAMINA_REGEN_PENALTY := 0.35  # и восстановление стамины медленнее до -35%
const WEAK_THRESHOLD := 0.15

const RUN_MAX_BONUS := 0.15
const RUN_PROGRESS_PER_SECOND := 0.0007
const RUN_PROGRESS_PER_METER := 0.0004

const PULLUP_TARGETS := [1, 3, 5, 8, 10, 12, 15]
const PULLUP_TAIL_STEP := 5
const ARM_ATTEMPT_XP := 0.10
const ARM_SUCCESS_XP := 0.20
const ARM_STAMINA_XP := 1.2
const ARM_FATIGUE_PER_ATTEMPT := 0.05
const ARM_FATIGUE_PER_STAMINA := 0.9
const FIRST_TRAINING_MIN_STAMINA := 0.05

const GRIP_DEBUFF_FACTOR := 0.25  # -75% к грузоподъёмности
const GRIP_TRAINING_BONUS := 0.30  # +30% к базовой грузоподъёмности после восстановления

const DEFAULT_FOOD := 0.85
const DEFAULT_WATER := 0.8
const DEFAULT_STAMINA := 1.0
const AUTOSAVE_INTERVAL := 15.0

static var session_active := false
static var ephemeral := false
static var save_enabled := false

static var day := 1
static var minutes := START_MINUTES
static var sleep_stat := 1.0
static var groggy_minutes := 0.0
static var run_progress := 0.0
static var run_distance_m := 0.0
static var run_time_s := 0.0
static var squats_total := 0
static var pullup_level := 0
static var arm_training_xp := 0.0
static var arm_attempts := 0
static var arm_stamina_spent := 0.0
static var arm_fatigue := 0.0
static var first_training_done := false
static var grip_debuff_stage := 0  # 0 — нет, 1 — только после тренировки, 2 — остался после 1-го сна
static var lift_bonus_mult := 0.0
static var player_food := DEFAULT_FOOD
static var player_water := DEFAULT_WATER
static var player_stamina := DEFAULT_STAMINA

static var _initialized := false
static var _autosave_elapsed := 0.0


static func _is_headless() -> bool:
	# В --headless-тестах не читаем и не пишем пользовательское сохранение.
	var args := OS.get_cmdline_args()
	return DisplayServer.get_name() == "headless" or OS.has_feature("headless") \
		or args.has("--headless") or OS.get_cmdline_user_args().has("--headless")


static func _ensure_init() -> void:
	if _initialized:
		return
	_reset_values()
	_initialized = true
	ephemeral = true


static func _reset_values() -> void:
	day = 1
	minutes = START_MINUTES
	sleep_stat = 1.0
	groggy_minutes = 0.0
	run_progress = 0.0
	run_distance_m = 0.0
	run_time_s = 0.0
	squats_total = 0
	pullup_level = 0
	arm_training_xp = 0.0
	arm_attempts = 0
	arm_stamina_spent = 0.0
	arm_fatigue = 0.0
	first_training_done = false
	grip_debuff_stage = 0
	lift_bonus_mult = 0.0
	player_food = DEFAULT_FOOD
	player_water = DEFAULT_WATER
	player_stamina = DEFAULT_STAMINA
	_autosave_elapsed = 0.0


## Новая игра: полный сброс прогресса и удаление сохранения.
static func begin_new_game(use_disk: bool = true) -> void:
	_reset_values()
	_initialized = true
	session_active = true
	var disk := use_disk and not _is_headless()
	save_enabled = disk
	ephemeral = not disk
	if disk:
		delete_save()


## Продолжить игру: загрузить сохранение, если оно есть, иначе начать с нуля.
static func begin_continue(use_disk: bool = true) -> void:
	_reset_values()
	_initialized = true
	session_active = true
	var disk := use_disk and not _is_headless()
	save_enabled = disk
	ephemeral = not disk
	if disk and FileAccess.file_exists(SAVE_PATH):
		load_from_file(SAVE_PATH)


static func _add_minutes(game_minutes: float) -> void:
	minutes += game_minutes
	while minutes >= MINUTES_PER_DAY:
		minutes -= MINUTES_PER_DAY
		day += 1


## Игровое время идёт по реальному: 1 секунда = 1 игровая минута.
static func tick(delta: float) -> void:
	_ensure_init()
	if delta <= 0.0:
		return
	var game_minutes := delta * MINUTES_PER_REAL_SECOND
	_add_minutes(game_minutes)
	sleep_stat = clampf(sleep_stat - game_minutes * SLEEP_DRAIN_PER_GAME_MINUTE, 0.0, 1.0)
	if groggy_minutes > 0.0:
		groggy_minutes = maxf(groggy_minutes - game_minutes, 0.0)
	if session_active and save_enabled and not ephemeral:
		_autosave_elapsed += delta
		if _autosave_elapsed >= AUTOSAVE_INTERVAL:
			_autosave_elapsed = 0.0
			save_to_file(SAVE_PATH)


## Прогресс бега растёт и от времени, и от пройденной дистанции.
static func add_running(delta: float, distance_m: float) -> void:
	_ensure_init()
	var d := maxf(delta, 0.0)
	var dist := maxf(distance_m, 0.0)
	run_time_s += d
	run_distance_m += dist
	run_progress = clampf(
		run_progress + d * RUN_PROGRESS_PER_SECOND + dist * RUN_PROGRESS_PER_METER,
		0.0,
		1.0
	)


static func get_run_speed_multiplier() -> float:
	_ensure_init()
	var mult := 1.0 + RUN_MAX_BONUS * clampf(run_progress, 0.0, 1.0)
	if is_sleepy():
		mult *= SLEEPY_RUN_SPEED_MULTIPLIER
	return mult


static func register_squat() -> void:
	_ensure_init()
	squats_total += 1


## Обновить сохранённые показатели игрока (вызывается из player.gd каждый кадр).
static func sync_player(food_value: float, water_value: float, stamina_value: float) -> void:
	_ensure_init()
	player_food = clampf(food_value, 0.0, 1.0)
	player_water = clampf(water_value, 0.0, 1.0)
	player_stamina = clampf(stamina_value, 0.0, 1.0)


static func apply_to_player(player: Node) -> void:
	_ensure_init()
	if player != null and player.has_method("apply_state_resources"):
		player.apply_state_resources(player_food, player_water, player_stamina)


# --- Сон и самочувствие ---

static func is_sleepy() -> bool:
	_ensure_init()
	return groggy_minutes > 0.0 or sleep_stat < SLEEPY_THRESHOLD


static func get_stamina_regen_multiplier() -> float:
	_ensure_init()
	var mult := GROGGY_REGEN_MULTIPLIER if is_sleepy() else 1.0
	mult *= 1.0 - FATIGUE_STAMINA_REGEN_PENALTY * clampf(arm_fatigue, 0.0, 1.0)
	return mult


static func get_stamina_drain_multiplier() -> float:
	_ensure_init()
	return SLEEPY_STAMINA_DRAIN_MULTIPLIER if is_sleepy() else 1.0


## Усталость мышц теперь часть показателя стамины: снижает её максимальный запас.
static func get_fatigue_max_stamina_multiplier() -> float:
	_ensure_init()
	return 1.0 - FATIGUE_STAMINA_MAX_PENALTY * clampf(arm_fatigue, 0.0, 1.0)


## Общий прогресс силы (0..1) для HUD-кольца «Сила».
static func get_strength_ratio() -> float:
	_ensure_init()
	var levels := float(PULLUP_TARGETS.size())
	return clampf((float(pullup_level) + get_pullup_progress_ratio()) / levels, 0.0, 1.0)


static func get_condition_text() -> String:
	_ensure_init()
	if groggy_minutes > 0.0:
		return "Сонный (после сна)"
	if sleep_stat < SLEEPY_THRESHOLD:
		return "Сонный (не выспался)"
	return "Бодрый"


static func get_clock_text() -> String:
	_ensure_init()
	var total_min := int(floor(minutes)) % int(MINUTES_PER_DAY)
	var hh := int(total_min / 60)
	var mm := total_min % 60
	return "День %d · %02d:%02d" % [day, hh, mm]


## Сон 8 часов: еда и вода -25%, стамина восстанавливается, сон = 100%.
## После сна — дебаф «Сонный» на 2 игровых часа. Возвращает итоги для интерфейса/тестов.
static func sleep(player: Node = null) -> Dictionary:
	_ensure_init()
	var result := {
		"pullup_advanced": false,
		"lift_bonus_gained": false,
		"level_before": pullup_level,
		"target_before": get_pullup_target(),
		"target_after": get_pullup_target(),
	}
	_add_minutes(SLEEP_MINUTES)
	player_food = clampf(player_food * (1.0 - SLEEP_FOOD_LOSS_RATIO), 0.0, 1.0)
	player_water = clampf(player_water * (1.0 - SLEEP_FOOD_LOSS_RATIO), 0.0, 1.0)
	var weak := player_food < WEAK_THRESHOLD or player_water < WEAK_THRESHOLD
	player_stamina = 0.5 if weak else 1.0
	sleep_stat = 1.0
	groggy_minutes = GROGGY_MINUTES

	# Разовый дебаф грузоподъёмности: после тренировки -75%, переживает первый сон,
	# после следующего сна исчезает и даёт постоянный бонус силы.
	if grip_debuff_stage == 1:
		grip_debuff_stage = 2
	elif grip_debuff_stage == 2:
		grip_debuff_stage = 0
		lift_bonus_mult += GRIP_TRAINING_BONUS
		result["lift_bonus_gained"] = true

	# Прогресс подтягиваний засчитывается только после реальной нагрузки.
	if arm_training_xp >= get_pullup_required_xp():
		pullup_level += 1
		arm_training_xp = 0.0
		result["pullup_advanced"] = true
	arm_attempts = 0
	arm_stamina_spent = 0.0
	arm_fatigue = 0.0
	result["target_after"] = get_pullup_target()

	if player != null and player.has_method("apply_sleep_resources"):
		player.apply_sleep_resources(player_food, player_water, player_stamina)
	elif player != null:
		if "food" in player:
			player.food = player_food
		if "water" in player:
			player.water = player_water
		if "stamina" in player:
			player.stamina = player_stamina
	save_game()
	return result


# --- Подтягивания и мышцы ---

static func get_pullup_target() -> int:
	_ensure_init()
	if pullup_level < PULLUP_TARGETS.size():
		return int(PULLUP_TARGETS[pullup_level])
	return int(PULLUP_TARGETS[PULLUP_TARGETS.size() - 1]) + (pullup_level - PULLUP_TARGETS.size() + 1) * PULLUP_TAIL_STEP


## Сколько условного прогресса тренировки нужно набрать до следующего восстановления.
## С каждым уровнем планка растёт быстрее, чем число подтягиваний.
static func get_pullup_required_xp() -> float:
	_ensure_init()
	var target := float(get_pullup_target())
	return 0.35 * pow(target, 1.30) + 0.20 * float(pullup_level)


static func get_pullup_progress_ratio() -> float:
	_ensure_init()
	var req := get_pullup_required_xp()
	if req <= 0.0001:
		return 0.0
	return clampf(arm_training_xp / req, 0.0, 1.0)


## Каждая попытка (успешная или нет) и потраченная на неё стамина идут в прогресс
## и в забитость мышц. Возвращает true, если именно эта попытка впервые включила
## дебаф грузоподъёмности -75%.
static func register_pullup_attempt(success: bool, stamina_spent: float) -> bool:
	_ensure_init()
	var spent := maxf(stamina_spent, 0.0)
	arm_attempts += 1
	arm_stamina_spent += spent
	arm_training_xp += ARM_ATTEMPT_XP + (ARM_SUCCESS_XP if success else 0.0) + spent * ARM_STAMINA_XP
	arm_fatigue = clampf(arm_fatigue + ARM_FATIGUE_PER_ATTEMPT + spent * ARM_FATIGUE_PER_STAMINA, 0.0, 1.0)
	if not first_training_done and spent > 0.001 and arm_stamina_spent >= FIRST_TRAINING_MIN_STAMINA:
		first_training_done = true
		grip_debuff_stage = 1
		return true
	return false


static func get_lift_multiplier() -> float:
	_ensure_init()
	var mult := 1.0 + lift_bonus_mult
	if grip_debuff_stage > 0:
		mult *= GRIP_DEBUFF_FACTOR
	return mult


## Забитые мышцы дополнительно режут грузоподъёмность: при забитости 100% — минус 35%.
static func get_fatigue_lift_multiplier() -> float:
	_ensure_init()
	return 1.0 - FATIGUE_LIFT_PENALTY * clampf(arm_fatigue, 0.0, 1.0)


## Полный множитель грузоподъёмности: дебаф/бонус тренировки + забитость мышц.
static func get_total_lift_multiplier() -> float:
	_ensure_init()
	return get_lift_multiplier() * get_fatigue_lift_multiplier()


# --- Сохранение ---

static func save_game() -> void:
	if not session_active or not save_enabled or ephemeral:
		return
	save_to_file(SAVE_PATH)


static func save_to_file(path: String) -> bool:
	_ensure_init()
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "version", 1)
	cfg.set_value("world", "day", day)
	cfg.set_value("world", "minutes", minutes)
	cfg.set_value("world", "sleep_stat", sleep_stat)
	cfg.set_value("world", "groggy_minutes", groggy_minutes)
	cfg.set_value("player", "food", player_food)
	cfg.set_value("player", "water", player_water)
	cfg.set_value("player", "stamina", player_stamina)
	cfg.set_value("run", "progress", run_progress)
	cfg.set_value("run", "distance_m", run_distance_m)
	cfg.set_value("run", "time_s", run_time_s)
	cfg.set_value("train", "squats_total", squats_total)
	cfg.set_value("train", "pullup_level", pullup_level)
	cfg.set_value("train", "arm_training_xp", arm_training_xp)
	cfg.set_value("train", "arm_attempts", arm_attempts)
	cfg.set_value("train", "arm_stamina_spent", arm_stamina_spent)
	cfg.set_value("train", "arm_fatigue", arm_fatigue)
	cfg.set_value("train", "first_training_done", first_training_done)
	cfg.set_value("train", "grip_debuff_stage", grip_debuff_stage)
	cfg.set_value("train", "lift_bonus_mult", lift_bonus_mult)
	return cfg.save(path) == OK


static func load_from_file(path: String) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	_reset_values()
	_initialized = true
	day = int(cfg.get_value("world", "day", day))
	minutes = float(cfg.get_value("world", "minutes", minutes))
	sleep_stat = clampf(float(cfg.get_value("world", "sleep_stat", sleep_stat)), 0.0, 1.0)
	groggy_minutes = maxf(float(cfg.get_value("world", "groggy_minutes", groggy_minutes)), 0.0)
	player_food = clampf(float(cfg.get_value("player", "food", player_food)), 0.0, 1.0)
	player_water = clampf(float(cfg.get_value("player", "water", player_water)), 0.0, 1.0)
	player_stamina = clampf(float(cfg.get_value("player", "stamina", player_stamina)), 0.0, 1.0)
	run_progress = clampf(float(cfg.get_value("run", "progress", run_progress)), 0.0, 1.0)
	run_distance_m = maxf(float(cfg.get_value("run", "distance_m", run_distance_m)), 0.0)
	run_time_s = maxf(float(cfg.get_value("run", "time_s", run_time_s)), 0.0)
	squats_total = int(cfg.get_value("train", "squats_total", squats_total))
	pullup_level = maxi(int(cfg.get_value("train", "pullup_level", pullup_level)), 0)
	arm_training_xp = maxf(float(cfg.get_value("train", "arm_training_xp", arm_training_xp)), 0.0)
	arm_attempts = maxi(int(cfg.get_value("train", "arm_attempts", arm_attempts)), 0)
	arm_stamina_spent = maxf(float(cfg.get_value("train", "arm_stamina_spent", arm_stamina_spent)), 0.0)
	arm_fatigue = clampf(float(cfg.get_value("train", "arm_fatigue", arm_fatigue)), 0.0, 1.0)
	first_training_done = bool(cfg.get_value("train", "first_training_done", first_training_done))
	grip_debuff_stage = clampi(int(cfg.get_value("train", "grip_debuff_stage", grip_debuff_stage)), 0, 2)
	lift_bonus_mult = maxf(float(cfg.get_value("train", "lift_bonus_mult", lift_bonus_mult)), 0.0)
	day = maxi(day, 1)
	while minutes < 0.0:
		minutes += MINUTES_PER_DAY
	while minutes >= MINUTES_PER_DAY:
		minutes -= MINUTES_PER_DAY
	return true


static func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
