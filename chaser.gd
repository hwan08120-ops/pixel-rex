extends Node2D

# 추격자 (체이스 모드 전용): 서서히 다가오고, 플레이어가 휘청이면 크게 접근,
# 니어미스에 성공하면 밀려남. 플레이어 위치까지 도달하면 게임 오버.

const SHEET := "res://asset/dinoCharactersVersion1.1/sheets/DinoSprites - mort.png"
const FRAME_SIZE := 24
const START_X: float = -80.0
const CATCH_X: float = 100.0            # 여기 도달하면 잡힘
const MIN_X: float = -130.0
const CREEP_SPEED: float = 6.0          # 평상시 초당 접근 속도(px)
const HIT_ADVANCE: float = 65.0         # 휘청일 때 접근량
const NEAR_MISS_RETREAT: float = 45.0   # 니어미스 성공 시 밀려나는 양

var sprite: AnimatedSprite2D
var vignette: TextureRect   # 추격자가 가까울수록 화면 가장자리가 붉어짐
var _heart_cd: float = 0.0

func _ready() -> void:
	position = Vector2(START_X, 555)   # scale 4.5 기준 발이 바닥(600)에 닿는 높이
	sprite = AnimatedSprite2D.new()
	sprite.scale = Vector2(4.5, 4.5)
	var frames := SpriteFrames.new()
	frames.add_animation("run")
	frames.set_animation_speed("run", 12.0)
	var sheet: Texture2D = load(SHEET)
	for i in range(4, 10):
		var tex := AtlasTexture.new()
		tex.atlas = sheet
		tex.region = Rect2(i * FRAME_SIZE, 0, FRAME_SIZE, FRAME_SIZE)
		frames.add_frame("run", tex)
	sprite.sprite_frames = frames
	sprite.play("run")
	add_child(sprite)
	Game.stumbled.connect(func(): position.x = minf(position.x + HIT_ADVANCE, CATCH_X))
	Game.near_missed.connect(func():
		var r := NEAR_MISS_RETREAT
		if Game.skin()["ability"] == "nearmiss2":
			r *= 2.0   # MORT: 추격자 밀어내기 2배
		position.x = maxf(position.x - r, MIN_X))
	# 긴장감 비네트 (UI 아래 레이어)
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.6, 1.0])
	grad.colors = PackedColorArray([Color(0.8, 0.08, 0.08, 0.0), Color(0.8, 0.08, 0.08, 0.55)])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 144
	vignette = TextureRect.new()
	vignette.texture = gt
	vignette.size = Vector2(1152, 648)
	vignette.modulate = Color(1, 1, 1, 0)
	layer.add_child(vignette)
	# 게임오버 화면이 붉게 남지 않도록 비네트 정리
	Game.game_over.connect(func():
		var tw := create_tween()
		tw.tween_property(vignette, "modulate:a", 0.0, 0.6))

func _physics_process(delta: float) -> void:
	if not Game.playing or not Game.started:
		return
	position.x += CREEP_SPEED * delta
	sprite.speed_scale = Game.scroll_speed / Game.BASE_SPEED

	# 접근할수록 비네트가 짙어지고 심장박동이 빨라짐
	var prox := clampf((position.x - (-70.0)) / (CATCH_X - (-70.0)), 0.0, 1.0)
	vignette.modulate.a = prox * prox
	if prox > 0.45:
		_heart_cd -= delta
		if _heart_cd <= 0.0:
			Sfx.play("heart")
			_heart_cd = lerpf(0.9, 0.4, prox)

	if position.x >= CATCH_X:
		Game.trigger_game_over()
