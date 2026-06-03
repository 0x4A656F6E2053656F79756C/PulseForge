extends Node2D

var segments: Array = []
var lane_centers: Array = []
var lane_width := 80.0
var lane_count := 4
var spawn_y := 80.0
var hit_y := 560.0
var note_speed := 260.0
var song_time := 0.0

func configure(new_segments: Array, new_lane_centers: Array, new_lane_width: float, new_spawn_y: float, new_hit_y: float, new_note_speed: float, new_lane_count: int, new_song_time: float) -> void:
	segments = new_segments
	lane_centers = new_lane_centers.duplicate()
	lane_width = new_lane_width
	spawn_y = new_spawn_y
	hit_y = new_hit_y
	note_speed = new_note_speed
	lane_count = new_lane_count
	song_time = new_song_time
	visible = not segments.is_empty()
	queue_redraw()

func clear() -> void:
	segments = []
	visible = false
	queue_redraw()

func get_y_for_time(event_time: float) -> float:
	return hit_y - (event_time - song_time) * note_speed

func get_marker_color(marker_kind: String) -> Color:
	match marker_kind:
		"perfect":
			return Color(0.66, 1.00, 0.74, 0.94)
		"early":
			return Color(1.00, 0.82, 0.08, 0.96)
		"late":
			return Color(0.28, 0.52, 1.00, 0.96)
		"bad":
			return Color(1.00, 0.58, 0.62, 0.94)
		_:
			return Color(1.0, 1.0, 1.0, 0.92)

func _draw() -> void:
	if segments.is_empty() or lane_centers.size() < lane_count:
		return

	var top_limit := spawn_y - 80.0
	var bottom_limit := hit_y + 120.0
	var marker_width: float = maxf(18.0, lane_width * 0.58)
	var marker_height := 22.0

	for segment in segments:
		if typeof(segment) != TYPE_DICTIONARY:
			continue
		var lane := int(segment.get("lane", -1))
		if lane < 0 or lane >= lane_count or lane >= lane_centers.size():
			continue

		var start_time := float(segment.get("time", 0.0))
		var start_y := get_y_for_time(start_time)
		if start_y < top_limit or start_y > bottom_limit:
			continue

		var center_x := float(lane_centers[lane])
		var tap_rect := Rect2(Vector2(center_x - marker_width * 0.5, start_y - marker_height * 0.5), Vector2(marker_width, marker_height))
		var border := get_marker_color(str(segment.get("marker_kind", "tap")))
		draw_rect(tap_rect, border, false, 2.0)
