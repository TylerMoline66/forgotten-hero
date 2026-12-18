extends StaticBody3D
## A villager you can talk to. Placeholder dialogue plants the story's seeds.

const CharacterModel = preload("res://scripts/character_model.gd")
const CharacterAnim = preload("res://scripts/character_anim.gd")
const QuestScript = preload("res://scripts/quest.gd")

var display_name := "Villager"
var role := "friend"  # "friend" or "woman"
var colors: Dictionary = {}
var long_hair := false

var _model: Node3D
var _face_target := 0.0
var _hum_player: AudioStreamPlayer3D
var _note: Label3D
var _hum_timer := 4.0


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	add_to_group("npc")
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.8
	cs.shape = cap
	cs.position.y = 0.9
	add_child(cs)
	_model = CharacterModel.build(colors, 0.97 if role == "woman" else 1.0, long_hair)
	add_child(_model)
	var anim := CharacterAnim.new()
	add_child(anim)
	anim.setup(_model)
	_face_target = rotation.y
	var label := Label3D.new()
	label.text = display_name
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 40
	label.outline_size = 10
	label.position.y = 2.15
	add_child(label)
	if role == "woman":
		_hum_player = AudioStreamPlayer3D.new()
		_hum_player.stream = Sfx.get_stream("hum")
		_hum_player.unit_size = 4.0
		_hum_player.max_distance = 16.0
		_hum_player.volume_db = -4.0
		_hum_player.position.y = 1.6
		add_child(_hum_player)
		_note = Label3D.new()
		_note.text = "hm~"
		_note.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_note.font_size = 34
		_note.outline_size = 8
		_note.modulate = Color(1.0, 0.9, 0.6, 0.0)
		_note.position = Vector3(0.7, 1.8, 0)
		add_child(_note)


func _process(delta: float) -> void:
	_model.rotation.y = lerp_angle(_model.rotation.y, _face_target, 1.0 - exp(-6.0 * delta))
	if _hum_player != null and not Hud.is_dialogue_open():
		_hum_timer -= delta
		if _hum_timer <= 0.0:
			_hum_timer = randf_range(9.0, 13.0)
			hum()


func hum() -> void:
	if _hum_player == null:
		return
	_hum_player.play()
	_note.modulate.a = 1.0
	_note.position = Vector3(0.7, 1.8, 0)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_note, "position:y", 2.4, 3.0)
	tw.tween_property(_note, "modulate:a", 0.0, 3.0).set_delay(1.0)


func talk(player: Node3D) -> void:
	var to_player := player.global_position - global_position
	_face_target = atan2(-to_player.x, -to_player.z) - rotation.y
	var lines := _lines_for_step(Quest.step)
	if role == "woman":
		hum()
	Hud.open_dialogue(display_name, lines, _on_dialogue_done)


func _on_dialogue_done() -> void:
	if role == "friend" and Quest.step == QuestScript.Step.TALK_FRIEND:
		Quest.advance_to(QuestScript.Step.FIX_WALL)
	elif role == "woman" and Quest.step == QuestScript.Step.VISIT_WOMAN:
		Quest.advance_to(QuestScript.Step.DONE)
		Quest.toast_requested.emit("Chores complete")


func _lines_for_step(s: int) -> Array:
	if role == "friend":
		match s:
			QuestScript.Step.TALK_FRIEND:
				return [
					"There you are! Sleep okay in the kids' house?",
					"The Great Hero festival is in two days, and the elder wants the whole village looking perfect.",
					"First job: the east wall has a hole in it. Toss a stone into the gap. You're the earthbender, not me.",
					"Then clear the big stones out of the field behind the kids' house. I'll... supervise.",
				]
			QuestScript.Step.FIX_WALL:
				return [
					"East wall, end of the path. Raise a stone, aim at the gap, and throw.",
					"Miss? Just pull up another one. There's plenty of earth.",
				]
			QuestScript.Step.CLEAR_FIELD:
				return [
					"Four big stones in the field behind the kids' house.",
					"Bet you can't break two with one throw.",
				]
			QuestScript.Step.VISIT_WOMAN:
				return [
					"The woman by the well asked for you. By name.",
					"Weird, right? She never asks for anyone.",
				]
			_:
				return [
					"Chores done before noon? The Great Hero would be proud.",
					"...Do you ever wonder what the Great Hero actually did? Nobody ever says.",
				]
	match s:
		QuestScript.Step.VISIT_WOMAN:
			return [
				"hm-hm, hm-hm-hm...",
				"That tune? I don't know where it's from. It's just always been in my head.",
				"Thank you for fixing the wall. You bend the earth just like... hm. I lost the thought.",
				"Here, take some bread. I always bake one portion too many. I never know why.",
			]
		QuestScript.Step.DONE:
			return [
				"hm-hm, hm-hm-hm...",
				"Don't be late for festival prep tomorrow.",
			]
		_:
			return [
				"hm-hm, hm-hm-hm...",
				"Oh! I didn't see you there.",
				"Go on. The others are waiting for you.",
			]
