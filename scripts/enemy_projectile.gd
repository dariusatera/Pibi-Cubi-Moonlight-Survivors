class_name EnemyProjectile
extends Area2D
## Proyektil musuh (EnemyShooter): peluru energi lambat yang bisa
## menghindar. Mengenai player (group "player") memberi damage,
## mengenai StaticBody (dinding/prop) langsung hancur.
## Dipanggil setup() SEBELUM masuk tree, lalu ditambahkan ke parent
## yang sama dengan musuh (World) oleh EnemyShooter.

var _velocity := Vector2.ZERO
var _damage := 10
var _life_left := 2.5
var _radius := 9.0
var _color := Color(1.0, 0.45, 0.85)


func setup(pos: Vector2, dir: Vector2, speed: float, damage: int, life: float,
		color: Color, radius: float = 9.0) -> void:
	global_position = pos
	_velocity = dir.normalized() * speed if dir.length() > 0.001 else Vector2.RIGHT * speed
	rotation = _velocity.angle()
	_damage = damage
	_life_left = life
	_radius = radius
	_color = color


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = _radius
	shape_node.shape = circle
	add_child(shape_node)
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	global_position += _velocity * delta
	_life_left -= delta
	if _life_left <= 0.0:
		queue_free()


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player"):
		# take_damage player hanya (amount, from_pos); knockback dihitung player sendiri.
		var from_pos := global_position - _velocity.normalized() * 12.0
		body.call("take_damage", _damage, from_pos)
		queue_free()
	elif body is StaticBody2D:
		queue_free()


func _draw() -> void:
	# Badan sejajar sumbu +X; node sudah dirotasi ke arah gerak di setup().
	var glow := _color
	glow.a = 0.35
	draw_circle(Vector2.ZERO, _radius * 1.6, glow)
	draw_circle(Vector2.ZERO, _radius, _color)
	draw_circle(Vector2(_radius * 0.35, 0.0), _radius * 0.45, Color(1.0, 0.9, 0.97))
