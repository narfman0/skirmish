## Screen sizes and touch words, headless: the canvas a window gets for its physical size
## (UI.canvas_for) and the words a touch screen shows (UI.words). The touch input itself is
## played on the real screens by tools/reach_touch_smoke.gd.
extends TTTest

func test_the_canvas_follows_the_screen_size_not_a_fixed_number() -> void:
	# A desktop monitor: the 1280 x 720 the screens were laid out for, whatever its pixels.
	eq(UI.canvas_for(Vector2(1280, 720), 96.0), Vector2i(1280, 720), "a 1280x720 window on a 96 dpi monitor")
	eq(UI.canvas_for(Vector2(1920, 1080), 96.0), Vector2i(1280, 720), "1920x1080 at 96 dpi")
	eq(UI.canvas_for(Vector2(2560, 1440), 109.0), Vector2i(1280, 720), "1440p at 109 dpi")
	# A 15.6" 1080p touchscreen (141 dpi) is still a desktop canvas.
	eq(UI.canvas_for(Vector2(1920, 1080), 141.0), Vector2i(1280, 720), "15.6 inch touchscreen")
	# A phone: 2340 x 1080 at about 400 dpi is a short canvas, so text is as big to the eye.
	var phone := UI.canvas_for(Vector2(2340, 1080), 400.0)
	eq(phone.y, 400, "a phone's canvas is 400 units high")
	eq(phone.x, 867, "and as wide as its shape")
	# The same phone's browser page: 915 x 412 CSS pixels at 160 to the inch.
	eq(UI.canvas_for(Vector2(915, 412), 160.0), Vector2i(888, 400), "a phone's browser page")
	# Held upright the short side is the width.
	eq(UI.canvas_for(Vector2(1080, 2340), 400.0).x, 400, "upright, the width is the short side")
	# A small desktop window is shown bigger, not shrunk to 1280 x 720.
	var small := UI.canvas_for(Vector2(915, 412), 96.0)
	ok(small.y >= 400 and small.y < 720, "a small desktop window gets a canvas between (%s)" % small)

func test_touch_words() -> void:
	var keep := UI.touch
	UI.touch = false
	eq(UI.words("Click one of your units, or press Tab."), "Click one of your units, or press Tab.", "mouse words stay")
	UI.touch = true
	eq(UI.words("Click one of your units, or press Tab."), "Tap one of your units, or tap Next unit.", "touch words")
	eq(UI.words("click the table to move"), "tap the table to move", "in the middle of a line too")
	UI.touch = keep
