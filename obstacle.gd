extends Area2D

# 스크롤 속도에 더해지는 자체 이동 속도 (새처럼 스스로 나는 장애물용)
@export var extra_speed: float = 0.0
@export var kind: String = "cactus"   # "cactus" / "bird" / "flock" / "tunnel"
@export var bob_amount: float = 0.0   # 상하 출렁임 진폭(px). 0이면 고정
@export var bob_speed: float = 3.0    # 출렁임 속도(rad/s)

var _bob_t: float = 0.0
var _base_y: float = 0.0

# 배경 아트의 전경 식물과 같은 실루엣 스타일의 픽셀 도트 (# = 채움)
const CACTUS_ART: Array = [
	".....##.....",
	"....####....",
	"....####....",
	"....####....",
	"....####..##",
	"....####..##",
	"##..####..##",
	"##..####..##",
	"##..####..##",
	"##..########",
	"##..####....",
	"##..####....",
	"########....",
	"....####....",
	"....####....",
	"....####....",
	"....####....",
	"....####....",
	"....####....",
	"....####....",
	"....####....",
	"....####....",
	"....####....",
	"....####....",
]
const CACTUS_COLOR := Color(0.22, 0.19, 0.35)

const BIRD_ART: Array = [
	"..........##......",
	".........####.....",
	"........#####.....",
	".......######.....",
	"..###############.",
	"#################.",
	"..##############..",
	"....##########....",
	"......######......",
	"..................",
]
const BIRD_COLOR := Color(0.55, 0.22, 0.25)

static var _tex_cache: Dictionary = {}

const PLAYER_X: float = 150.0         # 플레이어 고정 x 위치
const NEAR_MISS_MARGIN: float = 16.0  # 지나는 순간 수직 간격이 이보다 좁으면 보너스
const NEAR_MISS_BONUS: float = 5.0

var _grazed: bool = false   # 아슬하게 스친 적 있나
var _scored: bool = false
var _half: Vector2          # 충돌박스 절반 크기
var _player: CharacterBody2D

func _ready() -> void:
	body_entered.connect(_on_body_entered)
	if not _tex_cache.has(kind):
		match kind:
			"cactus":
				_tex_cache[kind] = _make_texture(CACTUS_ART, CACTUS_COLOR)
			"flock":
				_tex_cache[kind] = _make_texture(_flock_art(), BIRD_COLOR)
			"tunnel":
				_tex_cache[kind] = _make_texture(_tunnel_art(), BIRD_COLOR)
			_:
				_tex_cache[kind] = _make_texture(BIRD_ART, BIRD_COLOR)
	$Visual.texture = _tex_cache[kind]
	_half = ($CollisionShape2D.shape as RectangleShape2D).size * 0.5
	_player = get_parent().get_node_or_null("Player")
	_base_y = position.y
	_bob_t = randf() * TAU   # 출렁임 위상 랜덤

func _physics_process(delta: float) -> void:
	# 세상이 왼쪽으로 흘러가는 방식: 장애물이 왼쪽으로 이동
	if not Game.playing:
		return   # 사망 연출 중에는 정지
	position.x -= (Game.scroll_speed + extra_speed) * delta
	if bob_amount > 0.0:
		_bob_t += delta * bob_speed
		position.y = _base_y + sin(_bob_t) * bob_amount
	if position.x < -200.0:
		queue_free()

	# 니어미스 감지: 수평으로 겹치는 동안 수직 간격이 좁으면 "스침"으로 기록
	if _player and not _grazed and absf(position.x - PLAYER_X) < _half.x + 22.0:
		var p_top := _player.position.y - (0.0 if _player.is_sliding else 30.0)
		var p_bot := _player.position.y + 30.0
		var gap := maxf((position.y - _half.y) - p_bot, p_top - (position.y + _half.y))
		if gap >= 0.0 and gap < NEAR_MISS_MARGIN:
			_grazed = true

	# 부딪히지 않고 완전히 지나갔으면 보너스 지급
	if _grazed and not _scored and position.x < PLAYER_X - 80.0:
		_scored = true
		var bonus := NEAR_MISS_BONUS
		if Game.skin()["ability"] == "nearmiss2":
			bonus *= 2.0   # MORT: 니어미스 보너스 2배
		Game.score += bonus
		Sfx.play("nearmiss")
		Game.near_missed.emit()
		_spawn_bonus_label(bonus)

func _on_body_entered(_body: Node2D) -> void:
	Game.player_hit(self)

# 보너스 라벨이 떠오르며 사라지는 연출
func _spawn_bonus_label(amount: float) -> void:
	var lbl := Label.new()
	lbl.text = "+%d" % int(amount)
	lbl.add_theme_font_size_override("font_size", 26)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.75, 0.2))
	lbl.position = position + Vector2(-12.0, -70.0)
	get_parent().add_child(lbl)
	var tw := lbl.create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 40.0, 0.6)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.6)
	tw.chain().tween_callback(lbl.queue_free)

# 새 떼: 새 세 마리를 세로로 쌓음 (점프로 못 넘고 슬라이드로만 통과)
static func _flock_art() -> Array:
	var gap := ["..................", ".................."]
	return BIRD_ART + gap + BIRD_ART + gap + BIRD_ART

# 새떼 터널: 새 떼를 가로로 5칸 이어붙임 (슬라이드를 유지한 채 통과해야 함)
static func _tunnel_art() -> Array:
	var rows: Array = []
	for row in _flock_art():
		rows.append(row.repeat(5))
	return rows

func _make_texture(rows: Array, color: Color) -> ImageTexture:
	var h := rows.size()
	var w: int = rows[0].length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			if rows[y][x] == "#":
				img.set_pixel(x, y, color)
	return ImageTexture.create_from_image(img)
