extends Node2D

# 대표 이미지(키 아트) 생성용 씬 - 게임 에셋으로 정지 화면을 구성해 1프레임 렌더링
# 사용: godot --path <프로젝트> --write-movie out.png --quit-after 4 res://cover.tscn

const BG := "res://asset/PARALLAX_BACKGROUND_PLAINS/PNG/background_plains-Sheet%d.png"
const ART_SCALE := 3.6
const FEET_Y := 618.0   # 공룡이 서 있는 바닥선

func _ready() -> void:
	# 0. 해상도 대응: 1152x648 기준으로 배치하고 뷰포트 크기에 맞춰 전체를 확대
	scale = Vector2.ONE * (get_viewport_rect().size.x / 1152.0)

	# 1. 패럴랙스 배경 5레이어를 정지 상태로 합성
	for i in range(1, 6):
		var s := Sprite2D.new()
		s.texture = load(BG % i)
		s.centered = false
		s.scale = Vector2(ART_SCALE, ART_SCALE)
		if i == 5:
			s.position.y = 55.0   # 전경 풀은 아래로 (끝이 잘리지 않을 만큼만)
		add_child(s)

	# 2. 장애물 실루엣 (선인장 + 새떼)
	_add_obstacle("cactus", Vector2(88, FEET_Y - 36.0))
	_add_obstacle("cactus", Vector2(1078, FEET_Y - 36.0))
	_add_obstacle("flock", Vector2(940, FEET_Y - 205.0))

	# 3. 공룡 4종을 크게 나란히 (달리기 포즈)
	var xs := [255, 465, 675, 885]
	for i in Game.SKINS.size():
		var d := Sprite2D.new()
		var tex := AtlasTexture.new()
		tex.atlas = load(Game.SKINS[i]["path"])
		tex.region = Rect2((6 + i % 2) * 24, 0, 24, 24)   # 달리기 프레임 (약간씩 다르게)
		d.texture = tex
		d.scale = Vector2(6, 6)
		d.position = Vector2(xs[i], FEET_Y - 72.0)
		add_child(d)

	# 4. 타이틀 + 부제
	_add_text("PIXEL REX", 104, Vector2(0, 96), Color(0.16, 0.13, 0.24), 16)
	_add_text("A ONE-BUTTON PIXEL RUNNER", 34, Vector2(0, 232),
			Color(0.24, 0.2, 0.36), 10)

	# 유튜브 썸네일용 제작자 표기 (godot -- credit 으로 실행할 때만)
	if "credit" in OS.get_cmdline_user_args():
		_add_text("2026년 아현산업정보학교 게임제작과 07번 박주환", 40,
				Vector2(0, 430), Color(0.14, 0.11, 0.22), 12)

func _add_obstacle(kind: String, pos: Vector2) -> void:
	var scene: PackedScene = load("res://flock.tscn" if kind == "flock" else "res://obstacle.tscn")
	var ob := scene.instantiate()
	ob.set_physics_process(false)
	ob.position = pos
	add_child(ob)

func _add_text(txt: String, size: int, pos: Vector2, col: Color, outline: int) -> void:
	var l := Label.new()
	l.text = txt
	l.position = pos
	l.size = Vector2(1152, size + 24)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.92))
	l.add_theme_constant_override("outline_size", outline)
	add_child(l)
