class_name CharacterWindow
extends MenuPage
## Equipment / C (Mirage v0.9): the nine worn slots in the client's 4 x 3 paperdoll layout, empty slots
## showing their faded placeholder, over an "Item Level" footer (the average level of what is worn).
## Activating a worn item takes it off; dropping a backpack item on the paperdoll puts it on.

## Mirage's paperdoll rows; "" is an empty cell.
const LAYOUT: Array[String] = [
	"amulet", "head", "", "main_hand", "body", "off_hand", "hands", "", "", "ring", "feet", "charm",
]
const SLOT_ICONS: Dictionary[String, String] = {
	"head": "helmet-slot", "body": "armour-slot", "hands": "gloves-slot", "feet": "boots-slot", "amulet": "necklace-slot",
	"ring": "ring-slot", "charm": "charm-slot", "main_hand": "staff-slot", "off_hand": "shield-slot",
}
const EMPTY_ALPHA := 0.3

var _state: PlayerState
var _slots: Dictionary[String, ItemSlot] = {}
var _item_level := MenuPage.label("")


func _init(state: PlayerState) -> void:
	super("character", "Equipment", "C", "equipment")
	_state = state
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	content.add_child(MenuPage.centred(grid))
	for slot_name in LAYOUT:
		if slot_name.is_empty():
			var gap := Control.new()
			gap.custom_minimum_size = Vector2.ONE * ItemSlot.SIZE
			grid.add_child(gap)
			continue
		var slot := ItemSlot.new("equipment", slot_name)
		slot.activated.connect(func(s: ItemSlot) -> void:
			if s.payload is Dictionary:
				Net.send_action(&"unequip", [str(s.index)]))
		slot.dropped_on.connect(func(_s: ItemSlot, data: Dictionary) -> void:
			if data.source == "inventory":
				Net.send_action(&"equip", [int(data.index)]))
		grid.add_child(slot)
		_slots[slot_name] = slot
	var footer := add_strip(MirageSkin.FOOTER_OLIVE)
	footer.alignment = BoxContainer.ALIGNMENT_CENTER
	footer.add_child(MenuPage.label("Item Level", MirageSkin.LIGHT_GRAY))
	footer.add_child(_item_level)
	state.changed.connect(func(part: StringName) -> void:
		if part in [&"sheet", &"equipment"]:
			refresh())


func refresh() -> void:
	var levels := 0
	var worn := 0
	for slot_name: String in _slots:
		var slot := _slots[slot_name]
		var instance: Variant = _state.equipment.get(slot_name)
		if instance is Dictionary:
			slot.show_item(instance)
			slot.icon_rect.modulate = Color.WHITE
			levels += Items.item_level(str(instance.id))
			worn += 1
		else:
			slot.show_icon(load(Items.ICON_PATH % SLOT_ICONS[slot_name]), slot_name.replace("_", " ").capitalize())
			slot.icon_rect.modulate = Color(1, 1, 1, EMPTY_ALPHA)
	_item_level.text = str(roundi(float(levels) / worn) if worn > 0 else 0)
