extends RefCounted

const STARTS := [0.0, 1600.0, 3200.0, 4808.0, 6393.0, 7965.0, 9590.0, 11211.0, 12817.0, 14438.0]
const START := 96.0
const EXIT := 15998.0
const END := 16048.0
const FLOOR := 550.0
const SWITCH := Vector2(379.0, 509.0)
const SWITCH_CENTER := 443.0
const SHUTTER := Rect2(521.0, 335.0, 28.0, 215.0)
const APPROACH_CHECKPOINT := 617.0

const BELT := 1
const BELT_TWO := 2
const SPRING := 4
const SPRING_TWO := 8
const DRAFT := 16
const BURST := 32
const BURST_TWO := 64
const GLIDE := 128

# Section-local geometry. The last deck joins the following section at its actual origin.
const SECTIONS := [
	{
		"name": "DRIVE BELT", "reward": "BELT ON / KEEP RUNNING", "color": Color("79cdeb"),
		"decks": [Rect2(0, 550, 1160, 132), Rect2(1262, 550, 0, 132)],
		"marks": [Vector2(1124, 550)], "belts": [Vector2(642, 1126)], "belt_speed": 390.0, "required": BELT,
	},
	{
		"name": "SPRINGWELL", "reward": "SPRING ON / JUMP AT THE COIL", "color": Color("9cd1c1"),
		"decks": [Rect2(0, 550, 800, 132), Rect2(895, 555, 112, 127), Rect2(1080, 550, 0, 132)],
		"marks": [Vector2(717, 550), Vector2(974, 555)],
		"springs": [Vector3(728, 785, 550)], "spring_heights": [900.0], "spring_speed": 385.0, "required": SPRING,
	},
	{
		"name": "BREAKER BANK", "reward": "TEETH RETRACTED / STAY LOW IN THE DRAFT", "color": Color("e49988"),
		"decks": [Rect2(0, 550, 1250, 132), Rect2(1357, 550, 0, 132)],
		"marks": [Vector2(681, 550), Vector2(957, 550), Vector2(1215, 550)],
		"blockers": [Rect2(731, 488, 47, 62), Rect2(1032, 466, 47, 84)],
		"draft": Vector3(711, 1168, 550), "draft_speed": 408.0, "required": DRAFT,
	},
	{
		"name": "AIRLOCK", "reward": "BURST ARMED / SHIFT WHILE AIRBORNE", "color": Color("c9b1ed"),
		"decks": [Rect2(0, 550, 829, 132), Rect2(909, 538, 144, 144), Rect2(1134, 555, 128, 127), Rect2(1353, 550, 0, 132)],
		"marks": [Vector2(783, 550), Vector2(1002, 538), Vector2(1230, 555)],
		"bursts": [Rect2(846, 367, 56, 148)], "burst_time": 0.43, "required": BURST,
	},
	{
		"name": "HIGH CURRENT", "reward": "GLIDE ARMED / HOLD JUMP IN THE CURRENT", "color": Color("f1b87a"),
		"decks": [Rect2(0, 550, 812, 132), Rect2(908, 524, 132, 158), Rect2(1132, 554, 138, 128), Rect2(1390, 550, 0, 132)],
		"marks": [Vector2(770, 550), Vector2(990, 524), Vector2(1232, 554)],
		"glide": Vector2(805, 1310), "glide_speed": 350.0, "required": GLIDE,
	},
	{
		"name": "SPLIT DRIVE", "reward": "JUMP OFF BOTH BELTS TO CARRY SPEED", "color": Color("90d8fa"),
		"decks": [Rect2(0, 550, 815, 132), Rect2(905, 525, 231, 157), Rect2(1234, 550, 0, 132)],
		"marks": [Vector2(770, 550), Vector2(1107, 525)],
		"belts": [Vector2(640, 812), Vector2(905, 1134)], "belt_floor": [550.0, 525.0],
		"belt_speed": 420.0, "belt_carry": 0.30, "required": BELT | BELT_TWO,
	},
	{
		"name": "COIL LADDER", "reward": "JUMP FROM EACH COIL / LAND ON THE HIGH STEP", "color": Color("becb8e"),
		"decks": [Rect2(0, 550, 805, 132), Rect2(894, 536, 130, 146), Rect2(1088, 510, 162, 172), Rect2(1350, 550, 0, 132)],
		"marks": [Vector2(727, 550), Vector2(993, 536), Vector2(1221, 510)],
		"springs": [Vector3(745, 785, 550), Vector3(1136, 1186, 510)],
		"spring_heights": [730.0, 760.0], "spring_speed": 340.0, "required": SPRING | SPRING_TWO,
	},
	{
		"name": "VENT DROP", "reward": "DROP INTO THE VENT / JUMP AT THE FAR LIP", "color": Color("e59a88"),
		"decks": [Rect2(0, 550, 760, 132), Rect2(760, 608, 475, 74), Rect2(1352, 550, 0, 132)],
		"marks": [Vector2(660, 550), Vector2(926, 608), Vector2(1195, 608)],
		"blockers": [Rect2(710, 480, 36, 70), Rect2(997, 537, 43, 71)],
		"draft": Vector3(830, 1217, 608), "nozzle_end": 879.0, "draft_speed": 475.0, "required": DRAFT,
	},
	{
		"name": "ECHO AIRLOCK", "reward": "SHIFT IN BOTH AIRLOCKS / LAND BETWEEN BURSTS", "color": Color("b0a9fa"),
		"decks": [Rect2(0, 550, 782, 132), Rect2(884, 524, 254, 158), Rect2(1228, 550, 0, 132)],
		"marks": [Vector2(743, 550), Vector2(1108, 524)],
		"bursts": [Rect2(810, 320, 58, 192), Rect2(1173, 316, 57, 191)], "burst_time": 0.24, "required": BURST | BURST_TWO,
	},
	{
		"name": "RESONATOR", "reward": "SPRING / HOLD JUMP / SHIFT IN THE AIRLOCK", "color": Color("ffd39b"),
		"decks": [Rect2(0, 550, 825, 132), Rect2(913, 516, 136, 166), Rect2(1137, 563, 144, 119), Rect2(1434, 550, 0, 132)],
		"marks": [Vector2(770, 550), Vector2(1010, 516), Vector2(1252, 563)],
		"springs": [Vector3(738, 794, 550)], "spring_heights": [820.0], "spring_speed": 410.0,
		"glide": Vector2(825, 1340), "glide_speed": 350.0,
		"bursts": [Rect2(1040, 238, 110, 271)], "burst_time": 0.23, "required": SPRING | GLIDE | BURST,
	},
]


static func section_at(x: float) -> int:
	for index in range(STARTS.size() - 1, 0, -1):
		if x >= STARTS[index]:
			return index
	return 0


static func world_rect(index: int, rect: Rect2) -> Rect2:
	return Rect2(rect.position + Vector2(STARTS[index], 0), rect.size)


static func decks(index: int) -> Array[Rect2]:
	var result: Array[Rect2] = []
	var end: float = STARTS[index + 1] if index + 1 < STARTS.size() else END
	for rect: Rect2 in SECTIONS[index].decks:
		if rect.size.x == 0.0:
			rect.size.x = end - float(STARTS[index]) - rect.position.x
		result.append(world_rect(index, rect))
	return result
