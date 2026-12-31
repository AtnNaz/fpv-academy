class_name ResultScreen
extends MenuScreen
## Summary after a lesson, a race or a free flight.

signal retry_requested
signal next_requested
signal menu_requested
signal replay_requested

## Set before present(): whether the flight was recorded.
var can_replay := false
var menu_text := "RESULT_MENU"

var _headline := UIStyle.label("", 84, UIStyle.TEXT, UIStyle.bold())
var _remark := UIStyle.label("", 28, UIStyle.MUTED)
var _title := UIStyle.label("", 34, UIStyle.TEXT, UIStyle.bold())
var _stars := StarRow.new(0, 30.0)
var _grid := GridContainer.new()
var _retry: Button
var _next: Button
var _menu: Button
var _replay: Button


func _ready() -> void:
	setup_frame("", 0.1)
	side_bar.custom_minimum_size.x = 420
	_retry = UIStyle.menu_button("RESULT_RETRY", retry_requested.emit)
	_next = UIStyle.menu_button("RESULT_NEXT", next_requested.emit, true)
	_menu = UIStyle.menu_button("RESULT_MENU", menu_requested.emit)
	_replay = UIStyle.menu_button("RESULT_REPLAY", replay_requested.emit)
	for b: Button in [_next, _retry, _replay, _menu]:
		side_bar.add_child(b)
	content.add_child(_title)
	content.add_child(_stars)
	content.add_child(_headline)
	content.add_child(_remark)
	var gap := Control.new()
	gap.custom_minimum_size.y = 20
	content.add_child(gap)
	_grid.columns = 2
	_grid.add_theme_constant_override("h_separation", 80)
	_grid.add_theme_constant_override("v_separation", 12)
	content.add_child(_grid)


## rows: [[label key, text], ...]. stars < 0 hides them.
func present(title: String, headline: String, remark: String, rows: Array, stars := -1,
		has_next := false, can_retry := true, next_text := "RESULT_NEXT") -> void:
	_next.text = next_text
	_title.text = title
	_headline.text = headline
	_remark.text = remark
	_stars.visible = stars >= 0
	_stars.stars = maxi(stars, 0)
	_fill(rows)
	_next.visible = has_next
	_retry.visible = can_retry
	_menu.text = menu_text
	reopen()


## New figures on the screen that is already open.
func refresh(remark: String, rows: Array) -> void:
	_remark.text = remark
	_fill(rows)


func _fill(rows: Array) -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	for row: Array in rows:
		_grid.add_child(UIStyle.label(row[0], 26, UIStyle.MUTED))
		_grid.add_child(UIStyle.label(row[1], 26, UIStyle.TEXT, UIStyle.bold()))


## Shows the same result again, after a replay.
func reopen() -> void:
	_replay.visible = can_replay
	open()
	(_next if _next.visible else (_retry if _retry.visible else _menu)).grab_focus()


func _on_cancel() -> bool:
	menu_requested.emit()
	return true
