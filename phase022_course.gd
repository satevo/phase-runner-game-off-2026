extends RefCounted

const STARTS := [0.0, 1600.0, 3200.0, 4808.0, 6393.0]
const START := 96.0
const EXIT := 7937.0
const END := 8003.0
const FLOOR := 550.0
const SWITCH := Vector2(379.0, 509.0)
const SWITCH_CENTER := 443.0
const SHUTTER := Rect2(521.0, 335.0, 28.0, 215.0)
const BURST_AREA := Vector2(846.0, 902.0)
const FLOAT_AREA := Vector2(805.0, 1340.0)
const DRAFT_AREA := Vector2(711.0, 1168.0)

# Coordinates are measured from each section entrance. Each mark sits on a real deck.
const SECTIONS := [
	{
		"name": "DRIVE BELT", "reward": "BELT ON / KEEP RUNNING", "color": Color("79cdeb"),
		"decks": [Rect2(0, 550, 1160, 132), Rect2(1262, 550, 338, 132)],
		"marks": [Vector2(1124, 550)], "action": Vector2(642, 1126),
	},
	{
		"name": "SPRINGWELL", "reward": "SPRING ON / JUMP AT THE COIL", "color": Color("9cd1c1"),
		"decks": [Rect2(0, 550, 800, 132), Rect2(895, 555, 112, 127), Rect2(1080, 550, 520, 132)],
		"marks": [Vector2(717, 550), Vector2(974, 555)], "action": Vector2(728, 785),
	},
	{
		"name": "BREAKER BANK", "reward": "TEETH RETRACTED / STAY LOW IN THE DRAFT", "color": Color("e49988"),
		"decks": [Rect2(0, 550, 1250, 132), Rect2(1357, 550, 251, 132)],
		"marks": [Vector2(681, 550), Vector2(957, 550), Vector2(1215, 550)],
		"blockers": [Rect2(731, 488, 47, 62), Rect2(1032, 466, 47, 84)],
	},
	{
		"name": "AIRLOCK", "reward": "BURST ARMED / SHIFT WHILE AIRBORNE", "color": Color("c9b1ed"),
		"decks": [Rect2(0, 550, 829, 132), Rect2(909, 538, 144, 144), Rect2(1134, 555, 128, 127), Rect2(1353, 550, 232, 132)],
		"marks": [Vector2(783, 550), Vector2(1002, 538), Vector2(1230, 555)], "action": BURST_AREA,
	},
	{
		"name": "GRAVITY WELL", "reward": "GLIDE ARMED / HOLD JUMP THROUGH THE FIELD", "color": Color("f1b87a"),
		"decks": [Rect2(0, 550, 812, 132), Rect2(908, 524, 132, 158), Rect2(1132, 554, 138, 128), Rect2(1390, 550, 220, 132)],
		"marks": [Vector2(770, 550), Vector2(990, 524), Vector2(1232, 554)], "action": FLOAT_AREA,
	},
]


static func section_at(x: float) -> int:
	for index in range(STARTS.size() - 1, 0, -1):
		if x >= STARTS[index]:
			return index
	return 0


static func world_rect(index: int, rect: Rect2) -> Rect2:
	return Rect2(rect.position + Vector2(STARTS[index], 0), rect.size)
