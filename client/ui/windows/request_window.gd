class_name RequestWindow
extends MenuPage
## A request from another player that needs an answer (trade, guild): who asks for what, with Accept and
## Decline. It answers through the same server commands as /accept and /decline, and gives up when the
## invitation runs out (SocialDesk.INVITE_S).

const TEXTS: Dictionary[String, String] = {"trade": "%s wants to trade with you.", "guild": "%s invites you to their guild."}

var _text := MenuPage.label("")
var _expires := Timer.new()


func _init() -> void:
	super("request", "Request", "", "trade", 280.0)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size.x = 260.0
	content.add_child(_text)
	var footer := add_strip(MirageSkin.TITLE_BG)
	footer.add_child(MenuPage.button("Decline", func() -> void:
		Net.send_chat("/decline")
		close()))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	var accept := MenuPage.button("Accept", func() -> void:
		Net.send_action(&"accept")
		close())
	accept.add_theme_color_override("font_color", MirageSkin.GREEN)
	footer.add_child(accept)
	_expires.one_shot = true
	_expires.wait_time = SocialDesk.INVITE_S
	_expires.timeout.connect(close)
	add_child(_expires)


func show_request(kind: String, from: String) -> void:
	if not TEXTS.has(kind):
		return
	_text.text = TEXTS[kind] % from
	_expires.start()
	open()
