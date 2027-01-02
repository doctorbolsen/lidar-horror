class_name NameLine
extends LineEdit
## Somewhere to write a name of up to Profiles.LONGEST letters, and only those that can be
## shown. A controller spells it one letter at a time, just as on the CUSTOMISE page.

func _ready() -> void:
	Style.entry(self)
	for id: String in ["normal", "focus", "read_only"]:
		var well: StyleBoxFlat = get_theme_stylebox(id).duplicate()
		well.set_content_margin_all(3)
		well.content_margin_left = 10
		add_theme_stylebox_override(id, well)
	context_menu_enabled = false
	visible = false
	text_changed.connect(_typed)

func begin(with: String) -> void:
	text = Profiles.clean(with)
	visible = true
	edit()
	caret_column = text.length()

func stop() -> void:
	visible = false
	release_focus()

func _typed(now: String) -> void:
	var left := Profiles.clean(now.left(caret_column), false).length()
	var good := Profiles.clean(now, false)
	if good != now:
		text = good
		caret_column = left

func _put(now: String) -> void:
	text = Profiles.clean(now, false)
	caret_column = text.length()
	MenuRows.tick(self)

static func _big(l: String) -> bool:
	return l != l.to_lower()

## Up and down change the last letter, right goes on to the next, left takes it away.
func spell(k: Key) -> void:
	var last := text.right(1)
	var before := text.left(-1).right(1)
	if k == KEY_LEFT:
		_put(text.left(-1))
	elif k == KEY_RIGHT:
		if text.length() < Profiles.LONGEST:
			_put(text + ("A" if last in ["", " "] or _big(last) and _big(before) else "a"))
	elif text == "":
		_put("A")
	else:
		var wheel := CustomiseUI.WHEEL
		var at := wheel.find(last.to_lower())
		var next := wheel[posmod(at + (1 if k == KEY_DOWN else -1), wheel.length())] if at >= 0 else wheel[0]
		# A figure or a space is neither big nor small: then it goes by the letter before it
		var big := _big(last) or last == last.to_upper() and (before in ["", " "] or _big(before))
		_put(text.left(-1) + (next.to_upper() if big else next))

## The other two buttons: a capital or not, and a space.
func extra(capital: bool) -> void:
	var last := text.right(1)
	if capital:
		_put(text.left(-1) + (last.to_lower() if _big(last) else last.to_upper()))
	elif last not in ["", " "]:
		_put(text + " ")
