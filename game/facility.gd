extends RefCounted

# Columns are -1 (west), 0 (spine), 1 (east). Each row has two cross
# passages. The alternating north gates prevent a straight sprint to the cot.
const ROOMS := [
	["FREIGHT", "RECEPTION", "TRIAGE"],
	["SWITCHGEAR", "CONTROL", "RECOVERY"],
	["PUMP HALL", "ARCHIVES", "PHARMACY"],
	["MAINTENANCE", "ISOLATION", "SURGERY"],
	["", "NURSERY", ""],
]
const GATES := [[-1, 1], [0], [-1, 1], [0], []]
# Actual portal locations are shared by the walls, signs and floor plan.
const CROSS_OFFSETS := [[-1.7, 1.25], [1.9, -.85], [-.8, 1.85], [1.35, -1.6]]
const NORTH_OFFSETS := [[-1.5, 0, 1.15], [0, 2.15, 0], [1.75, 0, -1.9], [0, -1.45, 0]]
const COT := Vector3(0.0, 0.0, -89.45)
const PICKUP := Vector3(0.0, 0.0, -88.18)
const ENTRY := Vector3(0.0, 0.0, 3.15)
const WIDTH := 16.0
const DEPTH := 14.0
const DOOR := 2.0

var station: Node3D
var entries: Array[Vector3] = []


static func center(col: int, row: int) -> Vector3:
	return Vector3(col * WIDTH, 0, -28 - row * DEPTH)


static func cross_portal(row: int, col: int) -> Vector3:
	return center(col, row) + Vector3(8, 0, CROSS_OFFSETS[row][col + 1])


static func north_portal(row: int, col: int) -> Vector3:
	return center(col, row) + Vector3(NORTH_OFFSETS[row][col + 1], 0, -7)


static func room(pos: Vector3) -> String:
	if pos.z > -11.0:
		return "ENTRY LOCK"
	if pos.z > -21.0:
		return "RELAY ACCESS"
	var row := clampi(floori((-pos.z-21.0)/DEPTH), 0, 4)
	return ROOMS[row][clampi(roundi(pos.x/WIDTH)+1, 0, 2)]


func build(level: Node3D) -> void:
	station = level
	for row in ROOMS.size():
		for col in range(-1, 2):
			var name: String = ROOMS[row][col+1]
			if name.is_empty():
				continue
			var p := center(col, row)
			station.section = 4 + row*3 + col+1
			station.box(p+Vector3.DOWN*.17, Vector3(16,.34,14), station.floor_material, true)
			station.box(p+Vector3.UP*3.85, Vector3(16,.3,14), station.wall, true)
			# Each shared wall and doorway is built exactly once.
			if row == 0 and col != 0:
				wall(p+Vector3.BACK*7, 8, false, false)
			wall(p+Vector3.FORWARD*7, 8, false, col in GATES[row], NORTH_OFFSETS[row][col+1] if col in GATES[row] else 0.0)
			if col == -1 or row == 4:
				wall(p+Vector3.LEFT*8, 7, true, false)
			var passage := col < 1 and row < 4
			wall(p+Vector3.RIGHT*8, 7, true, passage, CROSS_OFFSETS[row][col+1] if passage else 0.0)
			if col in GATES[row]:
				signboard(north_portal(row,col), 0.0, ROOMS[row+1][col+1], name)
			if col < 1 and row < 4:
				signboard(cross_portal(row,col), -PI/2, ROOMS[row][col+2], name)
			interior(p, row, col, name)
			for offset in [Vector3(-6.45,0,0),Vector3(6.45,0,0),Vector3(0,0,4.95),Vector3(0,0,-4.95)]:
				if (row != 4 or offset.z >= 0) and station.paths.walkable(p + offset):
					entries.append(p + offset)
	station.section = -1
	station = null


func wall(p: Vector3, half: float, along_z: bool, opening: bool, shift := 0.0) -> void:
	var axis := Vector3.BACK if along_z else Vector3.RIGHT
	var inset := DOOR if opening else 0.0
	for side in [-1.0,1.0]:
		var middle: Vector3 = p + axis * (shift + side * (half+inset))*.5
		var length: float = half-inset-side*shift
		var size := Vector3(.23,3.7,length) if along_z else Vector3(length,3.7,.23)
		station.box(middle+Vector3.UP*1.85, size, station.wall, true)
		size += Vector3(.042,0,0) if along_z else Vector3(0,0,.042)
		size.y = .78
		station.box(middle+Vector3.UP*.63, size, station.stripe)
		size.y = .066
		station.box(middle+Vector3.UP*1.1, size, station.ochre)
		size.y = .195
		station.box(middle+Vector3.UP*.1, size, station.black)
	if opening:
		frame(p + axis*shift, along_z)


func frame(p: Vector3, along_z: bool) -> void:
	var axis := Vector3.BACK if along_z else Vector3.RIGHT
	for side in [-1.0,1.0]:
		var post: Vector3 = p + axis * 2.08 * side
		station.box(post+Vector3.UP*1.4, Vector3(.34,2.8,.34),station.black,true)
		station.box(post+Vector3.UP*1.92,Vector3(.36,.48,.36),station.blue)
		station.box(post+Vector3.UP*.38,Vector3(.39,.76,.39),station.steel)
	var beam := Vector3(.42,.94,4.5) if along_z else Vector3(4.5,.94,.42)
	station.box(p+Vector3.UP*3.23,beam,station.black,true)
	beam.y = .036
	station.box(p+Vector3.UP*2.755,beam,station.amber)


func signboard(p: Vector3, yaw: float, forward: String, back: String) -> void:
	var normal := Basis(Vector3.UP, yaw)*Vector3.BACK
	station.world_sign(p+normal*.23+Vector3.UP*3.12,yaw,forward,85)
	station.world_sign(p-normal*.23+Vector3.UP*3.12,yaw+PI,back,85)


func interior(p: Vector3, row: int, col: int, name: String) -> void:
	var medical := col == 1 or row == 4 or name == "ISOLATION"
	var trim: Material = station.blue if medical else station.amber
	# Services run over the central aisle. Colored edge lamps and bay codes
	# distinguish the two routes even looking back toward extraction.
	for side in [-1.0, 1.0]:
		var x: float = side*1.67
		station.box(p+Vector3(x,.006,0), Vector3(.064,.012,13.9), station.ochre)
		station.box(p+Vector3(0,.007,side*1.55), Vector3(15.8,.012,.062), station.ochre)
		station.pipe(p+Vector3(x,3.32,6.85),p+Vector3(x,3.32,-6.85),.11,station.steel if medical else station.rust)
		for z in [-5.2, -1.0, 3.2]:
			station.box(p+Vector3(x,3.47,z),Vector3(.32,.47,.09),station.black)
		station.box(p+Vector3(0,3.52,side*4.5),Vector3(15.85,.32,.24),station.steel)
		station.fixture(p+Vector3(4.55*side,3.42,0),not medical and side < 0)
		station.fixture(p+Vector3(0,3.42,side*4.15),row == 3 and side < 0)
		station.box(p+Vector3(5.34*side,2.25,-6.8),Vector3(3.62,1.16,.12),station.black)
		station.world_sign(p+Vector3(5.34*side,2.28,-6.719),0.0,"%02d   /   %s" % [row*3+col+2, name],72)
		station.box(p+Vector3(5.34*side,1.75,-6.71),Vector3(3.58,.033,.04),trim)
		# The medical wing has enamel crosses, the plant has diagonal
		# hazard stripes. Both can be recognized from the opposite doorway.
		var mark := p+Vector3(3.03*side,2.25,-6.72)
		if medical:
			station.box(mark,Vector3(.72,.72,.11),station.stripe)
			station.box(mark+Vector3.BACK*.062,Vector3(.57,.16,.018),station.blue)
			station.box(mark+Vector3.BACK*.062,Vector3(.16,.57,.018),station.blue)
		elif col < 0:
			for i in 7:
				station.box(p+Vector3(side*(2.55+.47*i),.014,-5.91),Vector3(.21,.018,.95),station.ochre,side*.52)
		for sign_z in [-1.0,1.0]:
			var base := p+Vector3(6.88*side,0,sign_z*5.98)
			station.box(base+Vector3.UP*1.85,Vector3(.44,3.7,.46),station.steel,true)
			station.box(base+Vector3.UP*.51,Vector3(.52,1.02,.55),station.black)
			station.box(base+Vector3.UP*1.15,Vector3(.48,.074,.5),trim)
		for end in [-1.0,1.0]:
			var bay := p+Vector3(side*4.5,0,end*3.8)
			match name:
				"RECEPTION":
					if end > 0:
						benches(bay, side)
					else:
						console_desk(bay + Vector3(-side*1.12,0,.83),side,false)
				"ISOLATION":
					if end < 0:
						bed(bay,side,false)
						partition(bay + Vector3(0,0,1.28),3.35,1.95)
					elif side < 0:
						benches(bay, side)
					else:
						console_desk(bay,side,true)
				"FREIGHT":
					if end < 0 and side > 0:
						station.crate(bay, Vector3(2.42,1.91,1.56),-.24)
						continue
					for j in (2 if end > 0 and side < 0 else 3):
						var at := bay+Vector3((j%2-.5)*1.48,0,(j/2-.5)*1.38)
						station.crate(at,Vector3(1.32,1.14,1.15),.06*j)
						if j == 0:
							station.crate(at+Vector3.UP*1.14,Vector3(1.18,.76,1.03),-.14)
				"PUMP HALL", "MAINTENANCE":
					if side*end > 0 and name == "MAINTENANCE":
						station.crate(bay+Vector3.LEFT*.45,Vector3(1.33,.86,1.6),.32)
						station.crate(bay+Vector3(1.18,0,-.41),Vector3(1.15,1.28,.95),.08)
					else:
						machine(bay+Vector3(-side*.57,0,.28*end), name == "PUMP HALL")
				"TRIAGE", "RECOVERY", "SURGERY":
					if name == "TRIAGE" and end > 0:
						if side < 0:
							console_desk(bay,side,true)
						else:
							benches(bay,side)
					elif name == "SURGERY" and side*end < 0:
						racks(bay, "PHARMACY")
					else:
						bed(bay+Vector3(-side*.82,0,.47*end),side,name == "SURGERY")
						if name == "RECOVERY":
							partition(bay+Vector3(-side*.56,0,-end*1.13),3.34,1.67)
				"ARCHIVES", "SWITCHGEAR", "PHARMACY":
					if name == "ARCHIVES" and end > 0 and side < 0:
						console_desk(bay,side,false)
					elif name == "PHARMACY" and end < 0 and side > 0:
						console_desk(bay,side,true)
					else:
						racks(bay+Vector3(-side*(.77 if side*end < 0 else .0),0,0), name)
				"NURSERY":
					if end > 0:
						bed(bay,side,false)
					else:
						racks(bay, "PHARMACY")
				_:
					if side*end > 0:
						console_desk(bay+Vector3(-side*1.32,0,-end*1.1),side,medical)
					else:
						racks(bay,"SWITCHGEAR")
	if row == 4:
		bassinet()


func benches(p: Vector3, side: float) -> void:
	# Back-to-back moulded seats on a single rail.
	station.box(p+Vector3.UP*.29,Vector3(2.73,.56,.75),station.black,true)
	for i in 4:
		var seat := p+Vector3((i-1.5)*.68,0,0)
		station.box(seat+Vector3.UP*.56,Vector3(.62,.085,.72),station.stripe)
		station.box(seat+Vector3(0,.882,side*.31),Vector3(.62,.59,.095),station.wall)
		station.box(seat+Vector3(.31,.73,0),Vector3(.037,.074,.63),station.steel)


func partition(p: Vector3, width: float, height: float) -> void:
	var top := Vector3.UP*height
	station.box(p+top*.5,Vector3(width,height,.12),station.stripe,true)
	for side in [-1.0,1.0]:
		var post: Vector3 = p+Vector3.RIGHT*(side*width*.5)
		station.pipe(post,post+top+.04*Vector3.UP,.048,station.bolt)
		station.box(post+Vector3.UP*.06,Vector3(.12,.12,.66),station.black)
	station.box(p+top,Vector3(width,.06,.15),station.bolt)
	station.box(p+top*.81,Vector3(width,.064,.134),station.ochre)


func machine(p: Vector3, tanks: bool) -> void:
	station.box(p+Vector3.UP*.22,Vector3(2.4,.44,2.8),station.black,true)
	for j in [-1.0,1.0]:
		var axis := p+Vector3(0,0,j*(.81 if tanks else .68))
		if tanks:
			station.box(axis+Vector3.UP*1.32,Vector3(1.1,2.48,1.1),station.black,true)
			station.pipe(axis+Vector3.UP*.4,axis+Vector3.UP*2.74,.74,station.steel)
			for y in [.52,1.95,2.58]:
				station.pipe(axis+Vector3.UP*y,axis+Vector3.UP*(y+.09),.78,station.ochre)
			station.pipe(axis+Vector3.UP*2.65,axis+Vector3.UP*3.7,.18,station.rust)
		else:
			station.box(axis+Vector3.UP*.92, Vector3(2.05,1.03,1.1),station.stripe,true)
			station.pipe(axis+Vector3(-1.11,1.48,0),axis+Vector3(1.11,1.48,0),.34,station.rust)
			for x in [-.8,-.62,.62,.8]:
				station.pipe(axis+Vector3(x,1.48,0),axis+Vector3(x+.085,1.48,0),.39,station.steel)


func racks(p: Vector3, kind: String) -> void:
	var server := kind == "SWITCHGEAR"
	for j in [-1.0,1.0]:
		var row := p+Vector3(j*1.04,0,0)
		station.box(row+Vector3.UP*1.22,Vector3(.57,2.44,3.1),station.black,true)
		for i in 5:
			var level := row+Vector3.UP*(.34+.434*i)
			station.box(level, Vector3(.62,.38,3.02),station.stripe if server else station.steel)
			if server:
				station.box(level,Vector3(.64,.025,2.86),station.blue if i%3 else station.red)
			else:
				for k in 4:
					var color: Material = station.bolt if kind == "PHARMACY" else station.ochre
					station.box(level+Vector3(0,.04,.71*k-1.06),Vector3(.66,.15,.43),color if (i+k)%3 else station.black)


func bed(p: Vector3, side: float, surgical: bool) -> void:
	station.box(p+Vector3.UP*.38,Vector3(1.95,.76,.79),station.black,true)
	station.box(p+Vector3.UP*.81,Vector3(2.2,.12,1.04),station.steel)
	station.box(p+Vector3.UP*.94,Vector3(2.08,.15,.97),station.stripe if surgical else station.bolt)
	station.box(p+Vector3(side*.72,1.07,0),Vector3(.48,.11,.78),station.wall)
	for z in [-.54,.54]:
		station.pipe(p+Vector3(-.98,1.12,z),p+Vector3(.98,1.12,z),.034,station.steel)
		for x in [-.93,.93]:
			station.pipe(p+Vector3(x,.78,z),p+Vector3(x,1.12,z),.035,station.steel)
	if surgical:
		station.pipe(p+Vector3.UP*2.39,p+Vector3.UP*3.63,.07,station.steel)
		station.pipe(p+Vector3.UP*2.27,p+Vector3.UP*2.44,.51,station.black)
		station.pipe(p+Vector3.UP*2.25,p+Vector3.UP*2.27,.44,station.blue)
	else:
		station.pipe(p+Vector3(side*.94,.84,.43),p+Vector3(side*.94,2.21,.43),.032,station.steel)
		station.box(p+Vector3(side*.94,1.98,.43),Vector3(.39,.32,.14),station.black)
		station.box(p+Vector3(side*.94,1.98,.509),Vector3(.32,.22,.023),station.stripe)
		var trace := p+Vector3(side*.94-.145,1.96,.525)
		for v in [Vector3(.085,0,0),Vector3(.017,.028,0),Vector3(.019,-.045,0),Vector3(.028,.099,0),Vector3(.025,-.135,0),Vector3(.019,.053,0),Vector3(.096,0,0)]:
			station.pipe(trace,trace+v,.0055,station.blue)
			trace += v


func console_desk(p: Vector3, side: float, medical: bool) -> void:
	station.box(p+Vector3.UP*.52,Vector3(3.06,1.04,1.12),station.stripe,true)
	station.box(p+Vector3.UP*1.062,Vector3(3.16,.068,1.2),station.steel)
	for i in 3:
		var screen := p + Vector3((i-1)*.91,1.44,0)
		station.box(screen,Vector3(.81,.68,.23),station.black)
		station.box(screen+Vector3.BACK*.12,Vector3(.68,.46,.02),station.blue if medical or i != 1 else station.amber)
		for l in 3:
			station.box(screen+Vector3(0,l*.09-.1,.134),Vector3(.64-l*.10,.045,.012),station.stripe)
	station.box(p+Vector3(-side*1.35,.52,side*.83),Vector3(.34,1.04,.62),station.black,true)


func bassinet() -> void:
	station.box(COT+Vector3.UP*.39,Vector3(1.21,.78,.77),station.steel,true)
	station.box(COT+Vector3.UP*.83,Vector3(1.27,.12,.82),station.bolt)
	station.box(COT+Vector3.UP*.92,Vector3(1.15,.08,.73),station.stripe)
	for end in [-1.0,1.0]:
		station.box(COT+Vector3(.62*end,1.0,0),Vector3(.063,.39,.82),station.bolt)
		station.box(COT+Vector3(.62*end,.51,.39), Vector3(.06,.44,.05),station.blue)
	station.box(COT+Vector3(0,1.22,-.39),Vector3(1.2,.61,.046),station.wall)
	station.fixture(COT+Vector3.UP*3.21, false)
	station.world_sign(COT+Vector3(0,2.16,-1.35),0.0,"NEONATAL   /   01",87)
