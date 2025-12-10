extends Button

@export var gesture_index: int = -1

signal hovered(index: int)
signal unhovered()
signal chosen(index: int)

@onready var icon_rect: TextureRect = $Icon

var _pending_texture: Texture2D = null

# Color for the outer glow; black border is always drawn separately
var glow_color: Color = Color(0.0, 0.0, 0.0, 0.0)  # fully transparent = no glow

const ICON_PADDING: float = 10.0   # padding so the texture fits comfortably in the circle


func _ready() -> void:
	# Remove default button background / border so only our circle shows
	flat = true
	focus_mode = Control.FOCUS_NONE

	var empty := StyleBoxEmpty.new()
	add_theme_stylebox_override("normal", empty)
	add_theme_stylebox_override("hover", empty)
	add_theme_stylebox_override("pressed", empty)
	add_theme_stylebox_override("disabled", empty)

	# Circular clip shader for the icon
	if icon_rect:
		# Make the icon Rect inset inside the button so it fits the circle better
		icon_rect.anchor_left = 0.0
		icon_rect.anchor_top = 0.0
		icon_rect.anchor_right = 1.0
		icon_rect.anchor_bottom = 1.0
		icon_rect.offset_left = ICON_PADDING
		icon_rect.offset_top = ICON_PADDING
		icon_rect.offset_right = -ICON_PADDING
		icon_rect.offset_bottom = -ICON_PADDING

		icon_rect.expand = true
		icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

		var icon_shader := Shader.new()
		icon_shader.code = """
shader_type canvas_item;

void fragment() {
    vec2 uv = UV;
    vec2 center = vec2(0.5, 0.5);
    float d = distance(uv, center);
    if (d > 0.5) {
        discard;
    }
    COLOR = texture(TEXTURE, uv);
}
"""
		var icon_mat := ShaderMaterial.new()
		icon_mat.shader = icon_shader
		icon_rect.material = icon_mat

		if _pending_texture != null:
			icon_rect.texture = _pending_texture

	mouse_entered.connect(_on_mouse_entered)
	mouse_exited.connect(_on_mouse_exited)
	pressed.connect(_on_pressed)

	set_highlight("none")


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var rect: Rect2 = get_rect()
	var center: Vector2 = rect.size / 2.0

	# Leave some room for glow outside
	var radius: float = min(rect.size.x, rect.size.y) * 0.5 - 8.0
	if radius <= 0.0:
		return

	var has_glow: bool = glow_color.a > 0.0

	var base_width: float
	if has_glow:
		base_width = 6.0  # thicker black border on highlight
	else:
		base_width = 4.0  # normal black border

	var glow_width: float = 7.0

	# 1) Always draw solid black border
	draw_arc(center, radius, 0.0, TAU, 64, Color.BLACK, base_width)

	# 2) Optional outer glow ring
	if has_glow:
		var glow_radius: float = radius + base_width * 0.6
		draw_arc(center, glow_radius, 0.0, TAU, 64, glow_color, glow_width)


func set_icon(tex: Texture2D) -> void:
	_pending_texture = tex
	if icon_rect:
		icon_rect.texture = tex


func _on_mouse_entered() -> void:
	if gesture_index >= 0:
		hovered.emit(gesture_index)


func _on_mouse_exited() -> void:
	unhovered.emit()


func _on_pressed() -> void:
	if gesture_index >= 0:
		chosen.emit(gesture_index)


# Called by GameManager with: "none", "win", "lose", "self"
func set_highlight(mode: String) -> void:
	match mode:
		"win":
			# Green glow
			glow_color = Color(0.0, 1.0, 0.0, 0.9)
		"lose":
			# Red glow
			glow_color = Color(1.0, 0.0, 0.0, 0.9)
		"self":
			# White glow for the hovered one
			glow_color = Color(1.0, 1.0, 1.0, 0.95)
		_:
			# No glow, only black border
			glow_color = Color(0.0, 0.0, 0.0, 0.0)

	queue_redraw()
