class_name AdvancedMap
## The second tutorial's building, laid the same way as TutorialMap: one way through.
##
##   store > airlock > echo test chamber > lidar test room > a door to crank > past the
##   cloning chamber > lab with the tracker > coolant bay > under the
##   last gate by the maintenance tunnels > lab with a panel > the way out

const START := Vector2i(3, 4)
const ECHO := Rect2i(11, 4, 2, 2)
const RANGE := Rect2i(17, 4, 3, 2)
const CLONES := Rect2i(23, 9, 3, 2)
const TRACKER := Vector2i(23, 12)
const BAY := Rect2i(17, 14, 3, 3)
const LURK := Vector2i(18, 14) ## where the entity is until the vat bursts, and the vat
const VAT := Vector2i(18, 15) ## this one stands on the corner of
const WARM := 13 ## the column of cells where the gas no longer reaches
const DOWN := Vector2i(13, 17) ## the hatch on this side of the last gate, which never opens
const UP := Vector2i(18, 24) ## and the one on the other
const BEHIND := Vector2i(13, 20) ## where it stands for the run to the exit
## Blast doors by index: gates only the lesson moves, but for the one you crank.
enum Door { ECHO, RANGE, HAND, BAY, LAST, IN, OUT }

static func lay(f: Facility) -> void:
	TutorialMap._room(f, Facility.Kind.STORAGE, Rect2i(START, Vector2i(2, 2)))
	TutorialMap._room(f, Facility.Kind.ANECHOIC, ECHO)
	TutorialMap._room(f, Facility.Kind.RANGING, RANGE)
	TutorialMap._room(f, Facility.Kind.CLONING, CLONES)
	TutorialMap._room(f, Facility.Kind.LAB, Rect2i(23, 12, 2, 2))
	TutorialMap._room(f, Facility.Kind.COOLANT, BAY)
	TutorialMap._room(f, Facility.Kind.LAB, Rect2i(19, 21, 2, 2))
	TutorialMap._hall(f, [Vector2i(5, 5), Vector2i(10, 5)])
	TutorialMap._hall(f, [Vector2i(13, 5), Vector2i(16, 5)])
	TutorialMap._hall(f, [Vector2i(20, 5), Vector2i(22, 5), Vector2i(22, 15), Vector2i(20, 15)])
	TutorialMap._hall(f, [Vector2i(16, 15), Vector2i(13, 15), Vector2i(13, 20), Vector2i(18, 20), f.exit_cell])
	f.lair = LURK
	f.hatch_cells = [DOWN, UP]
	for way: Array in [[4, 5, 5, 5], [10, 5, 11, 5], [16, 5, 17, 5], [22, 9, 23, 9], [22, 13, 23, 13], [19, 15, 20, 15], [16, 15, 17, 15], [18, 22, 19, 22]]:
		f.edges[f._edge(Vector2i(way[0], way[1]), Vector2i(way[2], way[3]))] = true
	# In the order of Door
	for way: Array in [[12, 5, 13, 5], [19, 5, 20, 5], [22, 7, 22, 8], [22, 14, 22, 15], [14, 20, 15, 20], [7, 5, 6, 5], [7, 5, 8, 5]]:
		var d := f._hang_door(Vector2i(way[0], way[1]), Vector2i(way[2], way[3]))
		d.index = f.blast_doors.size()
		f.blast_doors.append(d)
	f.blast_doors[Door.IN].airlock = 0
	f.blast_doors[Door.OUT].airlock = 0
	f.airlocks.append([Vector2i(7, 5), f.blast_doors[Door.IN], f.blast_doors[Door.OUT]])

static func fill(f: Facility) -> void:
	var panel := Panel3D.new()
	panel.puzzle = HackUI.Kind.CIRCUIT
	f._mount(panel, Vector2i(20, 21), 1.3, -0.5)
	f.panels.append(panel)
	f._mount(Machine.new(), START, 0.0)
	for i: int in [Door.ECHO, Door.RANGE, Door.HAND, Door.BAY, Door.LAST]:
		f.set_blast_door(i, true)
		if i != Door.HAND:
			f.blast_doors[i].remove_from_group("interactable") # no lifting these by hand
