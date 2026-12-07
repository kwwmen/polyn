@tool
extends MeshInstance3D

@export var terrain: MeshInstance3D
@export var body_height: float = 1.8
@export var spot: Vector2 = Vector2(0, -12)


func _ready() -> void:
	build()


func build() -> void:
	var cap := CapsuleMesh.new()
	cap.height = body_height
	cap.radius = 0.35
	cap.radial_segments = 6
	cap.rings = 2
	mesh = cap

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("d94f4f")
	mat.roughness = 1.0
	material_override = mat

	if terrain == null:
		terrain = get_parent().get_node_or_null("MeshInstance3D") as MeshInstance3D

	var y := 0.0
	if terrain != null and terrain.has_method("height_at"):
		y = float(terrain.call("height_at", spot.x, spot.y))

	position = Vector3(spot.x, y + body_height * 0.5, spot.y)
