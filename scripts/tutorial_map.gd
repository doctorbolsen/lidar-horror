class_name TutorialMap
## The tutorial's building: always the same, one way through. Facility calls lay()
## in place of its random layout, and fill() in place of its random contents.
##
##   lab > hall with a puddle > plant room > hall with the office > lab with a
##   panel > stores with the last panel > the way out

const O := Vector2i((Facility.GW - 28) / 2, Facility.GH - 27) ## where its corner is on the grid
const START := O + Vector2i(4, 10)
const PUDDLE := O + Vector2i(8, 11)
const LURK := O + Vector2i(13, 16) ## where the entity waits, right in your way
const FAR := O + Vector2i(7, 17) ## where the speaker sends it
const BEHIND := O + Vector2i(13, 18) ## where it stands for the run to the exit
const OFFICE := Rect2i(O + Vector2i(11, 13), Vector2i(2, 2))
const LAST := O.y + 20 ## the first row past the last gate
## Blast doors by index: the gates only the lesson moves, and one for the board.
enum Door { LAB, PLANT, HALL, STORES, PEN }

static func lay(f: Facility) -> void:
	_room(f, Facility.Kind.SECURITY, OFFICE)
	_room(f, Facility.Kind.LAB, Rect2i(O + Vector2i(4, 10), Vector2i(2, 2)))
	_room(f, Facility.Kind.PLANT, Rect2i(O + Vector2i(11, 10), Vector2i(2, 2)))
	_room(f, Facility.Kind.LAB, Rect2i(O + Vector2i(14, 18), Vector2i(2, 2)))
	_room(f, Facility.Kind.STORAGE, Rect2i(O + Vector2i(11, 20), Vector2i(2, 2)))
	_hall(f, [O + Vector2i(6, 11), O + Vector2i(10, 11)])
	_hall(f, [O + Vector2i(13, 11), O + Vector2i(13, 21), O + Vector2i(14, 21), f.exit_cell])
	_hall(f, [O + Vector2i(13, 17), FAR])
	f.lair = LURK
	for way: Array in [[O + Vector2i(12, 11), O + Vector2i(13, 11)], [O + Vector2i(12, 13), O + Vector2i(13, 13)], [O + Vector2i(13, 18), O + Vector2i(14, 18)], [O + Vector2i(12, 20), O + Vector2i(13, 20)]]:
		f.edges[f._edge(way[0], way[1])] = true
	# In the order of Door
	for way: Array in [[O + Vector2i(5, 11), O + Vector2i(6, 11)], [O + Vector2i(10, 11), O + Vector2i(11, 11)], [O + Vector2i(13, 14), O + Vector2i(13, 15)], [O + Vector2i(13, 19), O + Vector2i(13, 20)], [O + Vector2i(11, 17), O + Vector2i(12, 17)]]:
		var d := f._hang_door(way[0], way[1])
		d.index = f.blast_doors.size()
		f.blast_doors.append(d)

static func _room(f: Facility, kind: Facility.Kind, rect: Rect2i) -> void:
	var room := Facility.Room.new()
	room.rect = rect
	room.kind = kind
	f.rooms.append(room)
	f._fill(room)

## A hallway from corner to corner.
static func _hall(f: Facility, corners: Array) -> void:
	var c: Vector2i = corners[0]
	if not f.room_of.has(c):
		f._add_cell(c, -1)
	for to: Vector2i in corners.slice(1):
		while c != to:
			var n := c + Vector2i(signi(to.x - c.x), signi(to.y - c.y))
			if not f.room_of.has(n):
				f._add_cell(n, -1)
			f.edges[f._edge(c, n)] = false
			c = n

static func fill(f: Facility) -> void:
	for at: Array in [[O + Vector2i(15, 18), HackUI.Kind.MEMORY], [O + Vector2i(11, 20), HackUI.Kind.PRESSURE]]:
		var panel := Panel3D.new()
		panel.index = f.panels.size()
		panel.puzzle = at[1]
		f._mount(panel, at[0], 1.3, -0.5)
		f.panels.append(panel)
	f._add_speaker(FAR, false)
	f.speakers[0].label = "SPK-01"
	f._security_office(f.rooms[0], 0)
	f.boards[0].speakers.assign(f.speakers)
	f.boards[0].doors.assign([f.blast_doors[Door.PEN]])
	var b := Battery.new()
	f._mount(b, O + Vector2i(11, 10), 0.12)
	f.batteries.append(b)
	var p := f.cell_pos(PUDDLE)
	f.puddles.append(Vector3(p.x, p.z, 1.6))
	f._flat(p + Vector3.UP * 0.01, 1.6 * 1.3, f.puddle_mat, false)
	for i: int in [Door.LAB, Door.PLANT, Door.HALL, Door.STORES]:
		f.set_blast_door(i, true)
		f.blast_doors[i].remove_from_group("interactable") # no lifting these by hand
