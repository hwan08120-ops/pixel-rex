extends CharacterBody2D

# ===== 조절 가능한 값들 =====
@export var jump_velocity: float = -560.0   # 최대 점프 높이 약 130px (장애물 70px)
@export var gravity: float = 1200.0
@export var jump_cut_factor: float = 0.45   # 점프 키를 일찍 떼면 상승 속도를 이 비율로 줄임
@export var fast_fall_speed: float = 900.0  # 공중에서 아래 키를 누르면 이 속도로 급강하
@export var coyote_time: float = 0.12      # 바닥 벗어난 후 점프 허용 시간(초)
@export var jump_buffer_time: float = 0.12  # 착지 전 미리 누른 입력 인정 시간(초)
@export var skin: Texture2D                 # 공룡 스프라이트 시트 (24x24 x 24프레임)

# ===== 내부 상태 =====
var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var was_on_floor: bool = false
var is_sliding: bool = false
var air_jump_used: bool = false   # DOUX 이단 점프 사용 여부

@onready var stand_shape: CollisionShape2D = $StandShape
@onready var slide_shape: CollisionShape2D = $SlideShape
@onready var sprite: AnimatedSprite2D = $Sprite

const FRAME_SIZE := 24

var run_dust: CPUParticles2D
var land_dust: CPUParticles2D

func _ready() -> void:
	apply_skin()
	Game.game_over.connect(_on_game_over)
	Game.stumbled.connect(_on_stumbled)
	run_dust = _make_dust(false)
	land_dust = _make_dust(true)

# 체이스 모드: 피격 시 무적 시간 동안 깜빡임
func _on_stumbled() -> void:
	var tw := create_tween().set_loops(4)
	tw.tween_property(sprite, "modulate:a", 0.25, 0.1)
	tw.tween_property(sprite, "modulate:a", 1.0, 0.1)

# 사망: 위로 튕겨 오르며 바닥을 뚫고 화면 밖으로 떨어지는 연출
func _on_game_over() -> void:
	sprite.play("hurt")
	velocity.y = -550.0
	stand_shape.set_deferred("disabled", true)
	slide_shape.set_deferred("disabled", true)

func _make_dust(oneshot: bool) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.position = Vector2(-12, 28)   # 발 뒤쪽
	p.amount = 12 if oneshot else 8
	p.lifetime = 0.35
	p.one_shot = oneshot
	p.emitting = false
	p.direction = Vector2(-1.0, -0.4)
	p.spread = 25.0
	p.gravity = Vector2(0, 220)
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 90.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.color = Color(0.5, 0.58, 0.38, 0.8)   # 풀먼지 색
	add_child(p)
	return p

# 현재 선택된 스킨 시트로 애니메이션 프레임을 다시 구성
func apply_skin() -> void:
	skin = load(Game.SKINS[Game.skin_index]["path"])
	sprite.sprite_frames = _build_frames()
	sprite.play("idle")

# 시트의 프레임 구성: 대기 0-3 / 달리기 4-9 / 킥 10-12 / 피격 13-16 / 전력질주 17-23
func _build_frames() -> SpriteFrames:
	var frames := SpriteFrames.new()
	_add_anim(frames, "idle", range(0, 4), 6.0)
	_add_anim(frames, "run", range(4, 10), 12.0)
	_add_anim(frames, "slide", range(17, 24), 14.0)   # 전력질주: 자세가 낮아 슬라이드로 사용
	_add_anim(frames, "jump", [3], 1.0)
	_add_anim(frames, "hurt", range(13, 17), 10.0)
	return frames

func _add_anim(frames: SpriteFrames, anim_name: String, indices: Array, fps: float) -> void:
	frames.add_animation(anim_name)
	frames.set_animation_speed(anim_name, fps)
	for i in indices:
		var tex := AtlasTexture.new()
		tex.atlas = skin
		tex.region = Rect2(i * FRAME_SIZE, 0, FRAME_SIZE, FRAME_SIZE)
		frames.add_frame(anim_name, tex)

func _physics_process(delta: float) -> void:
	# 0. 사망 후: 조작 불가, 중력만 받으며 날아감 (충돌은 꺼져 있음)
	if not Game.playing:
		run_dust.emitting = false
		velocity.y += gravity * delta
		move_and_slide()
		return

	# 1. 중력 적용 (TARD: 낙하 시 중력 감소 = 체공이 길다)
	var g := gravity
	if Game.skin()["ability"] == "floaty" and velocity.y > 0.0:
		g *= 0.7
	if not is_on_floor():
		velocity.y += g * delta
	else:
		velocity.y = 0
		air_jump_used = false

	# 2. 코요테 타임 갱신
	if is_on_floor():
		coyote_timer = coyote_time
	else:
		coyote_timer -= delta

	# 3. 입력 버퍼 갱신 (점프 키를 누른 순간 타이머 세팅)
	if Input.is_action_just_pressed("jump"):
		jump_buffer_timer = jump_buffer_time
	else:
		jump_buffer_timer -= delta

	# 4. 점프 조건: 버퍼된 입력이 있고, 코요테 타임 안에 있으면 점프
	# 게임 시작 전에는 점프 불가 (시작 입력은 버퍼에 남아 시작 직후 점프로 이어짐)
	if jump_buffer_timer > 0 and coyote_timer > 0 and Game.started:
		velocity.y = jump_velocity
		jump_buffer_timer = 0.0
		coyote_timer = 0.0
		Sfx.play("jump")
	elif jump_buffer_timer > 0 and Game.started and not is_on_floor() \
			and not air_jump_used and Game.skin()["ability"] == "double_jump":
		# DOUX: 공중에서 한 번 더 점프 (조금 약하게)
		velocity.y = jump_velocity * 0.9
		jump_buffer_timer = 0.0
		air_jump_used = true
		Sfx.play("jump")

	# 5. 가변 점프: 상승 중에 키를 떼면 점프를 짧게 끊음
	if Input.is_action_just_released("jump") and velocity.y < 0:
		velocity.y *= jump_cut_factor

	# 6. 슬라이드: 바닥에서 아래 키를 누르는 동안 자세를 낮춤 (충돌박스 60→30)
	var want_slide := Input.is_action_pressed("duck") and is_on_floor()
	if want_slide != is_sliding:
		is_sliding = want_slide
		stand_shape.disabled = is_sliding
		slide_shape.disabled = not is_sliding

	# 7. 급강하: 공중에서 아래 키를 누르면 빠르게 낙하
	if not is_on_floor() and Input.is_action_just_pressed("duck"):
		velocity.y = maxf(velocity.y, fast_fall_speed)

	# 8. 이동 적용
	move_and_slide()

	# 9. 애니메이션 상태 (달리기는 게임 속도에 맞춰 빨라짐)
	if not Game.started:
		sprite.speed_scale = 1.0
		sprite.play("idle")
	else:
		sprite.speed_scale = Game.scroll_speed / Game.BASE_SPEED
		if not is_on_floor():
			sprite.play("jump")
		elif is_sliding:
			sprite.play("slide")
		else:
			sprite.play("run")

	# 10. 먼지: 달리는 동안 지속 방출, 착지 순간 버스트
	run_dust.emitting = is_on_floor() and Game.started
	if is_on_floor() and not was_on_floor and Game.started:
		land_dust.restart()

	was_on_floor = is_on_floor()
