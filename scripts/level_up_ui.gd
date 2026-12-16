class_name LevelUpUI
extends CanvasLayer
## Layar Level-Up: 3 kartu upgrade di tengah layar saat game pause.
##
## Scene-nya (scenes/level_up_ui.tscn) wajib process_mode WHEN_PAUSED agar
## bisa diklik/dinavigasi saat get_tree().paused = true; _ready juga
## mengaktifkannya sebagai pengaman. Input: klik mouse, fokus tombol
## (panah/gamepad lewat sistem fokus Godot + handler manual di bawah),
## atau shortcut angka 1/2/3 dan Enter/Space = kartu terpilih.

signal upgrade_chosen(upgrade: UpgradeData)
## Diminta reroll 3 kartu (tombol Reroll / tombol R / gamepad Y);
## ExperienceManager yang memutuskan sisa budget-nya.
signal reroll_requested

@onready var _cards: Array[Button] = [%Card1, %Card2, %Card3]
@onready var _card_names: Array[Label] = [%Card1Name, %Card2Name, %Card3Name]
@onready var _card_descs: Array[Label] = [%Card1Desc, %Card2Desc, %Card3Desc]
@onready var _reroll_button: Button = %RerollButton
@onready var _title_label: Label = $Center/CardsVBox/Title

var _choices: Array[UpgradeData] = []
var _selected_index: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	visible = false
	UiStyle.add_label_shadow(_title_label)
	for i in _cards.size():
		_cards[i].pressed.connect(_on_card_pressed.bind(i))
		_cards[i].focus_entered.connect(_on_card_focused.bind(i))
		UiStyle.style_button(_cards[i], 18)
	_reroll_button.pressed.connect(_on_reroll_pressed)
	UiStyle.style_button(_reroll_button, 20)


## Tampilkan draft 3 kartu (choices diambil dari pool oleh ExperienceManager).
## rerolls_left < 0 = jangan ubah tombol reroll (panggilan lama).
func show_draft(choices: Array[UpgradeData], rerolls_left: int = -1) -> void:
	if rerolls_left >= 0:
		_reroll_button.disabled = rerolls_left <= 0
		_reroll_button.text = "Reroll (%d)" % rerolls_left if rerolls_left > 0 else "Reroll Habis"
	_choices = choices
	for i in _cards.size():
		if i < _choices.size():
			_cards[i].visible = true
			_card_names[i].text = _choices[i].display_name
			_card_descs[i].text = _choices[i].description
		else:
			_cards[i].visible = false
	visible = true
	_selected_index = 0
	if not _choices.is_empty():
		_cards[0].grab_focus()


func hide_draft() -> void:
	visible = false
	_choices.clear()


func is_draft_open() -> bool:
	return visible


func _on_reroll_pressed() -> void:
	if _reroll_button.disabled:
		return
	reroll_requested.emit()


func _on_card_pressed(index: int) -> void:
	if index < 0 or index >= _choices.size():
		return
	upgrade_chosen.emit(_choices[index])


func _on_card_focused(index: int) -> void:
	_selected_index = index


func _select_relative(step: int) -> void:
	if _choices.is_empty():
		return
	_selected_index = posmod(_selected_index + step, _choices.size())
	_cards[_selected_index].grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT, KEY_A:
				_select_relative(-1)
			KEY_RIGHT, KEY_D:
				_select_relative(1)
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
				_on_card_pressed(_selected_index)
			KEY_1:
				_on_card_pressed(0)
			KEY_2:
				_on_card_pressed(1)
			KEY_3:
				_on_card_pressed(2)
			KEY_R:
				_on_reroll_pressed()
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_DPAD_LEFT:
				_select_relative(-1)
			JOY_BUTTON_DPAD_RIGHT:
				_select_relative(1)
			JOY_BUTTON_A:
				_on_card_pressed(_selected_index)
			JOY_BUTTON_Y:
				_on_reroll_pressed()
