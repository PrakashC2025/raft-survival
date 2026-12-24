extends Control
## Build and craft: BUILD shows camp pieces by section, MAKE shows bag items by kind.
## Big picture cards; one tap on an affordable piece goes straight to placing it.
## Native wheel/focus scrolling plus owned card swipes and gentle momentum.
signal build_requested(item: String, quantity: int)
signal closed
const UI := preload("res://scripts/ocean_ui.gd")
const GUIDE := preload("res://scripts/item_guide.gd")
const BUILDS := preload("res://scripts/build_sections.gd")
const GOOD := Color("7dffa8")
const SHORT := Color("ffad88")
## Kinds of bag items, in the order of the hidden category list. [title, picture item]
const KINDS := [["All items","Rope"],["Tools","Axe"],["Survival","Bandage"],["Camp & travel","Paddle"],["Garden","PlanterPot"],["Materials","Screw"]]
class ItemPicture extends Control:
	var item := ""
	func _draw() -> void:
		var extent:=minf(size.x,size.y)*.44
		if not preload("res://scripts/piece_art.gd").draw(self,item,size*.5,extent):
			preload("res://scripts/ui_icons.gd").item_icon(self,item,size*.5,extent)
var cards: Dictionary={}
var selected := ""
var quantity := 1
var mode := "make"
var section := "STRUCTURE"
var memory: Dictionary={}
var mode_buttons: Dictionary={}
var section_buttons: Dictionary={}
var kind_buttons: Array[Button]=[]
var recent_buttons: Dictionary={}
var _sheet: PanelContainer
var _columns: HBoxContainer
var _list: ScrollContainer
var _grid: GridContainer
var _tabs: GridContainer
var _recent: HBoxContainer
var _detail: VBoxContainer
var _contents: VBoxContainer
var _build: Button
var _cancel: Button
var _compact := false
var _swipe: Node
var _material_labels: Dictionary={}
var _quantity_label: Label
var _status: Label
var _detail_item := ""
var _search: LineEdit
var _category: OptionButton
var _ready_only: Button
var _results: Label
var _labels: Dictionary={}
var _card_costs: Dictionary={}

func setup(order: Array, labels: Dictionary, saved: Dictionary={}, start_mode: String="make") -> void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	theme=UI.theme()
	memory=saved;_labels=labels
	mode=start_mode
	section=str(memory.get("section","STRUCTURE"))
	if not BUILDS.SECTIONS.any(func(entry: Array) -> bool:return entry[0]==section):section="STRUCTURE"
	_swipe=preload("res://scripts/menu_swipe.gd").new();add_child(_swipe)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade:=ColorRect.new();shade.color=Color(.015,.04,.06,.94)
	add_child(shade);shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_sheet=PanelContainer.new();add_child(_sheet)
	_sheet.minimum_size_changed.connect(func():_fit.call_deferred())
	var frame:=UI.box(Color("092333"),Color("4f8296"),20);frame.set_content_margin_all(12);_sheet.add_theme_stylebox_override("panel",frame)
	var column:=VBoxContainer.new();column.add_theme_constant_override("separation",8);_sheet.add_child(column)
	var header:=HBoxContainer.new();header.add_theme_constant_override("separation",8);column.add_child(header)
	for entry in [["build","BUILD"],["make","MAKE"]]:
		var button:=_tab_button(entry[1],"",Vector2(118,52),20)
		mode_buttons[entry[0]]=button;header.add_child(button)
		var wanted: String=entry[0]
		button.pressed.connect(func():
			if _swipe.tap_allowed():show_mode(wanted))
	_search=LineEdit.new();_search.name="RecipeSearch";_search.placeholder_text="Search..."
	_search.clear_button_enabled=true;_search.custom_minimum_size=Vector2(110,52);_search.size_flags_horizontal=Control.SIZE_EXPAND_FILL;header.add_child(_search)
	_search.text_changed.connect(func(_value: String):_refresh_cards())
	_ready_only=Button.new();_ready_only.text="Can make now";_ready_only.toggle_mode=true;_ready_only.custom_minimum_size=Vector2(148,52);header.add_child(_ready_only)
	_ready_only.add_theme_stylebox_override("pressed",UI.box(Color("15603f"),GOOD))
	_ready_only.toggled.connect(func(_on: bool):_refresh_cards())
	var close:=Button.new();close.text="Close";close.custom_minimum_size=Vector2(96,52);header.add_child(close);close.pressed.connect(func():
		if _swipe.tap_allowed():closed.emit())
	# The chosen item kind; the tabs below drive it.
	_category=OptionButton.new();_category.visible=false;column.add_child(_category)
	for entry in KINDS:_category.add_item(entry[0])
	_category.item_selected.connect(func(_index: int):_refresh_cards())
	_tabs=GridContainer.new();_tabs.columns=6;_tabs.add_theme_constant_override("h_separation",6);_tabs.add_theme_constant_override("v_separation",6);column.add_child(_tabs)
	for entry in BUILDS.SECTIONS:
		var button:=_tab_button(entry[1],entry[2],Vector2(100,62),16)
		section_buttons[entry[0]]=button;_tabs.add_child(button)
		var wanted: String=entry[0]
		button.pressed.connect(func():
			if _swipe.tap_allowed():show_section(wanted))
	for index in KINDS.size():
		var button:=_tab_button(KINDS[index][0],KINDS[index][1],Vector2(100,62),16)
		kind_buttons.append(button);_tabs.add_child(button)
		var wanted:=index
		button.pressed.connect(func():
			if _swipe.tap_allowed():_category.select(wanted);_search.text="";select_item("");_refresh_cards())
	_recent=HBoxContainer.new();_recent.add_theme_constant_override("separation",6);column.add_child(_recent)
	_columns=HBoxContainer.new();_columns.add_theme_constant_override("separation",12);_columns.size_flags_vertical=Control.SIZE_EXPAND_FILL;column.add_child(_columns)
	_list=ScrollContainer.new();_list.name="RecipeScroll";_list.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_list.size_flags_horizontal=Control.SIZE_EXPAND_FILL;_list.follow_focus=true;_list.scroll_deadzone=10;_columns.add_child(_list)
	var recipes:=VBoxContainer.new();recipes.size_flags_horizontal=Control.SIZE_EXPAND_FILL;recipes.add_theme_constant_override("separation",8);_list.add_child(recipes)
	_results=_label("",15,UI.MUTED);recipes.add_child(_results)
	_grid=GridContainer.new();_grid.columns=6;_grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation",8);_grid.add_theme_constant_override("v_separation",8);recipes.add_child(_grid)
	for entry in order:
		var item:=str(entry)
		if not Inventory.ITEM_RECIPES.has(item) and not Inventory.RECIPES.has(item):continue
		_add_card(item)
	_detail=VBoxContainer.new();_detail.custom_minimum_size.x=330;_detail.add_theme_constant_override("separation",10);_columns.add_child(_detail)
	var detail_scroll:=ScrollContainer.new();detail_scroll.name="MaterialScroll";detail_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;detail_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL;_detail.add_child(detail_scroll)
	_contents=VBoxContainer.new();_contents.size_flags_horizontal=Control.SIZE_EXPAND_FILL;_contents.add_theme_constant_override("separation",10);detail_scroll.add_child(_contents)
	_swipe.areas.assign([_list,detail_scroll])
	var actions:=HBoxContainer.new();actions.add_theme_constant_override("separation",10);_detail.add_child(actions)
	_cancel=Button.new();_cancel.text="Cancel";_cancel.custom_minimum_size.y=56;_cancel.size_flags_horizontal=Control.SIZE_EXPAND_FILL;actions.add_child(_cancel)
	_cancel.pressed.connect(func():
		if _swipe.tap_allowed():select_item(""))
	_build=Button.new();_build.text="Build";_build.custom_minimum_size.y=56;_build.size_flags_horizontal=Control.SIZE_EXPAND_FILL;actions.add_child(_build)
	_build.add_theme_stylebox_override("normal",UI.box(Color("17724a"),GOOD))
	_build.pressed.connect(func():
		if _swipe.tap_allowed() and not selected.is_empty() and not _build.disabled:build_requested.emit(selected,quantity))
	Inventory.changed.connect(_refresh_detail)
	resized.connect(_fit)
	_refresh_detail();_fit();_fit.call_deferred()

func _tab_button(title: String, item: String, minimum: Vector2, font_size: int) -> Button:
	var button:=Button.new();button.custom_minimum_size=minimum;button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var row:=HBoxContainer.new();row.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.alignment=BoxContainer.ALIGNMENT_CENTER
	button.add_child(row);row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);row.offset_left=6;row.offset_right=-6
	if not item.is_empty():row.add_child(_picture(item,36))
	var text:=_label(title,font_size);text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	# A title beside a picture takes its own width; alone it fills and wraps.
	if item.is_empty():text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	else:text.autowrap_mode=TextServer.AUTOWRAP_OFF;text.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	text.size_flags_vertical=Control.SIZE_SHRINK_CENTER;row.add_child(text)
	return button

func _add_card(item: String) -> void:
	var card:=Button.new();card.name="Recipe_"+item;card.custom_minimum_size=Vector2(146,160);card.tooltip_text=_title(item)
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	card.action_mode=BaseButton.ACTION_MODE_BUTTON_RELEASE
	card.mouse_filter=Control.MOUSE_FILTER_PASS;card.clip_contents=true
	var column:=VBoxContainer.new();column.mouse_filter=Control.MOUSE_FILTER_IGNORE;column.add_theme_constant_override("separation",2);card.add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);column.offset_left=5;column.offset_right=-5;column.offset_top=5;column.offset_bottom=-6
	var picture:=_picture(item,64);picture.size_flags_vertical=Control.SIZE_EXPAND_FILL;picture.size_flags_horizontal=Control.SIZE_FILL;column.add_child(picture)
	var title:=_label(_title(item),15);title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;title.autowrap_mode=TextServer.AUTOWRAP_OFF
	title.clip_text=true;title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;column.add_child(title)
	var costs:=HBoxContainer.new();costs.mouse_filter=Control.MOUSE_FILTER_IGNORE;costs.alignment=BoxContainer.ALIGNMENT_CENTER
	costs.custom_minimum_size.y=40;costs.add_theme_constant_override("separation",2);column.add_child(costs);_card_costs[item]=costs
	_grid.add_child(card);cards[item]=card
	card.pressed.connect(func():
		if not _swipe.tap_allowed():return
		select_item(item)
		# A camp piece needs one tap: straight on to placing it.
		if Inventory.RECIPES.has(item) and not _build.disabled:build_requested.emit(item,1))

func _title(item: String) -> String:
	return str(_labels.get(item,GUIDE.label(item)))

func show_mode(wanted: String) -> void:
	mode=wanted;memory["mode"]=wanted
	_search.text=""
	select_item("")
	_refresh_cards()

func show_section(wanted: String) -> void:
	section=wanted;memory["section"]=wanted;mode="build"
	_search.text=""
	select_item("")
	_refresh_cards();_list.scroll_vertical=0

func _costs(item: String) -> Dictionary:
	return Inventory.ITEM_RECIPES.get(item,Inventory.recipe_cost(item))

func _ready_to_make(item: String) -> bool:
	return Inventory.can_craft_item(item) if Inventory.ITEM_RECIPES.has(item) else Inventory.can_afford(item)

func _refresh_cards() -> void:
	if _search==null:return
	var query:=_search.text.strip_edges().to_lower()
	var kind:=_category.get_item_text(_category.selected)
	var building:=mode=="build" and _category.selected==0
	var shown:=0
	for entry in cards:
		var item:=str(entry)
		var piece: bool=Inventory.RECIPES.has(item)
		var ready:=_ready_to_make(item)
		var matches:=false
		if not query.is_empty():
			var searchable:=_title(item)+" "+item+" "+GUIDE.purpose(item)+" "+" ".join(_costs(item).keys())
			matches=searchable.to_lower().contains(query) and (kind=="All items" or GUIDE.category(item)==kind)
		elif building:matches=piece and BUILDS.section_of(item)==section
		elif kind=="All items":matches=not piece
		else:matches=GUIDE.category(item)==kind
		var card: Button=cards[item]
		card.visible=matches and (not _ready_only.button_pressed or ready)
		if card.visible:
			shown+=1
			_paint_card(item,ready)
	var note:=""
	if shown==0:
		if not query.is_empty() or _ready_only.button_pressed:note="Nothing matches. Clear the search or turn off Can make now."
		elif building and section=="HOUSE":note="Modern house pieces appear here."
		else:note="Nothing here yet."
	_results.text=note;_results.visible=not note.is_empty()
	for key in mode_buttons:_mark(mode_buttons[key],key==("build" if building else "make"),Color("ffc44d"))
	for key in section_buttons:
		section_buttons[key].visible=building
		_mark(section_buttons[key],key==section and query.is_empty(),UI.AQUA)
	for index in kind_buttons.size():
		kind_buttons[index].visible=not building
		_mark(kind_buttons[index],index==_category.selected and query.is_empty(),UI.AQUA)
	_refresh_recent(building and query.is_empty())

func _mark(button: Button, on: bool, tint: Color) -> void:
	if button.has_meta("on") and button.get_meta("on")==on:return
	button.set_meta("on",on)
	if not on:
		for state in ["normal","hover"]:button.remove_theme_stylebox_override(state)
		return
	var style:=UI.box(Color("12576a") if tint==UI.AQUA else Color("7a5514"),tint,12);style.set_border_width_all(3);style.set_content_margin_all(6)
	for state in ["normal","hover"]:button.add_theme_stylebox_override(state,style)

func _paint_card(item: String, ready: bool) -> void:
	var card: Button=cards[item]
	var unlocked: bool=Inventory.recipe_unlocked(item)
	var costs:=_costs(item)
	var key:=[ready,unlocked,item==selected]
	for ingredient in costs:key.append(Inventory.total(ingredient))
	key.append(Inventory.total(item))
	if card.get_meta("painted",[])==key:return
	card.set_meta("painted",key)
	var style:=UI.box(Color("12462f") if ready else Color("102a3b"),GOOD if ready else Color("35586a"),14)
	style.set_border_width_all(2 if ready else 1)
	if item==selected:style.border_color=UI.AQUA;style.set_border_width_all(4)
	for state in ["normal","hover"]:card.add_theme_stylebox_override(state,style)
	card.get_child(0).modulate=Color(1,1,1,1) if ready else Color(1,1,1,.78)
	var row: HBoxContainer=_card_costs[item]
	for child in row.get_children():row.remove_child(child);child.queue_free()
	if not unlocked:
		row.add_child(_small("LOCKED · mission",SHORT))
		return
	# Missing materials first, so three chips always show what still has to be found.
	var order: Array=costs.keys()
	order.sort_custom(func(a: String,b: String) -> bool:
		return Inventory.total(a)-int(costs[a])<Inventory.total(b)-int(costs[b]))
	for ingredient in order.slice(0,3 if order.size()<4 else 2):
		var have:=Inventory.total(ingredient);var need:=int(costs[ingredient])
		# Picture over "have/need", so three materials fit under any card.
		var chip:=VBoxContainer.new();chip.mouse_filter=Control.MOUSE_FILTER_IGNORE;chip.custom_minimum_size.x=42;chip.add_theme_constant_override("separation",0);row.add_child(chip)
		var picture:=_picture(str(ingredient),22);picture.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;chip.add_child(picture)
		chip.add_child(_small("%s/%d"%["99+" if have>99 else str(have),need],GOOD if have>=need else SHORT))
	if order.size()>3:row.add_child(_small("+%d"%(order.size()-2),UI.MUTED))

func _small(value: String, color: Color) -> Label:
	var label:=_label(value,13,color);label.autowrap_mode=TextServer.AUTOWRAP_OFF;label.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	return label

func _refresh_recent(wanted: bool) -> void:
	var names: Array=[]
	for entry in memory.get("recent",[]):
		if cards.has(str(entry)) and names.size()<5:names.append(str(entry))
	_recent.visible=wanted and not names.is_empty() and not _compact
	if recent_buttons.keys()==names:return
	for child in _recent.get_children():_recent.remove_child(child);child.queue_free()
	recent_buttons.clear()
	var heading:=_label("RECENT",14,UI.MUTED);heading.autowrap_mode=TextServer.AUTOWRAP_OFF;heading.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	heading.size_flags_vertical=Control.SIZE_SHRINK_CENTER;_recent.add_child(heading)
	for item in names:
		var button:=_tab_button(_title(item),item,Vector2(170,48),14);button.size_flags_horizontal=Control.SIZE_FILL
		_recent.add_child(button);recent_buttons[item]=button
		var wanted_item: String=item
		button.pressed.connect(func():
			if not _swipe.tap_allowed():return
			select_item(wanted_item)
			if not _build.disabled:build_requested.emit(wanted_item,1))

func _label(value: String, font_size: int=18, color: Color=UI.TEXT) -> Label:
	var label:=Label.new();label.text=value;label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",font_size);label.add_theme_color_override("font_color",color)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE;label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return label

func _picture(item: String, extent: float) -> Control:
	var picture:=ItemPicture.new();picture.item=item;picture.custom_minimum_size=Vector2.ONE*extent;picture.mouse_filter=Control.MOUSE_FILTER_IGNORE
	return picture

func _fit() -> void:
	# A deferred resize can arrive after Pause > Quit detached this panel.
	if _sheet==null or not is_inside_tree():return
	var ui_scale:=UI.scale_for(get_viewport())
	var view:=get_viewport_rect().size/ui_scale
	_compact=view.x<660
	_sheet.scale=Vector2.ONE*ui_scale
	_sheet.position=Vector2(12,12)*ui_scale
	_sheet.size=view-Vector2(24,24)
	_list.visible=not _compact or selected.is_empty()
	_detail.visible=not selected.is_empty()
	_detail.custom_minimum_size.x=0 if _compact else 330
	_detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL if _compact else Control.SIZE_FILL
	_tabs.columns=3 if view.x<900 else 6
	_ready_only.text="Can make" if _compact else "Can make now"
	for button in mode_buttons.values():button.custom_minimum_size.x=72 if _compact else 118
	var width:=view.x-24-24-(0 if selected.is_empty() else 342)
	_grid.columns=clampi(floori(width/158.0),2,7)
	if _compact:_recent.visible=false

func select_item(item: String) -> void:
	if not item.is_empty() and not cards.has(item):return
	selected=item
	quantity=1
	# Show the tab the chosen item lives in.
	if not item.is_empty() and _search.text.is_empty():
		if Inventory.RECIPES.has(item):
			mode="build";section=BUILDS.section_of(item);memory["section"]=section;_category.select(0)
		else:
			mode="make"
			if _category.selected!=0 and _category.get_item_text(_category.selected)!=GUIDE.category(item):_category.select(0)
	_refresh_detail();_fit()

func _refresh_detail() -> void:
	if _contents==null:return
	_refresh_cards()
	if _detail_item==selected and not selected.is_empty():_refresh_materials();return
	_detail_item=selected;_material_labels.clear();_quantity_label=null
	for child in _contents.get_children():_contents.remove_child(child);child.queue_free()
	_cancel.visible=not selected.is_empty();_build.visible=not selected.is_empty()
	if selected.is_empty():return
	var heading:=HBoxContainer.new();heading.add_theme_constant_override("separation",8);_contents.add_child(heading)
	heading.add_child(_picture(selected,84));heading.add_child(_label(_title(selected),23))
	var hints: Dictionary={"WindGenerator":"Outdoor wind charges its battery. Walls and ceilings block its rotor. Equip Wire to connect nearby lights, pumps or radios.","Wire":"One Wire connects two metres of cable. Aim at a generator, use, then aim at the equipment and use again.","FishingNet":"Hang off a clear raft edge over the sea. Small fish collect in the weighted net. Aim at it to collect your catch.","Barrel":"Wooden staves, metal bands and rope. Used to build a rain collector.","Torch":"Light from a campfire or lit wall torch. A burning torch lights other fires. Mount on walls or door frames. Burns until dawn.","PlanterPot":"Root crops. Place on a foundation or roof.","TreePot":"Trees. Place on a foundation or roof."}
	hints.SeedDryingTray="Spread wet fruit seeds on this wooden tray. Dry for two minutes, shelter from rain, then collect for your garden."
	_contents.add_child(_label(str(hints.get(selected,GUIDE.purpose(selected))),15,UI.MUTED))
	if Inventory.ITEM_RECIPES.has(selected):
		var amounts:=HBoxContainer.new();amounts.add_theme_constant_override("separation",6);_contents.add_child(amounts)
		for step in [-5,-1,0,1,5]:
			if step==0:
				var value:=_label("QUANTITY  %d"%quantity,16);_quantity_label=value;value.size_flags_horizontal=Control.SIZE_EXPAND_FILL;value.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;amounts.add_child(value)
			else:
				var button:=Button.new();button.text="+%d"%step if step>0 else str(step);button.custom_minimum_size=Vector2(48,48);button.mouse_filter=Control.MOUSE_FILTER_PASS;amounts.add_child(button)
				button.pressed.connect(func():
					if _swipe.tap_allowed():quantity=clampi(quantity+step,1,99);_refresh_materials())
	_contents.add_child(_label("MATERIALS · HAVE / NEED",14,UI.AQUA))
	var costs:=_costs(selected)
	for item in costs:
		var row:=HBoxContainer.new();row.custom_minimum_size.y=34;_contents.add_child(row)
		row.add_child(_picture(str(item),32));row.add_child(_label(GUIDE.label(str(item)),16))
		var count:=_label("",17);_material_labels[item]=count;count.custom_minimum_size.x=96;count.size_flags_horizontal=Control.SIZE_SHRINK_END;count.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT;row.add_child(count)
	_status=_label("",15,SHORT);_contents.add_child(_status)
	_refresh_materials()

func _refresh_materials() -> void:
	if selected.is_empty():return
	if _quantity_label!=null:_quantity_label.text="QUANTITY  %d"%quantity
	var costs:=_costs(selected)
	for item in _material_labels:
		var have:=Inventory.total(item);var need:=int(costs.get(item,0))*quantity
		var count:=_material_labels[item] as Label
		count.text="%d / %d"%[have,need]
		count.add_theme_color_override("font_color",GOOD if have>=need else SHORT)
	var can_build: bool=Inventory.can_craft_item(selected,quantity) if Inventory.ITEM_RECIPES.has(selected) else Inventory.can_afford(selected)
	if Inventory.RECIPES.has(selected):
		_build.text="Place"
	else:
		_build.text="Make ×%d"%quantity if quantity>1 else "Make item"
	_build.disabled=not can_build
	_status.visible=not can_build
	_status.text="Complete your current mission to unlock this." if not Inventory.recipe_unlocked(selected) else ("Gather the missing materials to place this." if Inventory.RECIPES.has(selected) else "Gather the missing materials or free space in your bag.")
