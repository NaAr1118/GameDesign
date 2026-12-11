extends Node2D
## 프로토타입 메인 씬. 게임 콘셉트가 정해지면 교체된다.
## 기획: design/systems/prototype.md

const SPEED := 300.0

@onready var player: ColorRect = $Player
@onready var build_label: Label = $UI/BuildLabel


func _ready() -> void:
	build_label.text = BuildInfo.read()


func _process(delta: float) -> void:
	var dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	player.position = clamp_to_view(player.position + dir * SPEED * delta, player.size)


func clamp_to_view(pos: Vector2, size: Vector2) -> Vector2:
	var view := get_viewport_rect().size
	return pos.clamp(Vector2.ZERO, view - size)
