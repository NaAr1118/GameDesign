class_name CollisionFlash
extends Node2D
## 충돌 번쩍임: 하얀 원 하나. 한 번만 그리고 투명도·크기는 트윈으로 바꾼다.
## 기획: design/systems/collision.md

var radius := 20.0


func _draw() -> void:
	draw_circle(Vector2.ZERO, radius, Color(1.0, 1.0, 1.0, 0.85))
	draw_circle(Vector2.ZERO, radius * 0.55, Color(1.0, 1.0, 0.9, 1.0))
