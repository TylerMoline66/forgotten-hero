extends Node
## The first morning's chores, in order.

signal objective_changed(text: String)
signal toast_requested(text: String)

enum Step { TALK_FRIEND, FIX_WALL, CLEAR_FIELD, VISIT_WOMAN, DONE }

const STONES_TOTAL := 4

var step: int = Step.TALK_FRIEND
var wall_fixed := false
var stones_cleared := 0


func objective_text() -> String:
	match step:
		Step.TALK_FRIEND:
			return "Find your friend outside the kids' house"
		Step.FIX_WALL:
			return "Patch the east wall: throw a stone into the gap"
		Step.CLEAR_FIELD:
			return "Clear the field stones behind the kids' house (%d/%d)" % [mini(stones_cleared, STONES_TOTAL), STONES_TOTAL]
		Step.VISIT_WOMAN:
			return "The woman by the well asked for you"
		Step.DONE:
			return "Morning chores done. Explore the village."
	return ""


func advance_to(new_step: int) -> void:
	step = new_step
	_refresh()
	objective_changed.emit(objective_text())


func mark_wall_fixed() -> void:
	wall_fixed = true
	toast_requested.emit("Wall repaired")
	_refresh()
	objective_changed.emit(objective_text())


func stone_cleared() -> void:
	stones_cleared += 1
	if stones_cleared == STONES_TOTAL:
		toast_requested.emit("Field cleared")
	_refresh()
	objective_changed.emit(objective_text())


## Lets you do chores out of order without getting stuck.
func _refresh() -> void:
	if step == Step.FIX_WALL and wall_fixed:
		step = Step.CLEAR_FIELD
	if step == Step.CLEAR_FIELD and stones_cleared >= STONES_TOTAL:
		step = Step.VISIT_WOMAN
