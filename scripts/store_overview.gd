extends CanvasLayer
const RetroTheme = preload("res://scripts/retro_theme.gd")

signal dismissed
var enter_button: Button

func _ready() -> void:
	layer = 5
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.045, 0.08, 0.86)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 760
	card.add_theme_stylebox_override("panel", RetroTheme.surface(RetroTheme.NAVY, RetroTheme.BORDER, 14, 28))
	center.add_child(card)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 13)
	card.add_child(rows)
	rows.add_child(RetroTheme.logo(66))
	var title := Label.new()
	title.text = "Welcome to Retro Rentals"
	title.add_theme_font_size_override("font_size", 35)
	RetroTheme.ink(title, "font_color", RetroTheme.GOLD)
	rows.add_child(title)
	for line in [
		"Browse the shelves: use your remote to move and turn. Face a shelf and press Select to browse, or tap a cover on your phone.",
		"Find a Movie or Checkout: search for a title and follow the floating arrows. Checkout also opens your rental queue.",
		"Continue Watching: pick up a title where you left off.",
		"Settings: use the computer in the front-right corner, near Checkout.",
	]:
		var label := Label.new()
		label.text = line
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_font_size_override("font_size", 21)
		RetroTheme.ink(label, "font_color", RetroTheme.CREAM)
		rows.add_child(label)
	enter_button = Button.new()
	enter_button.text = "Enter store"
	enter_button.custom_minimum_size.y = 55
	RetroTheme.button(enter_button, true)
	enter_button.pressed.connect(func(): dismissed.emit())
	rows.add_child(enter_button)
	hide()

func open() -> void:
	show()
	enter_button.grab_focus()
