extends Node2D

# 패럴랙스 배경: 뒤(느림) → 앞(빠름) 순서. [텍스처 경로, 스크롤 계수, 세로 오프셋(px)]
# 전경 풀은 아래로 내려서 풀 끝만 바닥 위로 살짝 보이게 함 (플레이 구간을 가리지 않도록)
const LAYERS: Array = [
	["res://asset/PARALLAX_BACKGROUND_PLAINS/PNG/background_plains-Sheet1.png", 0.05, 0.0],   # 하늘/구름
	["res://asset/PARALLAX_BACKGROUND_PLAINS/PNG/background_plains-Sheet2.png", 0.15, 0.0],   # 설산
	["res://asset/PARALLAX_BACKGROUND_PLAINS/PNG/background_plains-Sheet3.png", 0.35, 0.0],   # 먼 언덕
	["res://asset/PARALLAX_BACKGROUND_PLAINS/PNG/background_plains-Sheet4.png", 0.6, 0.0],    # 풀밭
	["res://asset/PARALLAX_BACKGROUND_PLAINS/PNG/background_plains-Sheet5.png", 0.9, 90.0],   # 전경 풀 끝자락
]
const ART_SCALE: float = 3.6           # 320x180 → 1152x648 (창 크기에 정확히 맞음)
const TILE_W: float = 320.0 * ART_SCALE

var _layers: Array = []   # [holder 노드, 스크롤 계수]

func _ready() -> void:
	for layer in LAYERS:
		var tex: Texture2D = load(layer[0])
		var holder := Node2D.new()
		holder.position.y = layer[2]
		add_child(holder)
		# 같은 텍스처 2장을 이어 붙여 끊김 없이 순환
		for i in 2:
			var s := Sprite2D.new()
			s.texture = tex
			s.centered = false
			s.scale = Vector2(ART_SCALE, ART_SCALE)
			s.position.x = i * TILE_W
			holder.add_child(s)
		_layers.append([holder, layer[1]])

func _process(delta: float) -> void:
	if not Game.started or not Game.playing:
		return
	for entry in _layers:
		var holder: Node2D = entry[0]
		holder.position.x = fmod(holder.position.x - Game.scroll_speed * entry[1] * delta, TILE_W)
