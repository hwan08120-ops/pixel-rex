extends Node

# 오토로드(전역) - 게임 상태를 한 곳에서 관리
signal game_over
signal pause_toggled(paused: bool)
signal stumbled       # 체이스 모드: 장애물에 부딪혀 휘청
signal near_missed    # 니어미스 성공 (체이스 모드에서 추격자를 밀어냄)

enum { MODE_CLASSIC, MODE_CHASE }
const MODE_NAMES: Array = ["CLASSIC", "CHASE"]

const BASE_SPEED: float = 400.0
const SAVE_PATH := "user://highscore.save"

# 스킨: 최고 기록으로 언락, 각자 고유 능력 보유
const SKINS: Array = [
	{"name": "VITA", "path": "res://asset/dinoCharactersVersion1.1/sheets/DinoSprites - vita.png",
		"unlock": 0, "ability": "none", "ability_name": "NORMAL"},
	{"name": "DOUX", "path": "res://asset/dinoCharactersVersion1.1/sheets/DinoSprites - doux.png",
		"unlock": 100, "ability": "double_jump", "ability_name": "DOUBLE JUMP"},
	{"name": "TARD", "path": "res://asset/dinoCharactersVersion1.1/sheets/DinoSprites - tard.png",
		"unlock": 300, "ability": "floaty", "ability_name": "FLOATY FALL"},
	{"name": "MORT", "path": "res://asset/dinoCharactersVersion1.1/sheets/DinoSprites - mort.png",
		"unlock": 500, "ability": "nearmiss2", "ability_name": "NEAR-MISS x2"},
]

const ACHIEVEMENT_NAMES: Array = ["SCORE 500", "NEAR MISS x50", "TOTAL 10000", "CHASE 300"]

var scroll_speed: float = BASE_SPEED
var score: float = 0.0
var playing: bool = true
var started: bool = false     # 첫 점프 입력 전까지는 대기 상태
var user_paused: bool = false  # ESC 일시정지 (게임오버 일시정지와 구분)
var mode: int = MODE_CLASSIC
var high_scores: Array = [0, 0]   # [클래식, 체이스] 모드별 최고 기록
var new_record: bool = false
var skin_index: int = 0
var _invuln_until_msec: int = 0   # 체이스 모드 피격 후 무적 시간

# ===== 누적 통계 / 도전과제 =====
var games_played: int = 0
var total_score: int = 0
var total_near_misses: int = 0
var achievements: int = 0        # 달성 여부 비트마스크
var last_unlocked: Array = []    # 이번 게임오버에 새로 달성한 이름들

# 현재 모드의 최고 기록
func hi() -> int:
	return high_scores[mode]

# 현재 선택된 스킨 정보
func skin() -> Dictionary:
	return SKINS[skin_index]

func _achievement_done(i: int) -> bool:
	match i:
		0: return maxi(high_scores[0], high_scores[1]) >= 500
		1: return total_near_misses >= 50
		2: return total_score >= 10000
		3: return high_scores[MODE_CHASE] >= 300
	return false

var _restart_ready_msec: int = 0   # 사망 직후 점프 연타로 바로 재시작되는 것 방지

func _ready() -> void:
	# 오토로드는 일시정지와 무관하게 돌면서 게임오버 화면의 재시작 입력을 받음
	process_mode = Node.PROCESS_MODE_ALWAYS
	near_missed.connect(func(): total_near_misses += 1)
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		high_scores[0] = f.get_32()
		# 구버전 저장 파일은 뒤쪽 필드가 없을 수 있음
		if f.get_length() >= 8:
			skin_index = clampi(f.get_32(), 0, SKINS.size() - 1)
		if f.get_length() >= 12:
			high_scores[1] = f.get_32()
		if f.get_length() >= 28:
			games_played = f.get_32()
			total_score = f.get_32()
			total_near_misses = f.get_32()
			achievements = f.get_32()
		if not is_skin_unlocked(skin_index):
			skin_index = 0

# 스킨은 두 모드 기록 중 높은 쪽으로 언락
func is_skin_unlocked(i: int) -> bool:
	return maxi(high_scores[0], high_scores[1]) >= SKINS[i]["unlock"]

func save_data() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	f.store_32(high_scores[0])
	f.store_32(skin_index)
	f.store_32(high_scores[1])
	f.store_32(games_played)
	f.store_32(total_score)
	f.store_32(total_near_misses)
	f.store_32(achievements)

# 장애물 피격 처리: 클래식은 즉사, 체이스는 휘청 + 추격자 접근
func player_hit(obstacle: Node) -> void:
	if not playing:
		return
	if mode == MODE_CHASE:
		if Time.get_ticks_msec() < _invuln_until_msec:
			return
		_invuln_until_msec = Time.get_ticks_msec() + 900
		Sfx.play("impact")
		stumbled.emit()
		obstacle.queue_free()   # 부딪힌 장애물은 소멸
	else:
		trigger_game_over()

func _process(_delta: float) -> void:
	# ESC: 플레이 중 일시정지 토글
	if Input.is_action_just_pressed("pause") and started and playing:
		_set_user_paused(not user_paused)
	# 게임오버 화면에서 점프 키로 재시작 (ESC 일시정지 중에는 제외)
	if get_tree().paused and not user_paused \
			and Time.get_ticks_msec() >= _restart_ready_msec \
			and Input.is_action_just_pressed("jump"):
		get_tree().paused = false
		get_tree().reload_current_scene()

func _set_user_paused(p: bool) -> void:
	user_paused = p
	get_tree().paused = p
	Sfx.set_bgm_paused(p)
	pause_toggled.emit(p)

func _notification(what: int) -> void:
	# 창 포커스를 잃으면 자동 일시정지
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			and started and playing and not user_paused:
		_set_user_paused(true)

func reset() -> void:
	scroll_speed = BASE_SPEED
	score = 0.0
	playing = true
	started = false
	user_paused = false
	new_record = false
	_invuln_until_msec = 0

func trigger_game_over() -> void:
	if not playing:
		return
	playing = false
	Sfx.stop_bgm()
	_restart_ready_msec = Time.get_ticks_msec() + 400
	new_record = int(score) > high_scores[mode]
	if new_record:
		high_scores[mode] = int(score)
	# 누적 통계 갱신 + 새 도전과제 확인
	games_played += 1
	total_score += int(score)
	last_unlocked = []
	for i in ACHIEVEMENT_NAMES.size():
		if not (achievements & (1 << i)) and _achievement_done(i):
			achievements |= 1 << i
			last_unlocked.append(ACHIEVEMENT_NAMES[i])
	save_data()
	game_over.emit()
