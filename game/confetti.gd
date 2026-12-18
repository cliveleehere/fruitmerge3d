extends Node3D
## A big burst of confetti when two watermelons merge and vanish, the rarest
## thing in the game: a blast out of the spot where they met, and a shower over
## the whole cart.
##
## CPUParticles3D, as GPU particles are limited in the Compatibility renderer.
## Each piece is a small coloured card that spins as it falls; they shrink away
## at the end rather than fading, so they need no transparency (and no sorting).

const COLORS := [
	Color(0.95, 0.2, 0.25), Color(1.0, 0.75, 0.1), Color(0.3, 0.8, 0.3),
	Color(0.2, 0.55, 1.0), Color(1.0, 0.45, 0.75), Color(1.0, 0.55, 0.15),
	Color(0.65, 0.35, 0.95),
]
## Seconds a piece lasts. The node frees itself once the last is gone.
const LIFETIME := 3.5

var _card: Mesh
var _colors: Gradient
var _shrink: Curve
static var _warmed := false

static func particle_resources() -> Dictionary:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var card := QuadMesh.new()
	card.size = Vector2(0.07, 0.045)
	card.material = material
	var colors := Gradient.new()
	colors.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	colors.offsets = PackedFloat32Array()
	colors.colors = PackedColorArray()
	for i in COLORS.size():
		colors.add_point(float(i) / COLORS.size(), COLORS[i])
	var shrink := Curve.new()
	shrink.add_point(Vector2(0.0, 1.0))
	shrink.add_point(Vector2(0.85, 1.0))
	shrink.add_point(Vector2(1.0, 0.0))
	return {card = card, colors = colors, shrink = shrink}

func _ready():
	get_tree().node_added.connect(_on_node_added)
	if OS.has_feature("web"):
		return
	_use_resources(particle_resources())
	if not _warmed:
		# Let the opening fruit and cart render before preparing this rare effect.
		await get_tree().create_timer(1.0, false).timeout
		_warm_up()

func _use_resources(resources: Dictionary):
	_card = resources.card
	_colors = resources.colors
	_shrink = resources.shrink

func _on_node_added(node: Node):
	if node is Fruit:
		node.cleared.connect(burst)

## The first confetti would otherwise stall a frame or two while the driver
## prepares its material (see ModelWarmup): draw a few pieces once, hidden
## under the floor, at startup.
func _warm_up():
	var field := PlayField.find(get_tree())
	if field == null:
		return
	var hidden := _make_particles(8)
	hidden.lifetime = 0.2
	add_child(hidden)
	hidden.global_position = Vector3(field.global_position.x, field.world_floor_y() - 0.3, field.global_position.z)
	hidden.emitting = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_warmed = true
	hidden.queue_free()

func burst(at: Vector3):
	if not _card:
		_use_resources(get_meta(&"particles"))
	var blast := _make_particles(120)
	blast.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	blast.emission_sphere_radius = 0.3
	blast.direction = Vector3.UP
	blast.spread = 35.0
	blast.initial_velocity_min = 2.5
	blast.initial_velocity_max = 4.5
	_fire(blast, at)

	# A shower over the whole cart, a moment later, so it rains confetti.
	var field := PlayField.find(get_tree())
	if field == null:
		return
	var shower := _make_particles(100)
	shower.explosiveness = 0.6
	shower.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	shower.emission_box_extents = Vector3(field.half_width * 1.6, 0.1, field.half_width * 1.6)
	shower.direction = Vector3.UP
	shower.spread = 30.0
	shower.initial_velocity_min = 0.2
	shower.initial_velocity_max = 0.8
	await get_tree().create_timer(0.15).timeout
	_fire(shower, field.global_position + Vector3.UP * (field.world_floor_y() + field.height + 1.1))

func _fire(particles: CPUParticles3D, at: Vector3):
	add_child(particles)
	particles.global_position = at
	particles.emitting = true
	await get_tree().create_timer(LIFETIME + 0.5).timeout
	particles.queue_free()

## Light cards in the air. Drag here is a fixed braking amount, not one that
## grows with speed: kept just under gravity, the cards drift down slowly and
## steadily (more than gravity, they hung in the air). Each spins on the way.
func _make_particles(amount: int) -> CPUParticles3D:
	var particles := CPUParticles3D.new()
	particles.mesh = _card
	particles.amount = amount
	particles.lifetime = LIFETIME
	particles.one_shot = true
	particles.explosiveness = 0.95
	particles.randomness = 0.5
	particles.gravity = Vector3(0, -1.4, 0)
	particles.damping_min = 0.9
	particles.damping_max = 1.2
	particles.angle_min = 0.0
	particles.angle_max = 360.0
	particles.angular_velocity_min = -540.0
	particles.angular_velocity_max = 540.0
	particles.scale_amount_min = 0.7
	particles.scale_amount_max = 1.4
	particles.scale_amount_curve = _shrink
	particles.color_initial_ramp = _colors
	particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return particles
