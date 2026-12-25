extends RefCounted

const BOARD := Color(0.81, 0.82, 0.83)
const INK := Color(0.17, 0.17, 0.17)
const COPPER := Color(1, 0.72, 0.41)
const MINT := Color(0.44, 0.87, 0.77)

enum Face { CAPTION, PIN, TITLE, KIND }
const STRENGTH := {
	Face.CAPTION: 0.25,
	Face.PIN: 0.52,
	Face.TITLE: 0.60,
	Face.KIND: 0.47,
}
static var _fonts: Dictionary = {}


static func font(target: Control, face := Face.CAPTION) -> Font:
	if _fonts.has(face):
		return _fonts[face]
	var base := target.get_theme_default_font()
	if face == Face.KIND:
		var mono := FontVariation.new()
		mono.base_font = preload("res://fonts/IBMPlexMono-Regular.ttf")
		mono.fallbacks = [base]
		base = mono
	_fonts[face] = _weighted_font(base, STRENGTH[face])
	return _fonts[face]


static func _weighted_font(base: Font, strength: float) -> Font:
	var variation := FontVariation.new()
	variation.base_font = base
	variation.variation_embolden = strength
	# FontVariation only applies its weight to the primary face.
	for fallback in base.fallbacks:
		variation.fallbacks.append(_weighted_font(fallback, strength))
	return variation


static func box(fill: Color, radius: int, border := Color.TRANSPARENT, width := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.set_corner_radius_all(radius)
	style.border_color = border
	style.set_border_width_all(width)
	style.anti_aliasing_size = 0.9
	return style


static func key_width(target: Control, key: String) -> float:
	var keys := font(target, Face.PIN)
	return maxf(22, ceilf(keys.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x) + 12)


static func draw_key(target: Control, key: String, rect: Rect2, ink: Color) -> void:
	var border := Color(ink, 0.42 if ink == MINT else 0.24)
	target.draw_style_box(box(Color(ink, 0.08), 4, border, 1), rect)
	target.draw_string(font(target, Face.PIN), rect.position + Vector2(0, 14), key,
			HORIZONTAL_ALIGNMENT_CENTER, rect.size.x, 11, ink)
