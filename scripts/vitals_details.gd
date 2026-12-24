extends Control
## Opened by tapping the vitals: every bar, why it falls, what raises it, the
## active benefits and the food and drink in the bag with their exact effects.
signal closed
const UI := preload("res://scripts/ocean_ui.gd")
const VITALS := preload("res://scripts/vitals_hud.gd")
const RULES := preload("res://scripts/food_rules.gd")
const GUIDE := preload("res://scripts/item_guide.gd")
const WILD := preload("res://scripts/wild_fruits.gd")
const PICTURE := preload("res://scripts/craft_menu.gd").ItemPicture
const HELP := [
	["Falls from hits, falls, poison, raw food, and when food or water is empty.","Medkit +50, Bandage +25, cooked food. Returns slowly when food and water are above 80."],
	["Falls with time. Running uses 1.6 times as much, swimming twice.","Fruit for a snack. Fish, meat and cooked meals fill you for long."],
	["Falls with time. Running uses 1.6 times as much, swimming twice.","Clean or boiled water, coconut, cucumber and soups. Never the raw sea."],
	["Falls when running, fast swimming, climbing and paddling.","Walk or stand still. Bananas and other fruit speed it up."],
	["Falls under water. At 0 you lose health fast.","Swim up to breathe. An Air Tank gives 3:00 more."]
]
class Badge extends Control:
	var stat := 0
	func _draw() -> void:
		var r := size.x*.5
		draw_circle(size*.5,r,VITALS.COLORS[stat]);VITALS.glyph(self,stat,size*.5,r*.9)
class Meter extends Control:
	var stat := 0
	var value := 0.0
	func _draw() -> void:
		VITALS.bar(self,Rect2(Vector2.ZERO,size),VITALS.COLORS[stat],value,value,0.0)
var food_rows: Dictionary = {}
var _sheet: PanelContainer
var _swipe: Node

func setup(player: Node) -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	theme=UI.theme()
	_swipe=preload("res://scripts/menu_swipe.gd").new();add_child(_swipe)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade:=ColorRect.new();shade.color=Color(.015,.04,.06,.88)
	add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet=PanelContainer.new();add_child(_sheet)
	_sheet.add_theme_stylebox_override("panel",UI.box(Color("092333"),Color("4f8296"),20))
	var column:=VBoxContainer.new();column.add_theme_constant_override("separation",10);_sheet.add_child(column)
	var header:=HBoxContainer.new();column.add_child(header)
	var heading:=_label("HOW YOU ARE",25);heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL;header.add_child(heading)
	var close:=Button.new();close.name="Close";close.text="Close";close.custom_minimum_size=Vector2(110,50);header.add_child(close)
	close.pressed.connect(func():
		if _swipe.tap_allowed():closed.emit())
	var body:=HBoxContainer.new();body.add_theme_constant_override("separation",16);body.size_flags_vertical=Control.SIZE_EXPAND_FILL;column.add_child(body)
	var left:=_scroll(body,1.0);var right:=_scroll(body,1.0)
	_swipe.areas.assign([left.get_parent(),right.get_parent()])
	var values: Array=VITALS.read(player)
	for stat in 5:
		var card:=_card(left,Color("0f2c3e"))
		var row:=HBoxContainer.new();row.add_theme_constant_override("separation",10);card.add_child(row)
		var badge:=Badge.new();badge.stat=stat;badge.custom_minimum_size=Vector2(30,30);badge.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_child(badge)
		var title:=_label(VITALS.NAMES[stat],17);title.custom_minimum_size.x=86;title.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN;title.autowrap_mode=TextServer.AUTOWRAP_OFF;row.add_child(title)
		var meter:=Meter.new();meter.stat=stat;meter.value=values[stat];meter.custom_minimum_size=Vector2(80,18);meter.size_flags_horizontal=Control.SIZE_EXPAND_FILL;meter.size_flags_vertical=Control.SIZE_SHRINK_CENTER;meter.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_child(meter)
		var number:=_label("%d"%ceili(values[stat]),20);number.custom_minimum_size.x=44;number.size_flags_horizontal=Control.SIZE_SHRINK_END;number.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;number.autowrap_mode=TextServer.AUTOWRAP_OFF;row.add_child(number)
		card.add_child(_label(HELP[stat][0],14,UI.MUTED))
		card.add_child(_label("+ "+str(HELP[stat][1]),14,Color("8fe9b4")))
	if not Stats.buffs.is_empty():
		right.add_child(_label("ACTIVE NOW",15,UI.AQUA))
		for id in Stats.buffs:
			var info: Dictionary=RULES.BUFFS[id]
			right.add_child(_label("%s · %s left · %s"%[info.name,RULES.buff_time(Stats.buffs[id]),info.effect],15,info.color))
	right.add_child(_label("FOOD AND DRINK IN YOUR BAG",15,UI.AQUA))
	var owned: Array=[]
	for key in Inventory.items:
		var item:=str(key)
		if Inventory.total(item)>0 and (RULES.edible(item) or item in ["Medkit","Bandage"]):owned.append(item)
	owned.sort_custom(func(a: String,b: String) -> bool:return _worth(a)>_worth(b))
	for item in owned:_food(right,item)
	if owned.is_empty():right.add_child(_label("Nothing yet. Catch fish, pick fruit, or boil seawater at a fire.",16,UI.MUTED))
	resized.connect(_fit);_fit();_fit.call_deferred()

static func _worth(item: String) -> int:
	if WILD.KINDS.has(item):return -1
	var effects:=RULES.effects(item)
	return 200 if effects.is_empty() else int(effects[0])+int(effects[1])+int(effects[2])*3

func _food(parent: Control, item: String) -> void:
	var card:=_card(parent,Color("10283a"))
	var row:=HBoxContainer.new();row.add_theme_constant_override("separation",10);card.add_child(row)
	var picture:=PICTURE.new();picture.item=item;picture.custom_minimum_size=Vector2(56,56);picture.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_child(picture)
	var text:=VBoxContainer.new();text.mouse_filter=Control.MOUSE_FILTER_IGNORE;text.size_flags_horizontal=Control.SIZE_EXPAND_FILL;text.add_theme_constant_override("separation",2);row.add_child(text)
	text.add_child(_label("%s  ×%d"%[GUIDE.label(item),Inventory.total(item)],17))
	var effects:=RULES.effects(item)
	var line:=GUIDE.nutrition(item)
	if item=="Medkit":line="Health +50"
	elif item=="Bandage":line="Health +25"
	elif WILD.KINDS.has(item):line="Not sure it is safe. Look for signs or ask Nova."
	var bad: bool=not effects.is_empty() and int(effects[2])<0 and not WILD.KINDS.has(item)
	text.add_child(_label(line,15,Color("ff9a80") if bad else Color("9ff0c0")))
	var bonus:=GUIDE.benefit(item)
	if not bonus.is_empty():text.add_child(_label(bonus,14,Color("ffd98a")))
	food_rows[item]=line

func _scroll(parent: Control, ratio: float) -> VBoxContainer:
	var scroll:=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.size_flags_stretch_ratio=ratio;parent.add_child(scroll)
	var column:=VBoxContainer.new();column.size_flags_horizontal=Control.SIZE_EXPAND_FILL;column.add_theme_constant_override("separation",8);scroll.add_child(column)
	return column

func _card(parent: Control, color: Color) -> VBoxContainer:
	var panel:=PanelContainer.new();panel.mouse_filter=Control.MOUSE_FILTER_PASS
	var style:=UI.box(color,Color("2c5264"),12);style.set_content_margin_all(8);panel.add_theme_stylebox_override("panel",style);parent.add_child(panel)
	var column:=VBoxContainer.new();column.mouse_filter=Control.MOUSE_FILTER_IGNORE;column.add_theme_constant_override("separation",3);panel.add_child(column)
	return column

func _label(value: String, font_size: int=18, color: Color=UI.TEXT) -> Label:
	var label:=Label.new();label.text=value;label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",font_size);label.add_theme_color_override("font_color",color)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE;label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return label

func _fit() -> void:
	if _sheet==null or not is_inside_tree():return
	var ui_scale:=UI.scale_for(get_viewport())
	var view:=get_viewport_rect().size/ui_scale
	var wide:=minf(view.x-24,1040)
	_sheet.scale=Vector2.ONE*ui_scale
	_sheet.position=Vector2((view.x-wide)*.5,12)*ui_scale
	_sheet.size=Vector2(wide,view.y-24)
