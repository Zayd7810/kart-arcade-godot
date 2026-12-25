class_name MenuTheme
extends RefCounted
## Neutral, centralised Theme builder for the main menu and its "Entre amis"
## variant. All colours, focus rings, touch heights and notch-safe margins live
## here so screens can be restyled later without touching layout code.

## Minimum interactive control height for touch screens (>= 48 dp).
const TOUCH_MIN_HEIGHT: float = 56.0
## Minimum outer margin around the menu (also guards against screen notches).
const SAFE_MARGIN_MIN: int = 24

enum VariantKind {
	DEFAULT,
	FRIENDS,
}


## Builds a complete Godot Theme for `variant` (DEFAULT or FRIENDS).
static func build(variant: int = VariantKind.DEFAULT) -> Theme:
	var is_friends := variant == VariantKind.FRIENDS
	var bg_backdrop := Color(0.08, 0.14, 0.11, 0.88) if is_friends else Color(0.08, 0.10, 0.14, 0.88)
	var bg_bar := Color(0.11, 0.21, 0.16, 0.96) if is_friends else Color(0.12, 0.15, 0.21, 0.96)
	var bg_card := Color(0.13, 0.23, 0.18, 0.94) if is_friends else Color(0.14, 0.17, 0.24, 0.94)
	var bg_btn := Color(0.18, 0.31, 0.24, 1.0) if is_friends else Color(0.20, 0.24, 0.33, 1.0)
	var bg_btn_hover := Color(0.24, 0.40, 0.31, 1.0) if is_friends else Color(0.27, 0.32, 0.43, 1.0)
	var bg_btn_press := Color(0.14, 0.25, 0.19, 1.0) if is_friends else Color(0.15, 0.19, 0.27, 1.0)
	var bg_disabled := Color(0.18, 0.20, 0.23, 0.55)
	var border_subtle := Color(0.32, 0.52, 0.40, 1.0) if is_friends else Color(0.33, 0.39, 0.52, 1.0)
	var accent := Color(0.52, 0.92, 0.62, 1.0) if is_friends else Color(0.96, 0.76, 0.24, 1.0)
	var accent_bg := Color(0.24, 0.48, 0.33, 1.0) if is_friends else Color(0.34, 0.29, 0.14, 1.0)
	var focus_color := Color(0.95, 1.0, 0.95, 1.0) if is_friends else Color(1.0, 0.88, 0.45, 1.0)
	var text_main := Color(0.94, 0.96, 0.99, 1.0)
	var text_muted := Color(0.68, 0.74, 0.82, 1.0)
	var text_disabled := Color(0.55, 0.59, 0.65, 0.85)
	var primary_bg := Color(0.18, 0.42, 0.62, 1.0)
	var primary_hover := Color(0.24, 0.51, 0.73, 1.0)
	var friends_tile_bg := Color(0.18, 0.45, 0.29, 1.0)
	var friends_tile_hover := Color(0.24, 0.55, 0.37, 1.0)

	var theme := Theme.new()
	theme.default_font_size = 18

	var focus_box := _box(Color(0.0, 0.0, 0.0, 0.0), focus_color, 3, 10, 4.0)
	var btn_normal := _box(bg_btn, border_subtle, 2, 10, 12.0)
	var btn_hover := _box(bg_btn_hover, accent, 2, 10, 12.0)
	var btn_pressed := _box(bg_btn_press, accent, 2, 10, 12.0)
	var btn_disabled := _box(bg_disabled, Color(0.28, 0.31, 0.36, 0.6), 2, 10, 12.0)

	theme.set_stylebox("normal", "Button", btn_normal)
	theme.set_stylebox("hover", "Button", btn_hover)
	theme.set_stylebox("pressed", "Button", btn_pressed)
	theme.set_stylebox("disabled", "Button", btn_disabled)
	theme.set_stylebox("focus", "Button", focus_box)
	theme.set_color("font_color", "Button", text_main)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_color("font_focus_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", text_disabled)
	theme.set_font_size("font_size", "Button", 18)

	theme.set_stylebox("panel", "PanelContainer", _box(bg_card, border_subtle, 2, 12, 14.0))
	theme.set_stylebox("panel", "Panel", _box(bg_backdrop, Color.TRANSPARENT, 0, 0, 0.0))

	theme.set_stylebox("normal", "LineEdit", _box(bg_btn_press, border_subtle, 2, 10, 10.0))
	theme.set_stylebox("focus", "LineEdit", _box(bg_btn, focus_color, 3, 10, 10.0))
	theme.set_color("font_color", "LineEdit", text_main)
	theme.set_color("font_placeholder_color", "LineEdit", text_muted)
	theme.set_font_size("font_size", "LineEdit", 18)

	theme.set_color("font_color", "Label", text_main)
	theme.set_font_size("font_size", "Label", 18)

	# Panel variations.
	theme.set_type_variation(&"BackdropPanel", &"Panel")
	theme.set_stylebox("panel", "BackdropPanel", _box(bg_backdrop, Color.TRANSPARENT, 0, 0, 0.0))

	theme.set_type_variation(&"TopBarPanel", &"PanelContainer")
	theme.set_stylebox("panel", "TopBarPanel", _box(bg_bar, border_subtle, 2, 12, 8.0))

	theme.set_type_variation(&"HeaderBannerPanel", &"TopBarPanel")

	theme.set_type_variation(&"MoneyBadge", &"PanelContainer")
	theme.set_stylebox("panel", "MoneyBadge", _box(bg_bar, accent, 2, 18, 8.0))

	theme.set_type_variation(&"FriendsBanner", &"PanelContainer")
	theme.set_stylebox("panel", "FriendsBanner", _box(accent_bg, accent, 2, 14, 8.0))

	theme.set_type_variation(&"CardPanel", &"PanelContainer")
	theme.set_stylebox("panel", "CardPanel", _box(bg_card, border_subtle, 2, 12, 16.0))

	theme.set_type_variation(&"SettingCardPanel", &"PanelContainer")
	theme.set_stylebox("panel", "SettingCardPanel", _box(bg_card, border_subtle, 2, 12, 10.0))

	theme.set_type_variation(&"HintPanel", &"PanelContainer")
	theme.set_stylebox("panel", "HintPanel", _box(bg_bar, border_subtle, 1, 10, 8.0))

	theme.set_type_variation(&"HeroPanel", &"PanelContainer")
	theme.set_stylebox("panel", "HeroPanel", _box(Color(bg_card.r, bg_card.g, bg_card.b, 0.35),
			Color(border_subtle.r, border_subtle.g, border_subtle.b, 0.55), 2, 16, 12.0))

	# Tab and sub-tab button variations.
	theme.set_type_variation(&"TabButton", &"Button")
	theme.set_stylebox("normal", "TabButton", _box(bg_btn, Color.TRANSPARENT, 0, 8, 10.0))
	theme.set_stylebox("hover", "TabButton", _box(bg_btn_hover, border_subtle, 2, 8, 10.0))
	theme.set_stylebox("pressed", "TabButton", _box(bg_btn_press, accent, 2, 8, 10.0))
	theme.set_stylebox("focus", "TabButton", focus_box)
	theme.set_color("font_color", "TabButton", text_muted)
	theme.set_font_size("font_size", "TabButton", 18)

	theme.set_type_variation(&"ActiveTabButton", &"Button")
	theme.set_stylebox("normal", "ActiveTabButton", _box(accent_bg, accent, 2, 8, 10.0))
	theme.set_stylebox("hover", "ActiveTabButton", _box(accent_bg.lightened(0.08), accent, 2, 8, 10.0))
	theme.set_stylebox("pressed", "ActiveTabButton", _box(accent_bg, accent, 2, 8, 10.0))
	theme.set_stylebox("focus", "ActiveTabButton", focus_box)
	theme.set_color("font_color", "ActiveTabButton", Color.WHITE)
	theme.set_font_size("font_size", "ActiveTabButton", 18)

	theme.set_type_variation(&"SubTabButton", &"TabButton")
	theme.set_type_variation(&"ActiveSubTabButton", &"ActiveTabButton")

	# Home and Friends tile variations.
	theme.set_type_variation(&"TileButton", &"Button")
	theme.set_stylebox("normal", "TileButton", _box(bg_btn, border_subtle, 2, 14, 16.0))
	theme.set_stylebox("hover", "TileButton", _box(bg_btn_hover, accent, 2, 14, 16.0))
	theme.set_stylebox("pressed", "TileButton", _box(bg_btn_press, accent, 2, 14, 16.0))
	theme.set_stylebox("focus", "TileButton", focus_box)
	theme.set_font_size("font_size", "TileButton", 22)

	theme.set_type_variation(&"PrimaryTileButton", &"TileButton")
	theme.set_stylebox("normal", "PrimaryTileButton", _box(primary_bg, border_subtle, 2, 14, 16.0))
	theme.set_stylebox("hover", "PrimaryTileButton", _box(primary_hover, accent, 2, 14, 16.0))
	theme.set_stylebox("pressed", "PrimaryTileButton", _box(primary_bg.darkened(0.15), accent, 2, 14, 16.0))
	theme.set_stylebox("focus", "PrimaryTileButton", focus_box)

	theme.set_type_variation(&"FriendsTileButton", &"TileButton")
	theme.set_stylebox("normal", "FriendsTileButton", _box(friends_tile_bg, border_subtle, 2, 14, 16.0))
	theme.set_stylebox("hover", "FriendsTileButton", _box(friends_tile_hover, accent, 2, 14, 16.0))
	theme.set_stylebox("pressed", "FriendsTileButton", _box(friends_tile_bg.darkened(0.15), accent, 2, 14, 16.0))
	theme.set_stylebox("focus", "FriendsTileButton", focus_box)

	theme.set_type_variation(&"DisabledTileButton", &"Button")
	theme.set_stylebox("normal", "DisabledTileButton", btn_disabled)
	theme.set_stylebox("disabled", "DisabledTileButton", btn_disabled)
	theme.set_stylebox("focus", "DisabledTileButton", focus_box)
	theme.set_color("font_disabled_color", "DisabledTileButton", text_disabled)
	theme.set_font_size("font_size", "DisabledTileButton", 22)

	# Collection chip buttons.
	theme.set_type_variation(&"ChipButton", &"Button")
	theme.set_stylebox("normal", "ChipButton", _box(bg_btn, border_subtle, 2, 10, 10.0))
	theme.set_stylebox("hover", "ChipButton", _box(bg_btn_hover, accent, 2, 10, 10.0))
	theme.set_stylebox("focus", "ChipButton", focus_box)
	theme.set_font_size("font_size", "ChipButton", 17)

	theme.set_type_variation(&"ActiveChipButton", &"Button")
	theme.set_stylebox("normal", "ActiveChipButton", _box(accent_bg, accent, 3, 10, 10.0))
	theme.set_stylebox("hover", "ActiveChipButton", _box(accent_bg.lightened(0.08), accent, 3, 10, 10.0))
	theme.set_stylebox("pressed", "ActiveChipButton", _box(accent_bg, accent, 3, 10, 10.0))
	theme.set_stylebox("focus", "ActiveChipButton", focus_box)
	theme.set_color("font_color", "ActiveChipButton", Color.WHITE)
	theme.set_font_size("font_size", "ActiveChipButton", 17)

	theme.set_type_variation(&"ActionButton", &"Button")
	theme.set_stylebox("normal", "ActionButton", _box(bg_btn, accent, 2, 10, 12.0))
	theme.set_stylebox("hover", "ActionButton", _box(bg_btn_hover, accent, 2, 10, 12.0))
	theme.set_stylebox("focus", "ActionButton", focus_box)
	theme.set_font_size("font_size", "ActionButton", 18)

	theme.set_type_variation(&"ChoiceButton", &"Button")
	theme.set_stylebox("normal", "ChoiceButton", _box(bg_btn, border_subtle, 2, 10, 10.0))
	theme.set_stylebox("hover", "ChoiceButton", _box(bg_btn_hover, accent, 2, 10, 10.0))
	theme.set_stylebox("pressed", "ChoiceButton", _box(bg_btn_press, accent, 2, 10, 10.0))
	theme.set_stylebox("disabled", "ChoiceButton", btn_disabled)
	theme.set_stylebox("focus", "ChoiceButton", focus_box)
	theme.set_font_size("font_size", "ChoiceButton", 17)

	theme.set_type_variation(&"SelectedChoiceButton", &"Button")
	theme.set_stylebox("normal", "SelectedChoiceButton", _box(accent_bg, accent, 3, 10, 10.0))
	theme.set_stylebox("hover", "SelectedChoiceButton", _box(accent_bg.lightened(0.08), accent, 3, 10, 10.0))
	theme.set_stylebox("pressed", "SelectedChoiceButton", _box(accent_bg, accent, 3, 10, 10.0))
	theme.set_stylebox("disabled", "SelectedChoiceButton", btn_disabled)
	theme.set_stylebox("focus", "SelectedChoiceButton", focus_box)
	theme.set_color("font_color", "SelectedChoiceButton", Color.WHITE)
	theme.set_font_size("font_size", "SelectedChoiceButton", 17)

	var launch_bg := friends_tile_bg if is_friends else primary_bg
	var launch_hover := friends_tile_hover if is_friends else primary_hover
	theme.set_type_variation(&"LaunchButton", &"Button")
	theme.set_stylebox("normal", "LaunchButton", _box(launch_bg, accent, 3, 12, 14.0))
	theme.set_stylebox("hover", "LaunchButton", _box(launch_hover, accent, 3, 12, 14.0))
	theme.set_stylebox("pressed", "LaunchButton", _box(launch_bg.darkened(0.15), accent, 3, 12, 14.0))
	theme.set_stylebox("disabled", "LaunchButton", btn_disabled)
	theme.set_stylebox("focus", "LaunchButton", focus_box)
	theme.set_color("font_color", "LaunchButton", Color.WHITE)
	theme.set_font_size("font_size", "LaunchButton", 22)

	theme.set_type_variation(&"CollapseButton", &"Button")
	theme.set_stylebox("normal", "CollapseButton", _box(bg_bar, border_subtle, 2, 10, 10.0))
	theme.set_stylebox("hover", "CollapseButton", _box(bg_btn_hover, accent, 2, 10, 10.0))
	theme.set_stylebox("pressed", "CollapseButton", _box(bg_btn_press, accent, 2, 10, 10.0))
	theme.set_stylebox("focus", "CollapseButton", focus_box)
	theme.set_color("font_color", "CollapseButton", accent)
	theme.set_font_size("font_size", "CollapseButton", 18)

	theme.set_type_variation(&"ListItemButton", &"Button")
	theme.set_stylebox("normal", "ListItemButton", _box(bg_btn_press, border_subtle, 1, 8, 10.0))
	theme.set_stylebox("hover", "ListItemButton", _box(bg_btn_hover, accent, 2, 8, 10.0))
	theme.set_stylebox("pressed", "ListItemButton", _box(bg_btn, accent, 2, 8, 10.0))
	theme.set_stylebox("focus", "ListItemButton", focus_box)
	theme.set_font_size("font_size", "ListItemButton", 17)

	theme.set_type_variation(&"SelectedListItemButton", &"Button")
	theme.set_stylebox("normal", "SelectedListItemButton", _box(accent_bg, accent, 2, 8, 10.0))
	theme.set_stylebox("hover", "SelectedListItemButton", _box(accent_bg.lightened(0.08), accent, 2, 8, 10.0))
	theme.set_stylebox("pressed", "SelectedListItemButton", _box(accent_bg, accent, 2, 8, 10.0))
	theme.set_stylebox("focus", "SelectedListItemButton", focus_box)
	theme.set_color("font_color", "SelectedListItemButton", Color.WHITE)
	theme.set_font_size("font_size", "SelectedListItemButton", 17)

	# Label variations.
	theme.set_type_variation(&"TitleLabel", &"Label")
	theme.set_color("font_color", "TitleLabel", accent)
	theme.set_font_size("font_size", "TitleLabel", 24)

	theme.set_type_variation(&"SectionLabel", &"Label")
	theme.set_color("font_color", "SectionLabel", accent)
	theme.set_font_size("font_size", "SectionLabel", 18)

	theme.set_type_variation(&"SubtitleLabel", &"Label")
	theme.set_color("font_color", "SubtitleLabel", text_muted)
	theme.set_font_size("font_size", "SubtitleLabel", 16)

	theme.set_type_variation(&"HintLabel", &"Label")
	theme.set_color("font_color", "HintLabel", text_muted)
	theme.set_font_size("font_size", "HintLabel", 16)

	theme.set_type_variation(&"ErrorLabel", &"Label")
	theme.set_color("font_color", "ErrorLabel", Color(1.0, 0.48, 0.44, 1.0))
	theme.set_font_size("font_size", "ErrorLabel", 16)

	theme.set_type_variation(&"MoneyLabel", &"Label")
	theme.set_color("font_color", "MoneyLabel", accent)
	theme.set_font_size("font_size", "MoneyLabel", 18)

	theme.set_type_variation(&"BannerLabel", &"Label")
	theme.set_color("font_color", "BannerLabel", Color.WHITE)
	theme.set_font_size("font_size", "BannerLabel", 18)

	return theme


## Applies notch-safe canvas margins to `margins` for `viewport_size`.
static func apply_safe_margins(margins: MarginContainer, viewport_size: Vector2) -> void:
	if margins == null:
		return
	var values := safe_margins(viewport_size)
	margins.add_theme_constant_override("margin_left", values["left"])
	margins.add_theme_constant_override("margin_top", values["top"])
	margins.add_theme_constant_override("margin_right", values["right"])
	margins.add_theme_constant_override("margin_bottom", values["bottom"])


## Safe margins in canvas coordinates (>= SAFE_MARGIN_MIN on every edge),
## expanding for screen cutouts/notches when DisplayServer reports a narrower
## safe area inside the window.
static func safe_margins(viewport_size: Vector2) -> Dictionary[String, int]:
	var margins: Dictionary[String, int] = {
		"left": SAFE_MARGIN_MIN,
		"top": SAFE_MARGIN_MIN,
		"right": SAFE_MARGIN_MIN,
		"bottom": SAFE_MARGIN_MIN,
	}
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if safe.size.x > 0 and safe.size.y > 0 and win.x > 0 and win.y > 0 \
			and safe.size.x <= win.x and safe.size.y <= win.y and viewport_size.x > 0.0 and viewport_size.y > 0.0:
		var sx := viewport_size.x / float(win.x)
		var sy := viewport_size.y / float(win.y)
		margins["left"] = maxi(SAFE_MARGIN_MIN, ceili(float(safe.position.x) * sx))
		margins["top"] = maxi(SAFE_MARGIN_MIN, ceili(float(safe.position.y) * sy))
		margins["right"] = maxi(SAFE_MARGIN_MIN, ceili(float(win.x - safe.end.x) * sx))
		margins["bottom"] = maxi(SAFE_MARGIN_MIN, ceili(float(win.y - safe.end.y) * sy))
	return margins


static func _box(bg: Color, border: Color, border_width: int, radius: int, margin: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(margin)
	return box
