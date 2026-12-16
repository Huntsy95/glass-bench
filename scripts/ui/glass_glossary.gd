class_name GlassGlossary
extends PopupPanel
## "Glass terms" popup: short, friendly definitions (data/tutorial.json "glossary").
## Opened from the tutorial card, the header ? menu and Settings > Help.

const WIDTH := 460
const HEIGHT := 520

var text: RichTextLabel


func _init() -> void:
	name = "GlassGlossary"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := Label.new()
	t.text = "Glass terms"
	t.add_theme_font_size_override("font_size", 18)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := Button.new()
	close.text = "Close"
	close.theme_type_variation = "SmallButton"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(hide)
	head.add_child(close)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(WIDTH - 24, HEIGHT - 70)
	v.add_child(scroll)
	text = RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.scroll_active = false
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.text = bbcode()
	scroll.add_child(text)


static func entries() -> Array:
	return Tutorial.glossary()


static func bbcode() -> String:
	var parts: PackedStringArray = []
	for e in entries():
		parts.append("[b]%s[/b]\n%s" % [Brands.display(String(e.get("term", ""))), Brands.display(String(e.get("text", "")))])
	return "\n\n".join(parts)


func open() -> void:
	var vp := get_parent().get_viewport().get_visible_rect().size if get_parent() != null else Vector2(1440, 900)
	var s := Vector2i(WIDTH, mini(HEIGHT, int(vp.y) - 40))
	popup(Rect2i(Vector2i((Vector2(vp) - Vector2(s)) * 0.5), s))
