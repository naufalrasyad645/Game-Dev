class_name DeathPanel
extends PanelContainer
## Mirage's respawn pane: "You are dead." with a Respawn button that turns into "Respawning..." once
## pressed. The server only accepts the respawn after the short death pause (Sim action "respawn").

const WIDTH := 240.0


func _init() -> void:
	name = "DeathPanel"
	theme = MirageSkin.theme()
	add_theme_stylebox_override("panel", MirageSkin.pane("translucent-pane", 10.0))
	custom_minimum_size.x = WIDTH
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	var title := MirageSkin.label("You are dead.", MirageSkin.WHITE)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var button := MenuPage.button("Respawn", func() -> void: pass)
	button.pressed.connect(func() -> void:
		button.text = "Respawning..."
		button.disabled = true
		Net.send_action(&"respawn"))
	box.add_child(MenuPage.centred(button))
	visibility_changed.connect(func() -> void:
		if visible:
			button.text = "Respawn"
			button.disabled = false)
	hide()


func open() -> void:
	show()
	reset_size()
	position = ((get_viewport_rect().size - size) * 0.5).round()
