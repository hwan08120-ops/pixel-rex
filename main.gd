extends Node2D

# ===== 청크 사이 휴식 거리(픽셀) =====
@export var rest_min_px: float = 550.0
@export var rest_max_px: float = 950.0
@export var speed_up_per_sec: float = 12.0   # 초당 스크롤 속도 증가량
@export var max_speed: float = 1000.0

const OBSTACLE := preload("res://obstacle.tscn")
const BIRD := preload("res://bird.tscn")
const FLOCK := preload("res://flock.tscn")
const TUNNEL := preload("res://tunnel.tscn")
const METEOR := preload("res://meteor.tscn")
const METEOR_MIN_SCORE: float = 150.0   # 이 점수부터 유성 이벤트 시작
const SPAWN_X: float = 1250.0   # 화면 오른쪽 바깥
const GROUND_Y: float = 600.0   # 바닥 윗면

const TIER_MID_SCORE: float = 100.0    # 이 점수부터 중급 청크(새 등장)
const TIER_HARD_SCORE: float = 300.0   # 이 점수부터 고급 청크 (쉬운 청크는 제외됨)

# ===== 낮/밤 전환 =====
const CYCLE_INTERVAL: float = 300.0           # 이 점수마다 낮↔밤 전환
const DAY_COLOR := Color(1.0, 1.0, 1.0)
const NIGHT_COLOR := Color(0.42, 0.47, 0.75)   # 푸른 밤 색조 (곱연산 틴트)

# ===== 패턴 청크 =====
# 청크 = [장애물 종류, 앞 장애물과의 거리(px)] 목록. 첫 항목의 거리는 무시됨.
# 거리가 픽셀 기준이라 게임이 빨라져도 배치 모양은 유지되고, 반응 시간만 줄어듦.
const CHUNKS_EASY: Array = [
	[["cactus", 0.0]],
	[["cactus", 0.0], ["cactus", 700.0]],
]
const CHUNKS_MID: Array = [
	[["bird_low", 0.0]],
	[["bird_mid", 0.0]],
	[["cactus", 0.0], ["cactus", 96.0]],       # 더블 선인장: 긴 점프 한 번
	[["cactus", 0.0], ["bird_mid", 480.0]],    # 점프 → 슬라이드
	[["bird_mid", 0.0], ["cactus", 480.0]],    # 슬라이드 → 점프
	[["bird_low", 0.0], ["cactus", 700.0]],    # 점프 두 번, 여유 있게
	[["tunnel", 0.0]],                          # 새떼 터널: 슬라이드 유지
]
const CHUNKS_HARD: Array = [
	[["cactus", 0.0], ["cactus", 400.0]],                       # 짧은 점프 연타 (점프 컷 활용)
	[["cactus", 0.0], ["cactus", 96.0], ["bird_mid", 480.0]],   # 더블 점프 직후 슬라이드
	[["bird_low", 0.0], ["bird_mid", 420.0]],
	[["cactus", 0.0], ["bird_mid", 420.0], ["cactus", 420.0]],
	[["bird_mid", 0.0], ["bird_low", 420.0]],
	[["bird_wave", 0.0]],                                       # 출렁이는 새: 타이밍 보고 판단
	[["cactus", 0.0], ["bird_wave", 500.0]],
	[["tunnel", 0.0], ["cactus", 520.0]],                       # 터널 탈출 직후 점프
	[["bird_wave", 0.0], ["bird_wave", 550.0]],
]

@onready var spawn_timer: Timer = $SpawnTimer
@onready var score_label: Label = $UI/ScoreLabel
@onready var game_over_label: Label = $UI/GameOverLabel
@onready var title_label: Label = $UI/TitleLabel
@onready var start_label: Label = $UI/StartLabel
@onready var skin_label: Label = $UI/SkinLabel
@onready var mode_label: Label = $UI/ModeLabel
@onready var player: CharacterBody2D = $Player

# ===== 코드 생성 픽셀 UI 패널 (크림색 + 네이비 테두리 9-patch) =====
const PANEL_BORDER := Color(0.16, 0.13, 0.24)
const PANEL_FILL := Color(0.97, 0.94, 0.84, 0.94)

var title_panel: NinePatchRect
var gameover_panel: NinePatchRect
var pause_panel: NinePatchRect
var _panel_tex: ImageTexture

func _make_panel_tex() -> ImageTexture:
	var art := [
		"..########..",
		".#oooooooo#.",
		"#oooooooooo#",
		"#oooooooooo#",
		"#oooooooooo#",
		"#oooooooooo#",
		"#oooooooooo#",
		"#oooooooooo#",
		"#oooooooooo#",
		"#oooooooooo#",
		".#oooooooo#.",
		"..########..",
	]
	var img := Image.create(12, 12, false, Image.FORMAT_RGBA8)
	for y in 12:
		for x in 12:
			match art[y][x]:
				"#": img.set_pixel(x, y, PANEL_BORDER)
				"o": img.set_pixel(x, y, PANEL_FILL)
	img.resize(48, 48, Image.INTERPOLATE_NEAREST)   # 테두리를 4px 두께로 확대
	return ImageTexture.create_from_image(img)

func _add_panel(rect: Rect2) -> NinePatchRect:
	var p := NinePatchRect.new()
	p.texture = _panel_tex
	p.patch_margin_left = 16
	p.patch_margin_top = 16
	p.patch_margin_right = 16
	p.patch_margin_bottom = 16
	p.position = rect.position
	p.size = rect.size
	$UI.add_child(p)
	$UI.move_child(p, 0)   # 라벨들 뒤로
	return p

var fireflies: CPUParticles2D
var demo_cd: float = 2.5   # 타이틀 화면 데모 공룡 스폰 쿨다운
var chunk_queue: Array = []   # 현재 진행 중인 청크의 남은 장애물들
var last_chunk: Array = []    # 직전 청크 (연속 반복 방지용)
var next_milestone: float = 100.0   # 다음 점수 알림음 기준
var is_night: bool = false
var next_cycle: float = CYCLE_INTERVAL   # 다음 낮/밤 전환 점수
var next_meteor: float = METEOR_MIN_SCORE   # 다음 유성 이벤트 점수

func _ready() -> void:
	Game.reset()
	Game.game_over.connect(_on_game_over)
	_panel_tex = _make_panel_tex()
	title_panel = _add_panel(Rect2(216, 130, 720, 350))
	_add_panel(Rect2(800, 10, 340, 68))   # 점수 HUD 칩 (항상 표시)
	gameover_panel = _add_panel(Rect2(246, 168, 660, 356))
	gameover_panel.visible = false
	pause_panel = _add_panel(Rect2(256, 224, 640, 180))
	pause_panel.visible = false
	# 밤 반딧불이 (어둠 레이어 위, UI 아래)
	fireflies = CPUParticles2D.new()
	fireflies.position = Vector2(576, 320)
	fireflies.amount = 20
	fireflies.lifetime = 4.0
	fireflies.emitting = false
	fireflies.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	fireflies.emission_rect_extents = Vector2(576, 260)
	fireflies.gravity = Vector2.ZERO
	fireflies.spread = 180.0
	fireflies.initial_velocity_min = 8.0
	fireflies.initial_velocity_max = 28.0
	fireflies.scale_amount_min = 2.0
	fireflies.scale_amount_max = 3.0
	fireflies.color = Color(1.0, 0.9, 0.45, 0.75)
	$DarknessLayer.add_child(fireflies)
	Game.pause_toggled.connect(func(p: bool):
		$UI/PauseLabel.visible = p
		pause_panel.visible = p)
	spawn_timer.timeout.connect(_spawn_obstacle)
	score_label.text = "HI %05d  %05d" % [Game.hi(), 0]
	_update_skin_label()
	_update_mode_label()
	# 테스트용: "godot -- autostart"로 실행하면 타이틀을 건너뜀 ("chase"로 모드 지정)
	if "chase" in OS.get_cmdline_user_args():
		Game.mode = Game.MODE_CHASE
		_update_mode_label()
	if "autostart" in OS.get_cmdline_user_args():
		_start_game()

func _start_game() -> void:
	Game.started = true
	Game.save_data()
	Sfx.play_bgm()
	title_label.visible = false
	start_label.visible = false
	skin_label.visible = false
	mode_label.visible = false
	$UI/HintLabel.visible = false
	title_panel.visible = false
	get_tree().call_group("demo", "queue_free")   # 데모 공룡 정리
	if Game.mode == Game.MODE_CHASE:
		add_child(preload("res://chaser.gd").new())
	spawn_timer.start(1.2)

func _process(delta: float) -> void:
	# 대기 상태: ←/→로 스킨 선택, 첫 점프 입력이 곧 게임 시작 (+ 첫 점프)
	if not Game.started:
		# 가끔 공룡이 화면을 가로질러 지나가는 데모
		demo_cd -= delta
		if demo_cd <= 0.0:
			demo_cd = randf_range(3.5, 7.0)
			_spawn_demo_dino()
		var dir := 0
		if Input.is_action_just_pressed("skin_next"):
			dir = 1
		elif Input.is_action_just_pressed("skin_prev"):
			dir = -1
		if dir != 0:
			Game.skin_index = wrapi(Game.skin_index + dir, 0, Game.SKINS.size())
			player.apply_skin()
			_update_skin_label()
		if Input.is_action_just_pressed("duck"):
			Game.mode = 1 - Game.mode
			_update_mode_label()
			score_label.text = "HI %05d  %05d" % [Game.hi(), 0]
		if Input.is_action_just_pressed("jump"):
			if Game.is_skin_unlocked(Game.skin_index):
				_start_game()
			else:
				Sfx.play("die")   # 잠긴 스킨으로는 시작 불가
		return

	if not Game.playing:
		return   # 사망 연출 중: 점수/속도/전환 정지

	Game.score += Game.scroll_speed * delta * 0.02
	Game.scroll_speed = minf(Game.scroll_speed + speed_up_per_sec * delta, max_speed)
	score_label.text = "HI %05d  %05d" % [Game.hi(), int(Game.score)]

	if Game.score >= next_milestone:
		Sfx.play("score")
		next_milestone += 100.0
		# 점수 라벨 통통 튀는 연출
		score_label.pivot_offset = Vector2(score_label.size.x, score_label.size.y * 0.5)
		var pop := create_tween()
		pop.tween_property(score_label, "scale", Vector2(1.2, 1.2), 0.08)
		pop.tween_property(score_label, "scale", Vector2.ONE, 0.15)

	if Game.score >= next_meteor:
		next_meteor = Game.score + randf_range(70.0, 130.0)
		var m := METEOR.instantiate()
		m.position = Vector2(SPAWN_X, GROUND_Y - 15.0)
		add_child(m)
		Sfx.play("alarm")
		# 유성 자리 확보: 다음 청크 스폰을 최소 700px 뒤로 밀기
		spawn_timer.start(maxf(spawn_timer.time_left, 700.0 / Game.scroll_speed))

	if Game.score >= next_cycle:
		next_cycle += CYCLE_INTERVAL
		is_night = not is_night
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property($DayNight, "color",
				NIGHT_COLOR if is_night else DAY_COLOR, 1.5)
		# 밤에는 화면 오른쪽이 어둠에 잠겨 장애물이 늦게 보임
		tw.tween_property($DarknessLayer/Darkness, "modulate:a",
				1.0 if is_night else 0.0, 1.5)
		fireflies.emitting = is_night   # 밤에만 반딧불이

func _spawn_obstacle() -> void:
	if chunk_queue.is_empty():
		chunk_queue = _pick_chunk().duplicate()
	var step: Array = chunk_queue.pop_front()
	_spawn_one(step[0])
	if chunk_queue.is_empty():
		# 청크 끝: 다음 청크까지 휴식 거리
		spawn_timer.start(randf_range(rest_min_px, rest_max_px) / Game.scroll_speed)
	else:
		# 청크 내부: 설계된 거리 그대로
		spawn_timer.start(chunk_queue[0][1] / Game.scroll_speed)

func _pick_chunk() -> Array:
	var pool: Array = CHUNKS_EASY.duplicate()
	if Game.score >= TIER_HARD_SCORE:
		pool = CHUNKS_MID + CHUNKS_HARD
	elif Game.score >= TIER_MID_SCORE:
		pool += CHUNKS_MID
	var picked: Array = pool.pick_random()
	if pool.size() > 1 and picked == last_chunk:
		picked = pool[(pool.find(picked) + 1) % pool.size()]
	last_chunk = picked
	return picked

func _spawn_one(type: String) -> void:
	var ob: Area2D
	var y: float
	match type:
		"cactus":
			ob = OBSTACLE.instantiate()
			y = GROUND_Y - 35.0   # 선인장(높이 70): 점프로 회피
		"bird_low":
			ob = BIRD.instantiate()
			y = GROUND_Y - 15.0   # 낮은 새: 점프로 회피
		"bird_wave":
			ob = BIRD.instantiate()
			y = GROUND_Y - 60.0   # 출렁이는 새: 높을 땐 그냥 지나가고 낮을 땐 점프
			ob.bob_amount = 45.0
			ob.bob_speed = randf_range(2.6, 3.6)
		"tunnel":
			ob = TUNNEL.instantiate()
			y = GROUND_Y - 101.0   # 새떼 터널(폭 270): 슬라이드 유지로 통과
		_:
			ob = FLOCK.instantiate()
			y = GROUND_Y - 101.0   # 새 떼(높이 102, 아래 틈 50px): 슬라이드로만 통과
	ob.position = Vector2(SPAWN_X, y)
	add_child(ob)

# 타이틀 화면: 랜덤 공룡이 왼쪽에서 오른쪽으로 달려 지나감
func _spawn_demo_dino() -> void:
	var d := AnimatedSprite2D.new()
	var frames := SpriteFrames.new()
	frames.add_animation("run")
	frames.set_animation_speed("run", 10.0)
	var sheet: Texture2D = load(Game.SKINS.pick_random()["path"])
	for i in range(4, 10):
		var tex := AtlasTexture.new()
		tex.atlas = sheet
		tex.region = Rect2(i * 24, 0, 24, 24)
		frames.add_frame("run", tex)
	d.sprite_frames = frames
	d.scale = Vector2(3, 3)
	d.position = Vector2(-60, 576)
	d.add_to_group("demo")
	add_child(d)
	d.play("run")
	var tw := create_tween()
	tw.tween_property(d, "position:x", 1220.0, randf_range(4.5, 7.0))
	tw.tween_callback(d.queue_free)

func _update_mode_label() -> void:
	mode_label.text = "MODE : %s" % Game.MODE_NAMES[Game.mode]

func _update_skin_label() -> void:
	var s: Dictionary = Game.SKINS[Game.skin_index]
	if Game.is_skin_unlocked(Game.skin_index):
		skin_label.text = "<   %s : %s   >" % [s["name"], s["ability_name"]]
	else:
		skin_label.text = "<   %s - UNLOCK: HI %d   >" % [s["name"], s["unlock"]]

func _on_game_over() -> void:
	Sfx.play("die")
	# 히트스톱: 잠깐 슬로모션 + 화면 흔들림 (UI는 CanvasLayer라 흔들리지 않음)
	Engine.time_scale = 0.05
	for i in 6:
		position = Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))
		await get_tree().create_timer(0.02, true, false, true).timeout
	position = Vector2.ZERO
	Engine.time_scale = 1.0

	# 공룡이 튕겨 날아가는 동안 잠깐 기다렸다가 게임오버 화면
	await get_tree().create_timer(1.2).timeout

	var msg := "G A M E  O V E R\n\nSCORE %d      BEST %d\n\nPRESS SPACE TO RESTART" \
			% [int(Game.score), Game.hi()]
	if Game.new_record:
		msg = "★ NEW RECORD! ★\n" + msg
	game_over_label.text = msg
	var stats := "RUNS %d   ·   TOTAL %d   ·   NEAR MISS %d" \
			% [Game.games_played, Game.total_score, Game.total_near_misses]
	if not Game.last_unlocked.is_empty():
		stats += "\n★ ACHIEVEMENT : %s" % " / ".join(Game.last_unlocked)
	$UI/GameOverStats.text = stats
	$UI/GameOverStats.visible = true
	game_over_label.visible = true
	gameover_panel.visible = true
	get_tree().paused = true
