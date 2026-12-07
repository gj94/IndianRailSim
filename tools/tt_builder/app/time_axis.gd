extends RefCounted
## A time axis across a view: the times shown from the left edge of the plot to the right,
## which second is at which x, zoom about a point, pan, and the hour and minute lines with
## their labels. It keeps the times shown, not a scale, so a resized view keeps them. The
## graph and the platform view share it.

const Times := preload("res://tools/tt_builder/app/times.gd")

## The times at the left and right edges of the plot, and where the plot is.
var t0 := 6 * 3600.0
var t1 := 10 * 3600.0
var left := 0.0
var width := 100.0


func span() -> float:
	return maxf(t1 - t0, 60.0)


func x(t: float) -> float:
	return left + (t - t0) / span() * width


func time_at(px: float) -> float:
	return t0 + (px - left) / width * span()


## Shows from `a` to `b` across the plot, with a little room either side.
func fit(a: float, b: float) -> void:
	if b <= a:
		b = a + 3600.0
	var pad := (b - a) * 0.03 + 120.0
	t0 = a - pad
	t1 = b + pad


## Zooms by `factor` (above 1 closer) keeping the time under `at_px` where it is.
func zoom(at_px: float, factor: float) -> void:
	var t := time_at(at_px)
	var share := clampf((at_px - left) / width, 0.0, 1.0)
	# From two days across the plot to ten minutes.
	var new_span := clampf(span() / factor, 600.0, 2.0 * 86400.0)
	t0 = t - share * new_span
	t1 = t0 + new_span


func pan(dx: float) -> void:
	var dt := dx / width * span()
	t0 -= dt
	t1 -= dt


## The step between labelled lines for the zoom, and between faint ones.
func steps() -> Vector2:
	var per_second := width / span()
	for pair in [[60, 0], [300, 60], [600, 300], [900, 300], [1800, 600], [3600, 900], [7200, 3600], [10800, 3600], [21600, 3600]]:
		if pair[0] * per_second >= 70.0:
			return Vector2(pair[0], pair[1])
	return Vector2(43200, 7200)


## Draws the time lines and labels on `canvas` between y0 and y1.
func draw_grid(canvas: CanvasItem, y0: float, y1: float, font: Font, font_size: int) -> void:
	var s := steps()
	if s.y > 0:
		var t := floorf(t0 / s.y) * s.y
		while t <= t1:
			var px := x(t)
			if px >= left:
				canvas.draw_line(Vector2(px, y0), Vector2(px, y1), Color(1, 1, 1, 0.05))
			t += s.y
	var t2 := floorf(t0 / s.x) * s.x
	while t2 <= t1:
		var px2 := x(t2)
		if px2 >= left:
			var hour := int(t2) % 3600 == 0
			canvas.draw_line(Vector2(px2, y0), Vector2(px2, y1), Color(1, 1, 1, 0.16 if hour else 0.1))
			canvas.draw_string(font, Vector2(px2 + 3, y0 - 6), Times.clock_text(int(t2)), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.8, 0.82, 0.86))
		t2 += s.x
