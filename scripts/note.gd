extends Node2D

var lane := 0
var hit_time := 0.0
var end_time := 0.0
var lane_x := 0.0
var hit_y := 0.0
var speed := 1.0
var lane_width := 90.0
var note_color := Color.WHITE
var judged := false
var is_hold := false
var holding := false
var tail_offset_y := 0.0

func get_note_width() -> float:
	return maxf(1.0, lane_width)

func setup(new_lane: int, new_hit_time: float, new_end_time: float, new_lane_x: float, new_hit_y: float, new_speed: float, new_lane_width: float, color: Color) -> void:
	lane = new_lane
	hit_time = new_hit_time
	end_time = max(new_hit_time, new_end_time)
	lane_x = new_lane_x
	hit_y = new_hit_y
	speed = new_speed
	lane_width = new_lane_width
	note_color = color
	is_hold = end_time > hit_time + 0.055
	holding = false
	position = Vector2(lane_x, hit_y - hit_time * speed)
	queue_redraw()

func update_note(song_time: float) -> void:
	var seconds_until_hit := hit_time - song_time
	var head_y := hit_y - seconds_until_hit * speed
	if is_hold:
		var seconds_until_end := end_time - song_time
		var tail_y := hit_y - seconds_until_end * speed
		if holding:
			position = Vector2(lane_x, hit_y)
			tail_offset_y = tail_y - hit_y
		else:
			position = Vector2(lane_x, head_y)
			tail_offset_y = tail_y - head_y
	else:
		position = Vector2(lane_x, head_y)
		tail_offset_y = 0.0

	var distance: float = absf(position.y - hit_y)
	modulate.a = clamp(1.0 - distance / 900.0, 0.45, 1.0)
	queue_redraw()

func play_hold_start_effect(judge_color: Color) -> void:
	holding = true
	note_color = judge_color
	scale = Vector2(1.12, 1.12)
	var tween: Tween = create_tween()
	tween.tween_property(self, "scale", Vector2.ONE, 0.08)
	queue_redraw()

func play_hold_end_effect(judge_color: Color) -> void:
	judged = true
	note_color = judge_color
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector2(1.45, 1.45), 0.10)
	tween.tween_property(self, "modulate:a", 0.0, 0.10)
	tween.set_parallel(false)
	tween.tween_callback(Callable(self, "queue_free"))

func play_hit_effect(judge_color: Color) -> void:
	judged = true
	note_color = judge_color
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "scale", Vector2(1.7, 1.7), 0.10)
	tween.tween_property(self, "modulate:a", 0.0, 0.10)
	tween.set_parallel(false)
	tween.tween_callback(Callable(self, "queue_free"))

func play_miss_effect() -> void:
	judged = true
	note_color = Color(0.7, 0.72, 0.78)
	var tween: Tween = create_tween()
	tween.tween_property(self, "modulate:a", 0.0, 0.14)
	tween.tween_callback(Callable(self, "queue_free"))

func _draw() -> void:
	var note_width := get_note_width()
	var note_height := 24.0
	if is_hold:
		var body_width := note_width
		var body_y := minf(0.0, tail_offset_y)
		var body_height := absf(tail_offset_y)
		if body_height > 6.0:
			var body_rect := Rect2(Vector2(-body_width * 0.5, body_y), Vector2(body_width, body_height))
			var body_color := Color(note_color.r, note_color.g, note_color.b, 0.34)
			var border_color := Color(note_color.r, note_color.g, note_color.b, 0.78)
			draw_rect(body_rect, body_color)
			draw_rect(body_rect, border_color, false, 2.0)

		var tail_width := note_width
		var tail_rect := Rect2(Vector2(-tail_width * 0.5, tail_offset_y - note_height * 0.5), Vector2(tail_width, note_height))
		draw_rect(tail_rect, Color(0.05, 0.06, 0.08, 0.94))
		draw_rect(Rect2(tail_rect.position + Vector2(4.0, 4.0), tail_rect.size - Vector2(8.0, 8.0)), Color(note_color.r, note_color.g, note_color.b, 0.78))
		draw_rect(tail_rect, Color(1.0, 1.0, 1.0, 0.32), false, 2.0)

	var rect := Rect2(Vector2(-note_width * 0.5, -note_height * 0.5), Vector2(note_width, note_height))
	draw_rect(rect, Color(0.06, 0.07, 0.10, 0.95))
	draw_rect(Rect2(rect.position + Vector2(4.0, 4.0), rect.size - Vector2(8.0, 8.0)), note_color)
	draw_rect(rect, Color(1.0, 1.0, 1.0, 0.42), false, 2.0)
