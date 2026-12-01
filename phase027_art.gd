extends RefCounted

const INK := Color("221e32")
const PAPER := Color("f8ecd1")
const BLUE := Color("92e5f4")
const ORANGE := Color("ffd075")
const COLORS := [
	[Color("decaa1"), Color("b98e57"), Color("8e654b")],
	[Color("9bbda9"), Color("498486"), Color("315f66")],
	[Color("d1a8bb"), Color("9b637b"), Color("674b73")],
]


static func backdrop(canvas: CanvasItem, left: float, travel: float, palette_index: int) -> void:
	var palette: Array = COLORS[palette_index]
	var field: Color = palette[0]
	var middle: Color = palette[1]
	var dark: Color = palette[2]
	canvas.draw_rect(Rect2(left, 0, 1154, 720), field)
	for line in range(0, 550, 6):
		canvas.draw_line(Vector2(left, line), Vector2(left + 1152, line), Color(dark, 0.12), 1)
	canvas.draw_circle(Vector2(left + 895 - fposmod(travel * 0.045, 118.0), 209), 118, Color(PAPER, 0.42), true, -1, true)
	var shift := fposmod(travel * 0.19, 236.0)
	for i in range(-1, 7):
		var x := left + i * 236.0 - shift
		var crest := 242.0 + posmod(i, 3) * 23.0
		var outline := PackedVector2Array([Vector2(x - 65, 532), Vector2(x + 3, crest + 70),
			Vector2(x + 75, crest), Vector2(x + 135, crest + 60), Vector2(x + 190, crest - 22), Vector2(x + 292, 532)])
		if palette_index == 1:
			outline = PackedVector2Array([Vector2(x - 65, 528), Vector2(x - 22, 391), Vector2(x + 25, 391),
				Vector2(x + 25, crest), Vector2(x + 111, crest), Vector2(x + 111, crest + 82),
				Vector2(x + 193, crest + 82), Vector2(x + 193, 428), Vector2(x + 292, 528)])
		elif palette_index == 2:
			outline = PackedVector2Array([Vector2(x - 65, 532), Vector2(x + 3, 442), Vector2(x + 45, crest - 31),
				Vector2(x + 107, 417), Vector2(x + 137, crest + 27), Vector2(x + 184, crest - 72), Vector2(x + 292, 532)])
			canvas.draw_line(Vector2(x + 184, crest - 72), Vector2(x + 209, 505), Color(dark, 0.28), 3, true)
		canvas.draw_colored_polygon(outline, Color(middle, 0.43))
		canvas.draw_polyline(outline, Color(dark, 0.35), 2, true)
	var post_shift := fposmod(travel * 0.36, 300.0)
	for i in range(-1, 6):
		var x := left + i * 300.0 - post_shift
		canvas.draw_line(Vector2(x + 96, 530), Vector2(x + 111, 323), Color(dark, 0.48), 6, true)
		canvas.draw_line(Vector2(x + 111, 323), Vector2(x + 169, 273), Color(dark, 0.48), 6, true)
	canvas.draw_rect(Rect2(left, 529, 1152, 191), dark)
	if palette_index == 1:
		for line in range(586, 720, 15):
			var ripple := fposmod(travel * 0.22 + float(line * 2), 78.0)
			for i in range(-1, 16):
				var start := left + i * 78.0 - ripple
				canvas.draw_line(Vector2(start, line), Vector2(start + 51, line), Color(PAPER, 0.27), 2)
	for line in range(540, 720, 8):
		canvas.draw_line(Vector2(left, line), Vector2(left + 1152, line), Color(INK, 0.20), 1)


static func card(canvas: CanvasItem, rect: Rect2, edge: Color) -> void:
	canvas.draw_rect(Rect2(rect.position + Vector2(4, 5), rect.size), Color(INK, 0.42))
	canvas.draw_rect(rect, INK)
	canvas.draw_rect(rect, edge, false, 1.0)
	canvas.draw_rect(Rect2(rect.position, Vector2(4, rect.size.y)), edge)
