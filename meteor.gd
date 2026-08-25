extends Area2D

# 유성 경보 이벤트: 경고 마커(!)가 세계와 함께 흘러오다가,
# 화면 중간에 도달하면 유성이 급락해 바위 장애물이 됨 (점프로 회피)

const PLAYER_X: float = 150.0
const REACTION_TIME: float = 0.8   # 착지 후 플레이어에게 보장되는 반응 시간(초)
const FALL_TIME: float = 0.32
const FALL_FROM: float = -680.0  # 화면 위 바깥에서 시작

const ROCK_ART: Array = [
	"....######....",
	"..#########...",
	".###########..",
	"#############.",
	"##############",
	"##############",
	".############.",
	".############.",
	"..##########..",
	"...########...",
]
const ROCK_COLOR := Color(0.3, 0.26, 0.3)

const MARK_ART: Array = [
	"..####..",
	"..####..",
	"..####..",
	"..####..",
	"..####..",
	"..####..",
	"..####..",
	"..####..",
	"..####..",
	"........",
	"..####..",
	"..####..",
	"..####..",
]
const MARK_COLOR := Color(0.9, 0.3, 0.15)

enum State { WARNING, FALLING, LANDED }
var state: int = State.WARNING
var _t: float = 0.0
var _fall_t: float = 0.0

@onready var marker: Sprite2D = $Marker
@onready var rock: Sprite2D = $Rock
@onready var col: CollisionShape2D = $CollisionShape2D

var dust: CPUParticles2D

func _ready() -> void:
	body_entered.connect(func(_b: Node2D): Game.player_hit(self))
	marker.texture = _make_texture(MARK_ART, MARK_COLOR)
	rock.texture = _make_texture(ROCK_ART, ROCK_COLOR)
	dust = CPUParticles2D.new()
	dust.position = Vector2(0, 10)
	dust.amount = 16
	dust.lifetime = 0.4
	dust.one_shot = true
	dust.emitting = false
	dust.spread = 80.0
	dust.direction = Vector2(0, -1)
	dust.gravity = Vector2(0, 300)
	dust.initial_velocity_min = 80.0
	dust.initial_velocity_max = 160.0
	dust.scale_amount_min = 2.0
	dust.scale_amount_max = 5.0
	dust.color = Color(0.5, 0.45, 0.42, 0.9)
	add_child(dust)

func _physics_process(delta: float) -> void:
	if not Game.playing:
		return   # 사망 연출 중 정지
	position.x -= Game.scroll_speed * delta
	if position.x < -250.0:
		queue_free()

	match state:
		State.WARNING:
			_t += delta
			marker.visible = fmod(_t * 5.0, 1.0) < 0.6   # 깜빡임
			# 착지점이 플레이어로부터 '반응시간 × 속도'만큼 떨어지도록,
			# 낙하 중 흘러갈 거리(FALL_TIME × 속도)까지 미리 보정해서 낙하 시작
			if position.x <= PLAYER_X + (REACTION_TIME + FALL_TIME) * Game.scroll_speed:
				state = State.FALLING
				marker.visible = false
				rock.visible = true
				col.set_deferred("disabled", false)
		State.FALLING:
			_fall_t += delta
			var k := minf(_fall_t / FALL_TIME, 1.0)
			var y := FALL_FROM * (1.0 - k * k)   # 가속 낙하
			rock.position.y = y
			col.position.y = y
			if k >= 1.0:
				state = State.LANDED
				Sfx.play("impact")
				dust.restart()

func _make_texture(rows: Array, color: Color) -> ImageTexture:
	var h := rows.size()
	var w: int = rows[0].length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			if rows[y][x] == "#":
				img.set_pixel(x, y, color)
	return ImageTexture.create_from_image(img)
