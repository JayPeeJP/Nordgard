class_name ResidentDialogue
extends PanelContainer

enum Page { TALK, TRADE, GIFT, HELP, EQUIPMENT, LIVESTOCK, MARKET }

@onready var title_label: Label = $Margin/Content/Header/Name
@onready var close_button: Button = $Margin/Content/Header/Close
@onready var info_label: Label = $Margin/Content/Info
@onready var life_label: Label = $Margin/Content/Life
@onready var market_tab: Button = $Margin/Content/Tabs/Market
@onready var market_controls: VBoxContainer = $Margin/Content/MarketControls
@onready var market_funds: Label = $Margin/Content/MarketControls/Funds
@onready var market_side: OptionButton = $Margin/Content/MarketControls/Options/Side
@onready var market_quantity: SpinBox = $Margin/Content/MarketControls/Options/Quantity
@onready var livestock_tab: Button = $Margin/Content/Tabs/Livestock
@onready var equipment_tab: Button = $Margin/Content/Tabs/Equipment
@onready var help_tab: Button = $Margin/Content/Tabs/Help
@onready var speech: Label = $Margin/Content/Speech
@onready var talk_tab: Button = $Margin/Content/Tabs/Talk
@onready var trade_tab: Button = $Margin/Content/Tabs/Trade
@onready var gift_tab: Button = $Margin/Content/Tabs/Gift
@onready var choices: VBoxContainer = $Margin/Content/Scroll/Choices
@onready var scroll: ScrollContainer = $Margin/Content/Scroll
@onready var status_label: Label = $Margin/Content/Status

var resident: VillageResident
var page: Page = Page.TALK
var choice_buttons: Array[Button] = []
var _last_day := -1
var _last_activity := -1
var _trade_equipment_count := 0
var market_goods: Dictionary = {}
var market_equipment: Dictionary = {}
var market_orders: Dictionary = {}
var market_empty: Label


func _ready() -> void:
	hide()
	set_process(false)
	close_button.pressed.connect(close_panel)
	talk_tab.pressed.connect(_set_page.bind(Page.TALK))
	trade_tab.pressed.connect(_set_page.bind(Page.TRADE))
	gift_tab.pressed.connect(_set_page.bind(Page.GIFT))
	help_tab.pressed.connect(_set_page.bind(Page.HELP))
	equipment_tab.pressed.connect(_set_page.bind(Page.EQUIPMENT))
	livestock_tab.pressed.connect(_set_page.bind(Page.LIVESTOCK))
	market_tab.pressed.connect(_set_page.bind(Page.MARKET))
	market_side.add_item("Selg varer", 0)
	market_side.add_item("Kjøp varer / bestill", 1)
	market_side.item_selected.connect(func(_index: int) -> void: _market_mode_changed())
	market_quantity.value_changed.connect(func(_value: float) -> void: _refresh())
	VillageEconomy.changed.connect(_refresh)
	Weather.weather_changed.connect(func(_weather: String, _temperature: float) -> void: _refresh())
	HouseEquipment.equipment_changed.connect(_refresh)
	VillageLife.life_changed.connect(_resident_changed)
	Inventory.inventory_changed.connect(_refresh)
	VillageSocial.resident_changed.connect(_resident_changed)
	GameTime.time_changed.connect(_clock_changed)
	SurvivalFailure.state_changed.connect(_survival_changed)


func open_for(target: Node) -> void:
	if not target is VillageResident or not target.can_use():
		return
	resident = target
	show()
	set_process(true)
	_last_day = GameTime.total_day
	_last_activity = int(resident.activity)
	title_label.text = resident.profile.display_name + " – " + resident.profile.occupation
	speech.text = VillageSocial.greeting(resident.profile.resident_id)
	var seller := VillageSocial.equipment_seller()
	if resident.profile.resident_id == seller and (not HouseEquipment.has_equipment(HouseEquipment.CELLAR) or not HouseEquipment.has_equipment(HouseEquipment.RACK)):
		speech.text += " Jeg selger jordkjeller og tørkestativ under Byttehandel."
	if resident.profile.resident_id == seller:
		speech.text += " Dyr, fôr og såkorn finner du under Dyr og fôr."
	speech.text += " Under Handel kan vi handle med skilling."
	_set_page(Page.TALK)


func _input(event: InputEvent) -> void:
	if visible and (event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel")):
		get_viewport().set_input_as_handled()
		close_panel()


func _process(_delta: float) -> void:
	if not _can_use():
		close_panel()
	elif _last_activity != int(resident.activity) or _last_day != GameTime.total_day:
		_last_activity = int(resident.activity)
		_last_day = GameTime.total_day
		_refresh()


func _can_use() -> bool:
	return is_instance_valid(resident) and resident.can_use()


func close_panel() -> void:
	var focused := get_viewport().gui_get_focus_owner()
	if focused != null and is_ancestor_of(focused):
		focused.release_focus()
	hide()
	set_process(false)
	resident = null


func _set_page(next: Page) -> void:
	if not _can_use():
		close_panel()
		return
	page = next
	market_controls.visible = page == Page.MARKET
	speech.visible = page != Page.MARKET
	market_goods.clear()
	market_equipment.clear()
	market_orders.clear()
	market_empty = null
	status_label.text = ""
	for child in choices.get_children():
		choices.remove_child(child)
		child.queue_free()
	choice_buttons.clear()
	_trade_equipment_count = 0
	match page:
		Page.TALK:
			_add_choice("Hva arbeider du med?", _ask.bind("work"))
			_add_choice("Hvordan er livet i bygda?", _ask.bind("community"))
			_add_choice("Hva synes du om været?", _ask.bind("weather"))
			_add_choice("Hvordan forbereder du deg til vinteren?", _ask.bind("winter"))
			_add_choice("Jeg vil gjerne bidra i bygda.", _intention.bind(true))
			_add_choice("Jeg passer helst meg selv.", _intention.bind(false))
		Page.TRADE:
			# Show purchases first so the player does not have to discover
			# a separate equipment tab or scroll past ordinary barter.
			if resident.profile.resident_id == VillageSocial.equipment_seller():
				_trade_equipment_count = HouseEquipment.OFFERS.size()
				_add_equipment_choices()
			for index in range(resident.profile.trade_offers.size()):
				_add_choice("", _trade.bind(index))
		Page.GIFT:
			for item_id in VillageSocial.GOODS:
				_add_choice("", _gift.bind(item_id))
		Page.HELP:
			for kind in VillageLife.KINDS:
				_add_choice("", _accept_help.bind(kind))
			for item_id in VillageSocial.GOODS:
				_add_choice("", _deliver_help.bind(item_id))
		Page.EQUIPMENT:
			_add_equipment_choices()
		Page.LIVESTOCK:
			for offer_id in LivestockCatalog.MARKET_OFFERS:
				_add_choice("", _buy_livestock.bind(offer_id))
		Page.MARKET:
			market_side.select(0)
			market_quantity.set_value_no_signal(1)
			for item_id in VillageEconomy.PRICES:
				market_goods[item_id] = _add_choice("", _cash_trade.bind(item_id))
			for equipment_id in HouseEquipment.OFFERS:
				market_equipment[equipment_id] = _add_choice("", _cash_equipment.bind(equipment_id))
			for order_id in LivestockCatalog.MARKET_OFFERS:
				if order_id != "sell_wool":
					market_orders[order_id] = _add_choice("", _cash_order.bind(order_id))
			market_empty = Label.new()
			market_empty.text = "Ingen aktuelle varer."
			choices.add_child(market_empty)
	scroll.scroll_vertical = 0
	_refresh()


func _add_equipment_choices() -> void:
	for id in HouseEquipment.OFFERS:
		_add_choice("", _buy_equipment.bind(id))


func _add_choice(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.custom_minimum_size.y = 60 if page == Page.MARKET else 34
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	button.pressed.connect(action)
	choices.add_child(button)
	choice_buttons.append(button)
	return button


func _refresh() -> void:
	if not visible or not _can_use():
		return
	var id := resident.profile.resident_id
	info_label.text = "%s  |  Tillit: %d/100 (%s)" % [resident.activity_text(), VillageSocial.trust(id), VillageSocial.trust_label(id)]
	talk_tab.button_pressed = page == Page.TALK
	trade_tab.button_pressed = page == Page.TRADE
	gift_tab.button_pressed = page == Page.GIFT
	help_tab.button_pressed = page == Page.HELP
	equipment_tab.button_pressed = page == Page.EQUIPMENT
	livestock_tab.button_pressed = page == Page.LIVESTOCK
	market_tab.button_pressed = page == Page.MARKET
	var seller := VillageSocial.equipment_seller()
	livestock_tab.tooltip_text = "Dyr, fôr, såkorn og ullhandel" if id == seller else ("Bestilles hos " + VillageSocial.PROFILES[seller].display_name if not seller.is_empty() else "Ingen selger tilgjengelig.")
	equipment_tab.tooltip_text = "Kjøp jordkjeller og tørkestativ her" if id == seller else ("Utstyr bestilles hos " + VillageSocial.PROFILES[seller].display_name if not seller.is_empty() else "Ingen utstyrsselger tilgjengelig.")
	life_label.text = VillageLife.status_text(id)
	match page:
		Page.TALK:
			for i in [4, 5]:
				choice_buttons[i].disabled = not VillageSocial.can_choose(id)
				choice_buttons[i].tooltip_text = "Allerede snakket om dette i dag." if choice_buttons[i].disabled else "Påvirker tilliten én gang per dag."
		Page.TRADE:
			var expected_count: int = HouseEquipment.OFFERS.size() if id == seller else 0
			if _trade_equipment_count != expected_count:
				# The previous seller may have died during a conversation.
				_set_page(Page.TRADE)
				return
			if _trade_equipment_count > 0:
				_refresh_equipment_choices()
			for index in range(resident.profile.trade_offers.size()):
				var offer := VillageSocial.offer_details(id, index)
				var status := VillageSocial.trade_status(resident, index)
				var button := choice_buttons[index + _trade_equipment_count]
				var receive_item := ItemDatabase.get_item(offer["receive"])
				var stock := VillageSocial.stock_amount(id, offer["receive"])
				button.text = "Gi %d × %s  →  Få %d × %s\nLager: %d" % [offer["cost"], ItemDatabase.get_item(offer["give"]).display_name, offer["amount"], receive_item.display_name, stock]
				if receive_item.is_perishable() and stock > 0:
					button.text += " | Eldste: ca. %d d i sekken" % VillageSocial.stock_days(id, receive_item.item_id)
				if not status["ok"]:
					button.text += "\n" + status["reason"]
				button.disabled = not status["ok"]
				button.tooltip_text = "Rabatt ved 50 tillit." if status["ok"] else status["reason"]
		Page.GIFT:
			for i in range(choice_buttons.size()):
				var item_id: String = VillageSocial.GOODS[i]
				var status := VillageSocial.gift_status(resident, item_id)
				var button := choice_buttons[i]
				button.text = "Gi 1 × %s (du har %d)" % [ItemDatabase.get_item(item_id).display_name, Inventory.get_amount(item_id)]
				if not status["ok"]:
					button.text += " – " + status["reason"]
				button.disabled = not status["ok"]

		Page.HELP:
			for i in range(VillageLife.KINDS.size()):
				var kind: String = VillageLife.KINDS[i]
				var button := choice_buttons[i]
				button.text = VillageLife.request_text(id, kind)
				button.disabled = not VillageLife.can_accept(id, kind)
				if not button.disabled:
					button.text += "\nGodta oppdrag"
			for i in range(VillageSocial.GOODS.size()):
				var item_id: String = VillageSocial.GOODS[i]
				var status := VillageLife.delivery_status(resident, item_id)
				var button := choice_buttons[i + VillageLife.KINDS.size()]
				button.text = "Lever " + ItemDatabase.get_item(item_id).display_name
				if status["ok"]:
					button.text += " × %d" % status["quantity"]
				else:
					button.text += " – " + status["reason"]
				button.disabled = not status["ok"]

		Page.EQUIPMENT:
			_refresh_equipment_choices()
		Page.LIVESTOCK:
			_refresh_livestock_choices()
		Page.MARKET:
			_refresh_market()


func _refresh_equipment_choices() -> void:
	var index := 0
	for equipment_id in HouseEquipment.OFFERS:
		var offer: Dictionary = HouseEquipment.OFFERS[equipment_id]
		var status := VillageSocial.equipment_status(resident, equipment_id)
		var button := choice_buttons[index]
		button.text = "Kjøp %s – %d ved (du har %d)\n%s" % [offer["name"], offer["cost"], Inventory.get_amount("wood"), offer["description"]]
		if not status["ok"]:
			button.text += "\n" + status["reason"]
		button.disabled = not status["ok"]
		button.tooltip_text = status["reason"]
		index += 1


func _ask(topic: String) -> void:
	if not _can_use():
		close_panel()
		return
	speech.text = VillageSocial.dialogue_line(resident.profile.resident_id, topic)
	if topic == "community":
		for id in VillageSocial.PROFILES:
			if not VillageLife.is_alive(id):
				speech.text += " Vi savner " + VillageSocial.PROFILES[id].display_name + "."
	status_label.text = ""


func _intention(helpful: bool) -> void:
	if not _can_use():
		close_panel()
		return
	var id := resident.profile.resident_id
	var before := VillageSocial.trust(id)
	speech.text = VillageSocial.choose_intention(resident, helpful)
	var change := VillageSocial.trust(id) - before
	status_label.text = "%+d tillit" % change if change != 0 else "Ingen endring i tillit."
	_refresh()


func _trade(index: int) -> void:
	if not _can_use():
		close_panel()
		return
	var result := VillageSocial.trade(resident, index)
	status_label.text = result["reason"]
	_refresh()


func _gift(item_id: String) -> void:
	if not _can_use():
		close_panel()
		return
	var result := VillageSocial.give_gift(resident, item_id)
	status_label.text = result["reason"]
	_refresh()


func _resident_changed(id: String) -> void:
	if is_instance_valid(resident) and (resident.profile.resident_id == id or page in [Page.EQUIPMENT, Page.TRADE, Page.LIVESTOCK, Page.MARKET]):
		_refresh()


func _clock_changed(_day: int, _hour: int, _minute: int) -> void:
	if not visible:
		return
	if not _can_use():
		close_panel()
	elif _last_day != GameTime.total_day or _last_activity != int(resident.activity):
		_last_day = GameTime.total_day
		_last_activity = int(resident.activity)
		_refresh()


func _survival_changed() -> void:
	if SurvivalFailure.dead:
		close_panel()


func _accept_help(kind: String) -> void:
	if not _can_use():
		close_panel()
		return
	var result := VillageLife.accept_request(resident, kind)
	status_label.text = result["reason"]
	_refresh()


func _deliver_help(item_id: String) -> void:
	if not _can_use():
		close_panel()
		return
	var result := VillageLife.deliver(resident, item_id)
	status_label.text = result["reason"]
	_refresh()


func _buy_equipment(id: String) -> void:
	if not _can_use():
		close_panel()
		return
	var result := VillageSocial.buy_equipment(resident, id)
	status_label.text = result["reason"]
	_refresh()

func _market() -> LivestockMarket:
	var world := get_tree().current_scene
	return world.get_node_or_null("LivestockMarket") as LivestockMarket if world != null else null


func _refresh_livestock_choices() -> void:
	var market := _market()
	if market == null:
		return
	var index := 0
	for id in LivestockCatalog.MARKET_OFFERS:
		var offer: Dictionary = LivestockCatalog.MARKET_OFFERS[id]
		var status := market.order_status(resident, id)
		var button := choice_buttons[index]
		var label := "Kjøp %s" % offer["name"] if offer["receive"] == "" else ("%s × %d" % [offer["name"], offer["amount"]])
		button.text = "%s – gi %d %s (du har %d) | %d igjen i dag" % [label, offer["cost"], ItemDatabase.get_item(offer["give"]).display_name.to_lower(), Inventory.get_amount(offer["give"]), market.remaining(id)]
		if not status["ok"]:
			button.text += "\n" + status["reason"]
		button.disabled = not status["ok"]
		button.tooltip_text = status["reason"]
		index += 1


func _buy_livestock(id: String) -> void:
	if not _can_use():
		close_panel()
		return
	var market := _market()
	if market == null:
		return
	var result := market.buy(resident, id)
	status_label.text = result["reason"]
	_refresh()


func _market_mode_changed() -> void:
	scroll.scroll_vertical = 0
	status_label.text = ""
	_refresh()


func _refresh_market() -> void:
	var id := resident.profile.resident_id
	var buying := market_side.selected == 1
	var quantity := int(market_quantity.value)
	var seller := VillageSocial.equipment_seller()
	var show_orders := buying and id == seller
	var visible_count := 0
	market_funds.text = "Din pengepung: %d skilling  |  %s: %d skilling" % [VillageEconomy.wallet, resident.profile.display_name, VillageEconomy.purse(id)]
	var days_until_export := (VillageEconomy.EXPORT_INTERVAL - GameTime.total_day % VillageEconomy.EXPORT_INTERVAL) % VillageEconomy.EXPORT_INTERVAL
	if days_until_export == 0 and (GameTime.hour >= 17 or VillageEconomy.last_export_day == GameTime.total_day):
		days_until_export = VillageEconomy.EXPORT_INTERVAL
	market_funds.tooltip_text = "Omreisende handelsfolk kjøper bare reelt overskudd. Neste handelsdag: %s." % ("i dag kl. 17" if days_until_export == 0 else "om %d dager" % days_until_export)
	for item_id in market_goods:
		var button: Button = market_goods[item_id]
		var held := Inventory.get_amount(item_id)
		var stock := VillageSocial.stock_amount(id, item_id)
		button.visible = stock > 0 if buying else held > 0
		if not button.visible:
			continue
		visible_count += 1
		var item := ItemDatabase.get_item(item_id)
		var price := VillageEconomy.unit_price(id, item_id, buying)
		var status := VillageEconomy.trade_status(resident, item_id, quantity, buying)
		button.text = "%s %d × %s – %d skilling (%d/stk)\nDu har: %d | Lager: %d" % ["Kjøp" if buying else "Selg", quantity, item.display_name, quantity * price, price, held, stock]
		if buying and item.is_perishable():
			button.text += " | Eldste: %d d" % VillageSocial.stock_days(id, item_id)
		if not status["ok"]:
			button.text += "\n" + status["reason"]
		button.disabled = not status["ok"]
		button.tooltip_text = "Pris etter lager, årstid, behov og tillit." if status["ok"] else status["reason"]
	for equipment_id in market_equipment:
		var button: Button = market_equipment[equipment_id]
		button.visible = show_orders and not HouseEquipment.has_equipment(equipment_id)
		if not button.visible:
			continue
		visible_count += 1
		var offer: Dictionary = HouseEquipment.OFFERS[equipment_id]
		var status := VillageSocial.equipment_status(resident, equipment_id, true)
		button.text = "Bestill %s – %d skilling\n%s" % [offer["name"], VillageEconomy.service_price(id, offer["cost"]), offer["description"]]
		button.disabled = not status["ok"]
		if button.disabled:
			button.text += "\n" + status["reason"]
	var market := _market()
	for order_id in market_orders:
		var button: Button = market_orders[order_id]
		button.visible = show_orders and market != null
		if not button.visible:
			continue
		visible_count += 1
		var offer: Dictionary = LivestockCatalog.MARKET_OFFERS[order_id]
		var status := market.order_status(resident, order_id, true)
		button.text = "Bestill %s%s – %d skilling | %d igjen i dag" % [offer["name"], " × %d" % offer["amount"] if offer["receive"] != "" else "", VillageEconomy.service_price(id, offer["cost"]), market.remaining(order_id)]
		button.disabled = not status["ok"]
		if button.disabled:
			button.text += "\n" + status["reason"]
	if is_instance_valid(market_empty):
		market_empty.visible = visible_count == 0


func _cash_trade(item_id: String) -> void:
	if not _can_use():
		close_panel()
		return
	var result := VillageEconomy.trade(resident, item_id, int(market_quantity.value), market_side.selected == 1)
	status_label.text = result["reason"]
	_refresh()


func _cash_equipment(id: String) -> void:
	if not _can_use():
		close_panel()
		return
	var result := VillageSocial.buy_equipment(resident, id, true)
	status_label.text = result["reason"]
	_refresh()


func _cash_order(id: String) -> void:
	if not _can_use():
		close_panel()
		return
	var market := _market()
	if market == null:
		return
	var result := market.buy(resident, id, true)
	status_label.text = result["reason"]
	_refresh()
