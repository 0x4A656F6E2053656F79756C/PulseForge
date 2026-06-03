extends Node2D

const NOTE_SCENE := preload("res://scenes/Note.tscn")
const CHART_DIRECTORY := "res://data/charts"
const USER_SONG_DIRECTORY := "user://songs"
const USER_CHART_DIRECTORY := "user://songs/charts"
const USER_TEST_CHART_DIRECTORY := "user://songs/testing"
const AI_CHART_SCRIPT := "res://tools/generate_user_ai_chart.py"
const MISS_SOUND_PATH := "res://assets/audio/miss.wav"
const SETTINGS_PATH := "user://settings.json"
const REPLAY_PATH := "user://replays.json"

const MAX_LANE_COUNT := 6
const DEFAULT_LANE_COUNT := 4
const DEFAULT_LANE_KEYS_4 := [KEY_D, KEY_F, KEY_J, KEY_K]
const DEFAULT_LANE_KEYS_5 := [KEY_D, KEY_F, KEY_SPACE, KEY_J, KEY_K]
const DEFAULT_LANE_KEYS_6 := [KEY_S, KEY_D, KEY_F, KEY_J, KEY_K, KEY_L]
const LANE_BLUE := Color(0.26, 0.62, 1.00)
const LANE_ORANGE := Color(1.00, 0.58, 0.18)
const LANE_COLORS_4 := [LANE_BLUE, LANE_ORANGE, LANE_ORANGE, LANE_BLUE]
const LANE_COLORS_5 := [LANE_BLUE, LANE_ORANGE, Color(0.32, 1.00, 0.76), LANE_ORANGE, LANE_BLUE]
const LANE_COLORS_6 := [LANE_ORANGE, LANE_BLUE, LANE_ORANGE, LANE_ORANGE, LANE_BLUE, LANE_ORANGE]

const PERFECT_WINDOW := 0.045
const GREAT_WINDOW := 0.090
const GOOD_WINDOW := 0.135
const MISS_WINDOW := 0.180
const HOLD_MIN_DURATION := 0.055
const MAX_SCORE := 1000000
const MAX_JUDGEMENT_POINTS := 1000
const GRADE_SSS_SCORE := 990000
const GRADE_SS_SCORE := 970000
const GRADE_S_SCORE := 950000
const GRADE_A_SCORE := 900000
const GRADE_B_SCORE := 800000
const START_COUNTDOWN_SEC := 3.0
const NOTE_PREROLL_SEC := 1.0
const REPLAY_RECENT_LIMIT := 2
const RESULT_FANFARE_DURATION := 5.0
const TIMING_DIRECTION_DURATION := 1.5

const MENU_ITEMS := ["PLAY", "IMPORT SONGS", "CHART EDITOR", "CHART GENERATOR", "SETTINGS", "QUIT"]
const PAUSE_ITEMS := ["RESUME", "RESTART", "EXIT"]
const SETTINGS_PAGE_MAIN := 0
const SETTINGS_PAGE_KEYMAP := 1
const SETTINGS_PAGE_RESET_CONFIRM := 2
const SETTINGS_INDEX_NOTE_SPEED := 0
const SETTINGS_INDEX_NOTE_OFFSET := 1
const SETTINGS_INDEX_NOTE_SHAPE := 2
const SETTINGS_INDEX_TIMING_HINT := 3
const SETTINGS_INDEX_RESET_ALL := 4
const SETTINGS_INDEX_KEY_MAPPING := 5
const SETTINGS_MAIN_ITEMS := ["NOTE SPEED", "NOTE OFFSET", "NOTE SHAPE", "FAST/SLOW RANGE", "RESET SETTINGS", "KEY MAPPING", "BACK"]
const SETTINGS_RESET_CONFIRM_ITEMS := ["CANCEL", "RESET ALL"]
const SETTINGS_MAX_ROWS := 8
const NOTE_SHAPE_THIN_RECT := 0
const NOTE_SHAPE_THICK_RECT := 1
const NOTE_SHAPE_CIRCLE := 2
const NOTE_SHAPES := ["THIN RECT", "THICK RECT", "CIRCLE"]
const TIMING_HINT_DEFAULT_MS := 45
const TIMING_HINT_MIN_MS := 5
const TIMING_HINT_MAX_MS := 100
const TIMING_HINT_STEP_MS := 1
const SONG_ROW_COUNT := 8
const KEY_MODE_TABS := [4, 5, 6]
const RANDOM_LEVEL_MIN := 1
const RANDOM_LEVEL_MAX := 30
const CHART_TOOL_LEVEL_MIN := 1
const CHART_TOOL_LEVEL_MAX := 30
const EDITOR_DEFAULT_BPM := 120.0
const EDITOR_DEFAULT_VIEW_SECONDS := 4.0
const EDITOR_MIN_VIEW_SECONDS := 1.0
const EDITOR_MAX_VIEW_SECONDS := 10.0
const EDITOR_DEFAULT_SNAP_STEPS := 4
const EDITOR_SNAP_STEP_OPTIONS := [1, 2, 3, 4, 6, 8, 12, 16]
const EDITOR_UNDO_LIMIT := 80
const EDITOR_TOOL_COUNT := 14
const CHART_TOOL_INPUT_LATENCY_SEC := 0.035
const CHART_TOOL_CHORD_WINDOW_SEC := 0.055
const CHART_TOOL_CALIBRATION_POST_SEC := 0.35
const CHART_TOOL_CALIBRATION_WINDOW_SEC := 0.22
const SUPPORTED_AUDIO_EXTENSIONS := ["mp3", "ogg", "wav"]
const SPEED_VALUES := [
	1.00, 1.25, 1.50, 1.75,
	2.00, 2.25, 2.50, 2.75,
	3.00, 3.25, 3.50, 3.75,
	4.00, 4.25, 4.50, 4.75,
	5.00,
]

enum GameState {
	MAIN_MENU,
	SONG_SELECT,
	DIFFICULTY_SELECT,
	RANDOM_SELECT,
	IMPORT_TOOL,
	CHART_EDITOR,
	CHART_EDITING,
	CHART_TOOL,
	CHART_VALIDATION,
	CHART_RECORDING,
	SETTINGS,
	PLAYING,
	PAUSED,
	SONG_COMPLETE,
	RESULT,
}

@export var chart_path := "res://data/charts/outfox_serenity/summer_overload_hard_13.json"
@export var lead_time := 1.85

@onready var song_player: AudioStreamPlayer = $SongPlayer
@onready var miss_player: AudioStreamPlayer = $MissPlayer
@onready var notes_layer: Node2D = $Notes
@onready var replay_ghosts_layer: Node2D = $ReplayGhosts
@onready var hud: CanvasLayer = $HUD
@onready var score_label: Label = $HUD/ScoreLabel
@onready var combo_label: Label = $HUD/ComboLabel
@onready var song_label: Label = $HUD/SongLabel
@onready var offset_label: Label = $HUD/OffsetLabel
@onready var judge_label: Label = $HUD/JudgeLabel
@onready var state_label: Label = $HUD/StateLabel

var state := GameState.MAIN_MENU
var chart: Array = []
var chart_meta: Dictionary = {}
var chart_list: Array = []
var song_list: Array = []
var difficulty_list: Array = []
var user_audio_files: Array = []
var validation_chart_list: Array = []
var current_chart_info: Dictionary = {}
var active_notes: Array = []
var lane_pressed := [false, false, false, false, false, false]
var lane_keys_4: Array = []
var lane_keys_5: Array = []
var lane_keys_6: Array = []
var key_labels: Array = []
var lane_centers: Array = []
var current_lane_count := DEFAULT_LANE_COUNT

var title_label: Label
var subtitle_label: Label
var menu_labels: Array = []
var select_title_label: Label
var select_speed_label: Label
var select_detail_label: Label
var select_record_label: Label
var select_grade_label: Label
var select_judgement_label: Label
var select_meta_label: Label
var mode_tab_labels: Array = []
var song_row_labels: Array = []
var select_replay_labels: Array = []
var settings_title_label: Label
var settings_row_labels: Array = []
var settings_value_labels: Array = []
var settings_hint_label: Label
var result_title_label: Label
var result_score_label: Label
var result_detail_label: Label
var result_stats_label: Label
var result_replay_label: Label
var result_y_tick_labels: Array = []
var result_x_tick_labels: Array = []
var pause_title_label: Label
var pause_hint_label: Label
var pause_button_labels: Array = []
var play_speed_label: Label
var timing_label: Label
var timing_fast_label: Label
var timing_slow_label: Label
var editor_save_label: Label
var editor_test_label: Label
var editor_exit_label: Label
var editor_tool_labels: Array = []

var menu_index := 0
var settings_index := 0
var settings_page := SETTINGS_PAGE_MAIN
var settings_key_mode := DEFAULT_LANE_COUNT
var remap_lane_index := -1
var settings_previous_state := GameState.MAIN_MENU
var pause_menu_index := 0
var pause_button_rects: Array = []
var selected_song_index := 0
var selected_difficulty_index := 0
var selected_user_audio_index := 0
var selected_validation_chart_index := 0
var selected_random_option_index := 0
var selected_key_mode := DEFAULT_LANE_COUNT
var select_replay_focus := -1
var speed_index := 12
var speed_scale := 4.0
var note_shape_index := NOTE_SHAPE_THICK_RECT
var timing_hint_ms := TIMING_HINT_DEFAULT_MS
var random_range_starts := {"4": 1, "5": 1, "6": 1}
var random_range_ends := {"4": 30, "5": 30, "6": 30}
var chart_tool_level := 1
var chart_tool_message := ""
var editor_message := ""
var editor_audio_info: Dictionary = {}
var editor_notes: Array = []
var editor_level := 8
var editor_bpm := EDITOR_DEFAULT_BPM
var editor_snap_steps := EDITOR_DEFAULT_SNAP_STEPS
var editor_view_seconds := EDITOR_DEFAULT_VIEW_SECONDS
var editor_current_time := 0.0
var editor_audio_offset_sec := 0.0
var editor_playing := false
var editor_play_start_time := 0.0
var editor_play_start_chart_time := 0.0
var editor_selected_note_index := -1
var editor_dragging := false
var editor_drag_lane := -1
var editor_drag_start_time := 0.0
var editor_save_path := ""
var editor_loaded_existing := false
var editor_dirty := false
var editor_exit_confirm := false
var editor_undo_stack: Array = []
var editor_redo_stack: Array = []
var editor_save_button_rect := Rect2()
var editor_test_button_rect := Rect2()
var editor_exit_button_rect := Rect2()
var editor_bpm_input_active := false
var editor_bpm_input_buffer := ""
var chart_tool_recording_audio: Dictionary = {}
var chart_tool_recorded_notes: Array = []
var chart_tool_recording_started := false
var chart_tool_calibrating := false
var chart_tool_calibration_start_time := 0.0
var chart_tool_calibration_target_time := 0.0
var chart_tool_calibration_samples: Array = []
var chart_tool_calibration_lanes := {}
var chart_tool_latency_correction_sec := CHART_TOOL_INPUT_LATENCY_SEC
var chart_tool_last_save_path := ""
var validation_mode := false
var validation_chart_path := ""
var validation_perfect_offsets: Array = []
var validation_result_message := ""

var next_note_index := 0
var score := 0
var score_units := 0
var combo := 0
var max_combo := 0
var judged_count := 0
var total_notes := 0
var offset_sec := 0.0
var fast_count := 0
var slow_count := 0
var timing_offsets_ms: Array = []
var judgement_counts := {
	"PERFECT": 0,
	"GREAT": 0,
	"GOOD": 0,
	"BAD": 0,
	"MISS": 0,
}
var replay_records: Dictionary = {}
var current_replay_events: Array = []
var replay_press_event_indices := [-1, -1, -1, -1, -1, -1]
var visible_replay_segments: Array = []
var result_replay_choices: Array = []
var result_replay_choice_index := 0
var replay_view_mode := false
var active_replay_record: Dictionary = {}
var active_replay_label := ""
var result_fanfare_text := ""
var result_fanfare_start_time := -10.0
var result_screen_due_time := -10.0
var result_fanfare_particles: Array = []
var last_adjusted_chart_time := 0.0
var audio_end_wall_time := -1.0
var audio_end_chart_time := 0.0
var song_duration := 0.0
var last_chart_time := 0.0
var chart_audio_offset_sec := 0.0
var paused_chart_time := 0.0
var paused_audio_time := 0.0
var pause_resume_pending := false

var started := false
var audio_started := false
var finished := false
var start_countdown_end_time := 0.0
var chart_clock_start_time := 0.0
var paused_countdown_remaining := 0.0
var paused_preroll_remaining := 0.0
var lane_width := 116.0
var lane_gap := 0.0
var spawn_y := 88.0
var hit_y := 570.0
var note_speed := 260.0
var judge_text_until := 0.0
var timing_text_until := 0.0
var timing_direction_popups: Array = []
var lane_flash_until := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var mouse_lane_pressed := -1

var select_list_x := 80.0
var select_list_y := 170.0
var select_list_width := 700.0
var select_row_height := 58.0
var detail_x := 835.0
var detail_y := 170.0
var detail_width := 360.0
var select_replay_button_rects: Array = []
var editor_tool_button_rects: Array = []

func _ready() -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	ensure_user_song_directories()
	reset_key_mappings()
	load_settings()
	load_replay_records()
	load_fixed_audio()
	load_song_list()
	prepare_hud()
	build_menu_ui()
	build_song_select_ui()
	build_settings_ui()
	build_result_ui()
	build_pause_ui()
	update_layout()
	show_main_menu()
	get_viewport().size_changed.connect(update_layout)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now > judge_text_until and judge_label.text != "":
		judge_label.text = ""
	if timing_label != null and now > timing_text_until and timing_label.text != "":
		timing_label.text = ""
	update_timing_direction_popups(now)

	if state == GameState.CHART_RECORDING:
		update_chart_recording()
		queue_redraw()
		return

	if state == GameState.CHART_EDITING:
		update_chart_editor()
		queue_redraw()
		return

	if state == GameState.SONG_COMPLETE:
		update_hud()
		if result_screen_due_time > 0.0 and now >= result_screen_due_time:
			enter_result_screen()
		queue_redraw()
		return

	if state != GameState.PLAYING:
		queue_redraw()
		return

	if not started:
		update_hud()
		update_start_countdown(now)
		queue_redraw()
		return

	var chart_time := get_adjusted_chart_time()
	if not audio_started:
		if pause_resume_pending:
			if chart_time >= paused_chart_time:
				begin_pause_resume_audio_playback()
				chart_time = get_adjusted_chart_time()
		elif get_raw_chart_time() >= get_chart_audio_start_time():
			begin_audio_playback()
			chart_time = get_adjusted_chart_time()

	var playback_ended := is_audio_playback_finished()
	if playback_ended:
		chart_time = get_post_audio_chart_time(chart_time)
	spawn_due_notes(chart_time)
	if replay_view_mode:
		update_replay_view_notes(chart_time)
	else:
		update_active_notes(chart_time)
	update_replay_ghost_layer(chart_time)
	update_hud()
	queue_redraw()

	if not finished:
		if replay_view_mode and chart_time > last_chart_time + 1.0:
			finish_replay_view()
		elif not replay_view_mode and should_finish_playback(chart_time, playback_ended):
			finish_song()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		handle_mouse_input(event as InputEventMouseButton)
		return

	if not (event is InputEventKey):
		return

	var key_event := event as InputEventKey
	if key_event.echo:
		return

	var code := get_event_key(key_event)
	if state == GameState.CHART_EDITING and editor_bpm_input_active:
		if key_event.pressed:
			handle_editor_bpm_text_input(key_event)
		return
	if state == GameState.SETTINGS and remap_lane_index >= 0:
		if key_event.pressed:
			capture_key_mapping(code)
		return

	if handle_lane_key_state(code, key_event.pressed):
		return

	if not key_event.pressed:
		return

	match state:
		GameState.MAIN_MENU:
			handle_main_menu_input(code)
		GameState.SONG_SELECT:
			handle_song_select_input(code)
		GameState.DIFFICULTY_SELECT:
			handle_difficulty_select_input(code)
		GameState.RANDOM_SELECT:
			handle_random_select_input(code)
		GameState.IMPORT_TOOL:
			handle_import_tool_input(code)
		GameState.CHART_EDITOR:
			handle_chart_editor_input(code)
		GameState.CHART_EDITING:
			handle_chart_editing_input(code)
		GameState.CHART_TOOL:
			handle_chart_tool_input(code)
		GameState.CHART_VALIDATION:
			handle_chart_validation_input(code)
		GameState.CHART_RECORDING:
			handle_chart_recording_input(code)
		GameState.SETTINGS:
			handle_settings_input(code)
		GameState.PLAYING:
			handle_play_input(code)
		GameState.PAUSED:
			handle_pause_input(code)
		GameState.RESULT:
			handle_result_input(code)

func handle_mouse_input(event: InputEventMouseButton) -> void:
	if state == GameState.PLAYING:
		handle_play_mouse(event)
		return
	if state == GameState.CHART_RECORDING:
		handle_chart_recording_mouse(event)
		return
	if state == GameState.CHART_EDITING:
		handle_chart_editing_mouse(event)
		return

	if not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return

	match state:
		GameState.MAIN_MENU:
			handle_main_menu_mouse(event.position)
		GameState.SONG_SELECT, GameState.DIFFICULTY_SELECT, GameState.RANDOM_SELECT:
			handle_song_select_mouse(event.position)
		GameState.IMPORT_TOOL:
			handle_import_tool_mouse(event.position)
		GameState.CHART_EDITOR:
			handle_chart_editor_mouse(event.position)
		GameState.CHART_TOOL:
			handle_chart_tool_mouse(event.position)
		GameState.CHART_VALIDATION:
			handle_chart_validation_mouse(event.position)
		GameState.SETTINGS:
			handle_settings_mouse(event.position)
		GameState.PAUSED:
			handle_pause_mouse(event.position)
		GameState.RESULT:
			handle_result_mouse(event.position)

func handle_song_select_mouse(position: Vector2) -> void:
	if Rect2(select_title_label.position, select_title_label.size).has_point(position):
		if state == GameState.DIFFICULTY_SELECT or state == GameState.RANDOM_SELECT:
			show_song_select()
		else:
			show_main_menu()
		return

	if Rect2(select_speed_label.position, select_speed_label.size).has_point(position):
		show_settings(state)
		return

	for i in range(mode_tab_labels.size()):
		var label := mode_tab_labels[i] as Label
		if Rect2(label.position, label.size).has_point(position):
			set_selected_key_mode(int(KEY_MODE_TABS[i]))
			return

	for i in range(select_replay_button_rects.size()):
		var rect: Rect2 = select_replay_button_rects[i]
		if rect.has_point(position):
			if is_random_selector_selected():
				select_replay_focus = i
				selected_random_option_index = i
				var delta := 1 if position.x >= rect.position.x + rect.size.x * 0.5 else -1
				adjust_selected_random_option(delta)
				return
			select_replay_focus = i
			update_select_replay_labels()
			start_select_replay_view(i)
			return

	var item_index := get_select_item_index_at_position(position)
	if item_index == -1:
		return

	select_replay_focus = -1
	if state == GameState.SONG_SELECT:
		if item_index == selected_song_index:
			open_selected_song()
		else:
			selected_song_index = item_index
			selected_difficulty_index = 0
			refresh_difficulty_list()
			update_song_select_labels()
			queue_redraw()
	elif state == GameState.DIFFICULTY_SELECT:
		if item_index == selected_difficulty_index:
			start_current_song()
		else:
			selected_difficulty_index = item_index
			update_song_select_labels()
			queue_redraw()
	else:
		selected_random_option_index = item_index
		if item_index == 2:
			start_random_song()
		else:
			var row_rect := Rect2(
				Vector2(select_list_x, select_list_y + float(item_index) * select_row_height),
				Vector2(select_list_width, select_row_height)
			)
			var delta := 1 if position.x >= row_rect.position.x + row_rect.size.x * 0.5 else -1
			adjust_selected_random_option(delta)

func handle_import_tool_mouse(position: Vector2) -> void:
	if Rect2(select_title_label.position, select_title_label.size).has_point(position):
		show_main_menu()
		return

	for i in range(select_replay_button_rects.size()):
		var rect: Rect2 = select_replay_button_rects[i]
		if rect.has_point(position):
			select_replay_focus = i
			if i == 0:
				open_user_song_folder()
			else:
				refresh_user_audio_files()
			update_all_labels()
			queue_redraw()
			return

	var item_index := get_select_item_index_at_position(position)
	if item_index == -1:
		return
	selected_user_audio_index = item_index
	select_replay_focus = -1
	update_all_labels()
	queue_redraw()

func handle_chart_editor_mouse(position: Vector2) -> void:
	if Rect2(select_title_label.position, select_title_label.size).has_point(position):
		show_main_menu()
		return

	for i in range(mode_tab_labels.size()):
		var label := mode_tab_labels[i] as Label
		if Rect2(label.position, label.size).has_point(position):
			set_selected_key_mode(int(KEY_MODE_TABS[i]))
			return

	for i in range(select_replay_button_rects.size()):
		var rect: Rect2 = select_replay_button_rects[i]
		if rect.has_point(position):
			select_replay_focus = i
			if i == 0:
				var delta := 1 if position.x >= rect.position.x + rect.size.x * 0.5 else -1
				adjust_editor_level(delta)
			else:
				open_chart_editor_for_selected_audio()
			return

	var item_index := get_select_item_index_at_position(position)
	if item_index == -1:
		return
	selected_user_audio_index = item_index
	select_replay_focus = -1
	update_all_labels()
	queue_redraw()

func handle_chart_tool_mouse(position: Vector2) -> void:
	if Rect2(select_title_label.position, select_title_label.size).has_point(position):
		show_main_menu()
		return

	for i in range(mode_tab_labels.size()):
		var label := mode_tab_labels[i] as Label
		if Rect2(label.position, label.size).has_point(position):
			set_selected_key_mode(int(KEY_MODE_TABS[i]))
			return

	for i in range(select_replay_button_rects.size()):
		var rect: Rect2 = select_replay_button_rects[i]
		if rect.has_point(position):
			select_replay_focus = i
			if i == 0:
				var delta := 1 if position.x >= rect.position.x + rect.size.x * 0.5 else -1
				adjust_chart_tool_level(delta)
			else:
				generate_ai_chart_for_selected_audio()
			return

	var item_index := get_select_item_index_at_position(position)
	if item_index == -1:
		return
	selected_user_audio_index = item_index
	select_replay_focus = -1
	update_all_labels()
	queue_redraw()

func handle_chart_validation_mouse(position: Vector2) -> void:
	if Rect2(select_title_label.position, select_title_label.size).has_point(position):
		show_main_menu()
		return

	for i in range(select_replay_button_rects.size()):
		var rect: Rect2 = select_replay_button_rects[i]
		if rect.has_point(position):
			select_replay_focus = i
			if i == 0:
				start_selected_validation_chart()
			else:
				refresh_validation_charts()
				update_all_labels()
				queue_redraw()
			return

	var item_index := get_select_item_index_at_position(position)
	if item_index == -1:
		return
	if item_index == selected_validation_chart_index:
		start_selected_validation_chart()
	else:
		selected_validation_chart_index = item_index
		select_replay_focus = -1
		update_all_labels()
		queue_redraw()

func handle_main_menu_mouse(position: Vector2) -> void:
	for i in range(menu_labels.size()):
		var label := menu_labels[i] as Label
		var rect := Rect2(label.position + Vector2(-18.0, 0.0), label.size + Vector2(36.0, 10.0))
		if rect.has_point(position):
			menu_index = i
			update_menu_labels()
			activate_main_menu_item()
			return

func handle_settings_mouse(position: Vector2) -> void:
	var panel_rect := get_settings_panel_rect(get_viewport_rect().size)
	if not panel_rect.has_point(position):
		if settings_page == SETTINGS_PAGE_KEYMAP or settings_page == SETTINGS_PAGE_RESET_CONFIRM:
			show_settings_main_page()
		else:
			close_settings()
		return

	var row_start_y := panel_rect.position.y + 124.0
	var row_gap := get_settings_row_gap()
	var item_count := get_settings_item_count()
	for i in range(item_count):
		var row_rect := Rect2(
			Vector2(panel_rect.position.x + 24.0, row_start_y + float(i) * row_gap),
			Vector2(panel_rect.size.x - 48.0, 44.0)
		)
		if not row_rect.has_point(position):
			continue

		settings_index = i
		if (
			settings_page == SETTINGS_PAGE_MAIN
			and (
				i == SETTINGS_INDEX_NOTE_SPEED
				or i == SETTINGS_INDEX_NOTE_OFFSET
				or i == SETTINGS_INDEX_NOTE_SHAPE
				or i == SETTINGS_INDEX_TIMING_HINT
			)
		) or (settings_page == SETTINGS_PAGE_KEYMAP and i == 0):
			var delta := 1 if position.x >= row_rect.position.x + row_rect.size.x * 0.5 else -1
			adjust_selected_setting(delta)
		else:
			accept_selected_setting()
		update_settings_labels()
		queue_redraw()
		return

func handle_result_mouse(position: Vector2) -> void:
	if Rect2(result_title_label.position, result_title_label.size).has_point(position):
		show_song_select()
	elif Rect2(result_score_label.position, result_score_label.size).has_point(position):
		start_current_song()

func handle_play_mouse(event: InputEventMouseButton) -> void:
	if event.button_index != MOUSE_BUTTON_LEFT:
		return

	if event.pressed:
		var lane := get_lane_at_position(event.position)
		if lane != -1:
			mouse_lane_pressed = lane
			handle_mouse_lane_state(lane, true)
			return
	elif mouse_lane_pressed != -1:
		handle_mouse_lane_state(mouse_lane_pressed, false)
		mouse_lane_pressed = -1

func handle_chart_recording_mouse(event: InputEventMouseButton) -> void:
	if event.button_index != MOUSE_BUTTON_LEFT:
		return

	if event.pressed:
		var lane := get_lane_at_position(event.position)
		if lane != -1:
			mouse_lane_pressed = lane
			lane_pressed[lane] = true
			if chart_tool_calibrating:
				record_chart_tool_calibration_hit(lane)
			else:
				record_chart_tool_note(lane)
		elif Rect2(song_label.position, song_label.size).has_point(event.position):
			finish_chart_recording(true)
	elif mouse_lane_pressed != -1:
		lane_pressed[mouse_lane_pressed] = false
		mouse_lane_pressed = -1

func get_lane_at_position(position: Vector2) -> int:
	if lane_centers.size() < current_lane_count:
		return -1
	for i in range(current_lane_count):
		var rect := Rect2(
			Vector2(float(lane_centers[i]) - lane_width * 0.5, spawn_y - 26.0),
			Vector2(lane_width, hit_y - spawn_y + 112.0)
		)
		if rect.has_point(position):
			return i
	return -1

func handle_mouse_lane_state(lane: int, pressed: bool) -> void:
	lane_pressed[lane] = pressed
	if pressed:
		trigger_lane_press_effect(lane)
	if replay_view_mode:
		return
	if started and not finished:
		record_replay_input(lane, pressed)
		if pressed:
			judge_lane(lane)
		else:
			release_lane(lane)

func get_event_key(event: InputEventKey) -> int:
	if event.physical_keycode != 0:
		return event.physical_keycode
	return event.keycode

func reset_key_mappings() -> void:
	lane_keys_4 = DEFAULT_LANE_KEYS_4.duplicate()
	lane_keys_5 = DEFAULT_LANE_KEYS_5.duplicate()
	lane_keys_6 = DEFAULT_LANE_KEYS_6.duplicate()

func get_lane_keys_for_mode(mode: int) -> Array:
	if mode == 6:
		return lane_keys_6
	if mode == 5:
		return lane_keys_5
	return lane_keys_4

func set_lane_keys_for_mode(mode: int, keys: Array) -> void:
	if mode == 6:
		lane_keys_6 = keys
	elif mode == 5:
		lane_keys_5 = keys
	else:
		lane_keys_4 = keys

func get_lane_keys() -> Array:
	return get_lane_keys_for_mode(current_lane_count)

func get_lane_labels() -> Array:
	var labels := []
	for key_code in get_lane_keys():
		labels.append(format_key_label(int(key_code)))
	return labels

func format_key_label(code: int) -> String:
	if code == KEY_SPACE:
		return "SP"
	var text := OS.get_keycode_string(code)
	if text == "":
		return str(code)
	if text == "Semicolon":
		return ";"
	if text == "Apostrophe":
		return "'"
	if text == "Comma":
		return ","
	if text == "Period":
		return "."
	if text == "Slash":
		return "/"
	if text == "Backslash":
		return "\\"
	if text.length() <= 3:
		return text.to_upper()
	return text

func get_lane_color(lane: int) -> Color:
	var colors := LANE_COLORS_4
	if current_lane_count == 6:
		colors = LANE_COLORS_6
	elif current_lane_count == 5:
		colors = LANE_COLORS_5
	return colors[lane % colors.size()]

func handle_lane_key_state(code: int, pressed: bool) -> bool:
	var lane := get_lane_keys().find(code)
	if lane == -1:
		return false

	if state == GameState.PLAYING:
		lane_pressed[lane] = pressed
		if pressed:
			trigger_lane_press_effect(lane)
		if replay_view_mode:
			return true
		if started and not finished:
			record_replay_input(lane, pressed)
			if pressed:
				judge_lane(lane)
			else:
				release_lane(lane)
		return true

	if state == GameState.CHART_RECORDING:
		lane_pressed[lane] = pressed
		if pressed:
			trigger_lane_press_effect(lane)
		if pressed and chart_tool_calibrating:
			record_chart_tool_calibration_hit(lane)
		elif pressed:
			record_chart_tool_note(lane)
		return true

	if state == GameState.SETTINGS and settings_previous_state == GameState.PLAYING:
		lane_pressed[lane] = pressed
		return true

	return false

func handle_main_menu_input(code: int) -> void:
	if code == KEY_UP:
		menu_index = wrap_index(menu_index - 1, MENU_ITEMS.size())
		update_menu_labels()
	elif code == KEY_DOWN:
		menu_index = wrap_index(menu_index + 1, MENU_ITEMS.size())
		update_menu_labels()
	elif is_accept_key(code):
		activate_main_menu_item()

func activate_main_menu_item() -> void:
	if menu_index == 0:
		show_song_select()
	elif menu_index == 1:
		show_import_tool()
	elif menu_index == 2:
		show_chart_editor()
	elif menu_index == 3:
		show_chart_tool()
	elif menu_index == 4:
		show_settings(GameState.MAIN_MENU)
	else:
		get_tree().quit()

func handle_song_select_input(code: int) -> void:
	if code == KEY_ESCAPE:
		show_main_menu()
	elif code == KEY_LEFT:
		change_select_replay_focus(-1)
	elif code == KEY_RIGHT:
		change_select_replay_focus(1)
	elif code == KEY_UP:
		if is_random_selector_selected() and select_replay_focus >= 0:
			adjust_random_range_button(select_replay_focus, 1)
		else:
			select_replay_focus = -1
			change_selected_song(-1)
	elif code == KEY_DOWN:
		if is_random_selector_selected() and select_replay_focus >= 0:
			adjust_random_range_button(select_replay_focus, -1)
		else:
			select_replay_focus = -1
			change_selected_song(1)
	elif code == KEY_TAB:
		change_key_mode_tab(1)
	elif code == KEY_O:
		show_settings(GameState.SONG_SELECT)
	elif is_accept_key(code):
		if is_random_selector_selected():
			start_random_song()
		elif select_replay_focus >= 0:
			start_select_replay_view(select_replay_focus)
		else:
			open_selected_song()

func handle_difficulty_select_input(code: int) -> void:
	if code == KEY_ESCAPE:
		show_song_select()
	elif code == KEY_LEFT:
		change_select_replay_focus(-1)
	elif code == KEY_RIGHT:
		change_select_replay_focus(1)
	elif code == KEY_UP:
		select_replay_focus = -1
		change_selected_difficulty(-1)
	elif code == KEY_DOWN:
		select_replay_focus = -1
		change_selected_difficulty(1)
	elif code == KEY_TAB:
		change_key_mode_tab(1)
	elif code == KEY_O:
		show_settings(GameState.DIFFICULTY_SELECT)
	elif is_accept_key(code):
		if select_replay_focus >= 0:
			start_select_replay_view(select_replay_focus)
		else:
			start_current_song()

func handle_random_select_input(code: int) -> void:
	if code == KEY_ESCAPE:
		show_song_select()
	elif code == KEY_LEFT:
		adjust_selected_random_option(-1)
	elif code == KEY_RIGHT:
		adjust_selected_random_option(1)
	elif code == KEY_UP:
		select_replay_focus = -1
		selected_random_option_index = wrap_index(selected_random_option_index - 1, 3)
		update_song_select_labels()
		queue_redraw()
	elif code == KEY_DOWN:
		select_replay_focus = -1
		selected_random_option_index = wrap_index(selected_random_option_index + 1, 3)
		update_song_select_labels()
		queue_redraw()
	elif code == KEY_TAB:
		change_key_mode_tab(1)
	elif code == KEY_O:
		show_settings(GameState.RANDOM_SELECT)
	elif is_accept_key(code):
		if selected_random_option_index == 2:
			start_random_song()
		else:
			adjust_selected_random_option(1)

func handle_import_tool_input(code: int) -> void:
	if code == KEY_ESCAPE:
		show_main_menu()
	elif code == KEY_LEFT:
		change_select_replay_focus(-1)
	elif code == KEY_RIGHT:
		change_select_replay_focus(1)
	elif code == KEY_UP:
		select_replay_focus = -1
		change_selected_user_audio(-1)
	elif code == KEY_DOWN:
		select_replay_focus = -1
		change_selected_user_audio(1)
	elif code == KEY_O:
		open_user_song_folder()
	elif is_accept_key(code):
		if select_replay_focus == 1:
			refresh_user_audio_files()
		else:
			open_user_song_folder()
		update_all_labels()
		queue_redraw()

func handle_chart_editor_input(code: int) -> void:
	if code == KEY_ESCAPE:
		show_main_menu()
	elif code == KEY_LEFT:
		change_select_replay_focus(-1)
	elif code == KEY_RIGHT:
		change_select_replay_focus(1)
	elif code == KEY_UP:
		if select_replay_focus == 0:
			adjust_editor_level(1)
		else:
			select_replay_focus = -1
			change_selected_user_audio(-1)
	elif code == KEY_DOWN:
		if select_replay_focus == 0:
			adjust_editor_level(-1)
		else:
			select_replay_focus = -1
			change_selected_user_audio(1)
	elif code == KEY_TAB:
		change_key_mode_tab(1)
	elif code == KEY_O:
		open_user_song_folder()
	elif is_accept_key(code):
		open_chart_editor_for_selected_audio()

func handle_chart_editing_input(code: int) -> void:
	if editor_exit_confirm:
		if code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_S:
			save_and_close_chart_editor()
		elif code == KEY_D:
			discard_and_close_chart_editor()
		elif code == KEY_ESCAPE or code == KEY_C:
			editor_exit_confirm = false
			editor_message = "Exit canceled"
			update_hud()
			queue_redraw()
		return

	if code == KEY_ESCAPE:
		request_close_chart_editor()
	elif code == KEY_SPACE:
		toggle_chart_editor_playback()
	elif code == KEY_S:
		save_editor_chart()
	elif code == KEY_B:
		start_editor_bpm_input()
	elif code == KEY_DELETE or code == KEY_BACKSPACE:
		delete_selected_editor_note()
	elif code == KEY_Q:
		adjust_editor_bpm(-1.0)
	elif code == KEY_E:
		adjust_editor_bpm(1.0)
	elif code == KEY_Z:
		adjust_editor_snap(-1)
	elif code == KEY_X:
		adjust_editor_snap(1)
	elif code == KEY_N:
		shift_editor_notes(-get_editor_snap_seconds())
	elif code == KEY_M:
		shift_editor_notes(get_editor_snap_seconds())
	elif code == KEY_U:
		undo_editor_change()
	elif code == KEY_R:
		redo_editor_change()
	elif code == KEY_C:
		clear_editor_notes()
	elif code == KEY_I:
		nudge_selected_editor_note(0, get_editor_snap_seconds())
	elif code == KEY_K:
		nudge_selected_editor_note(0, -get_editor_snap_seconds())
	elif code == KEY_J:
		nudge_selected_editor_note(-1, 0.0)
	elif code == KEY_L:
		nudge_selected_editor_note(1, 0.0)
	elif code == KEY_LEFT:
		seek_chart_editor(-get_editor_snap_seconds())
	elif code == KEY_RIGHT:
		seek_chart_editor(get_editor_snap_seconds())
	elif code == KEY_UP:
		seek_chart_editor(1.0)
	elif code == KEY_DOWN:
		seek_chart_editor(-1.0)

func handle_chart_tool_input(code: int) -> void:
	if code == KEY_ESCAPE:
		show_main_menu()
	elif code == KEY_LEFT:
		change_select_replay_focus(-1)
	elif code == KEY_RIGHT:
		change_select_replay_focus(1)
	elif code == KEY_UP:
		if select_replay_focus == 0:
			adjust_chart_tool_level(1)
		else:
			select_replay_focus = -1
			change_selected_user_audio(-1)
	elif code == KEY_DOWN:
		if select_replay_focus == 0:
			adjust_chart_tool_level(-1)
		else:
			select_replay_focus = -1
			change_selected_user_audio(1)
	elif code == KEY_TAB:
		change_key_mode_tab(1)
	elif code == KEY_O:
		open_user_song_folder()
	elif is_accept_key(code):
		generate_ai_chart_for_selected_audio()

func handle_chart_validation_input(code: int) -> void:
	if code == KEY_ESCAPE:
		show_main_menu()
	elif code == KEY_LEFT:
		change_select_replay_focus(-1)
	elif code == KEY_RIGHT:
		change_select_replay_focus(1)
	elif code == KEY_UP:
		select_replay_focus = -1
		change_selected_validation_chart(-1)
	elif code == KEY_DOWN:
		select_replay_focus = -1
		change_selected_validation_chart(1)
	elif is_accept_key(code):
		if select_replay_focus == 1:
			refresh_validation_charts()
			update_all_labels()
			queue_redraw()
		else:
			start_selected_validation_chart()

func handle_chart_recording_input(code: int) -> void:
	if code == KEY_ESCAPE:
		finish_chart_recording(true)
	elif code == KEY_R:
		start_chart_recording()

func handle_settings_input(code: int) -> void:
	if code == KEY_ESCAPE:
		if settings_page == SETTINGS_PAGE_KEYMAP or settings_page == SETTINGS_PAGE_RESET_CONFIRM:
			show_settings_main_page()
		else:
			close_settings()
	elif code == KEY_UP:
		settings_index = wrap_index(settings_index - 1, get_settings_item_count())
		update_settings_labels()
		queue_redraw()
	elif code == KEY_DOWN:
		settings_index = wrap_index(settings_index + 1, get_settings_item_count())
		update_settings_labels()
		queue_redraw()
	elif code == KEY_LEFT:
		adjust_selected_setting(-1)
	elif code == KEY_RIGHT:
		adjust_selected_setting(1)
	elif is_accept_key(code):
		accept_selected_setting()

func handle_play_input(code: int) -> void:
	if code == KEY_ESCAPE:
		pause_current_song()
	elif code == KEY_BRACKETLEFT:
		adjust_offset_ms(-5)
	elif code == KEY_BRACKETRIGHT:
		adjust_offset_ms(5)

func handle_pause_input(code: int) -> void:
	if code == KEY_ESCAPE:
		begin_pause_resume()
	elif code == KEY_UP:
		pause_menu_index = wrap_index(pause_menu_index - 1, PAUSE_ITEMS.size())
		update_pause_labels()
		queue_redraw()
	elif code == KEY_DOWN:
		pause_menu_index = wrap_index(pause_menu_index + 1, PAUSE_ITEMS.size())
		update_pause_labels()
		queue_redraw()
	elif is_accept_key(code):
		activate_pause_menu_item()

func handle_pause_mouse(position: Vector2) -> void:
	for i in range(pause_button_rects.size()):
		var rect: Rect2 = pause_button_rects[i]
		if rect.has_point(position):
			pause_menu_index = i
			update_pause_labels()
			activate_pause_menu_item()
			return

func activate_pause_menu_item() -> void:
	if pause_menu_index == 0:
		begin_pause_resume()
	elif pause_menu_index == 1:
		start_current_song()
	else:
		show_song_select()

func handle_result_input(code: int) -> void:
	if code == KEY_ESCAPE:
		show_song_select()
	elif code == KEY_R:
		start_current_song()
	elif is_accept_key(code):
		show_song_select()

func is_accept_key(code: int) -> bool:
	return code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE

func wrap_index(value: int, size: int) -> int:
	if size <= 0:
		return 0
	var result := value % size
	if result < 0:
		result += size
	return result

func get_select_item_index_at_position(position: Vector2) -> int:
	var item_count := song_list.size()
	var selected_index := selected_song_index
	if state == GameState.DIFFICULTY_SELECT:
		item_count = difficulty_list.size()
		selected_index = selected_difficulty_index
	elif state == GameState.RANDOM_SELECT:
		item_count = 3
		selected_index = selected_random_option_index
	elif state == GameState.IMPORT_TOOL or state == GameState.CHART_EDITOR or state == GameState.CHART_TOOL:
		item_count = user_audio_files.size()
		selected_index = selected_user_audio_index
	elif state == GameState.CHART_VALIDATION:
		item_count = validation_chart_list.size()
		selected_index = selected_validation_chart_index
	if item_count <= 0:
		return -1

	var list_rect := Rect2(Vector2(select_list_x, select_list_y), Vector2(select_list_width, select_row_height * SONG_ROW_COUNT))
	if not list_rect.has_point(position):
		return -1

	var row := int(floor((position.y - select_list_y) / select_row_height))
	if row < 0 or row >= SONG_ROW_COUNT:
		return -1
	var item_index := get_select_window_start(item_count, selected_index) + row
	if item_index >= item_count:
		return -1
	return item_index

func change_select_replay_focus(delta: int) -> void:
	if state == GameState.IMPORT_TOOL or state == GameState.CHART_EDITOR or state == GameState.CHART_TOOL or state == GameState.CHART_VALIDATION:
		var tool_button_count := 2
		if select_replay_focus < 0:
			select_replay_focus = 0 if delta >= 0 else tool_button_count - 1
		elif delta < 0 and select_replay_focus == 0:
			select_replay_focus = -1
		elif delta > 0 and select_replay_focus == tool_button_count - 1:
			select_replay_focus = -1
		else:
			select_replay_focus = clampi(select_replay_focus + delta, 0, tool_button_count - 1)
		update_select_replay_labels()
		queue_redraw()
		return

	if is_random_selector_selected():
		var random_button_count := 2
		if select_replay_focus < 0:
			select_replay_focus = 0 if delta >= 0 else random_button_count - 1
		elif delta < 0 and select_replay_focus == 0:
			select_replay_focus = -1
		elif delta > 0 and select_replay_focus == random_button_count - 1:
			select_replay_focus = -1
		else:
			select_replay_focus = clampi(select_replay_focus + delta, 0, random_button_count - 1)
		if select_replay_focus >= 0:
			selected_random_option_index = select_replay_focus
		update_select_replay_labels()
		queue_redraw()
		return

	var choices := get_current_select_replay_choices()
	if choices.is_empty():
		select_replay_focus = -1
		return
	if select_replay_focus < 0:
		select_replay_focus = 0 if delta >= 0 else choices.size() - 1
	elif delta < 0 and select_replay_focus == 0:
		select_replay_focus = -1
	elif delta > 0 and select_replay_focus == choices.size() - 1:
		select_replay_focus = -1
	else:
		select_replay_focus = clampi(select_replay_focus + delta, 0, choices.size() - 1)
	update_select_replay_labels()
	queue_redraw()

func reset_judgement_counts() -> void:
	for key in judgement_counts.keys():
		judgement_counts[key] = 0

func get_judgement_bucket(points: int) -> String:
	if points >= 1000:
		return "PERFECT"
	if points >= 700:
		return "GREAT"
	if points >= 400:
		return "GOOD"
	if points > 0:
		return "BAD"
	return "MISS"

func get_replay_marker_kind_for_delta(signed_delta_sec: float) -> String:
	var delta := absf(signed_delta_sec)
	if delta > MISS_WINDOW:
		return "tap"
	if delta <= PERFECT_WINDOW:
		return "perfect"
	if delta > GOOD_WINDOW:
		return "bad"
	if signed_delta_sec < 0.0:
		return "early"
	return "late"

func add_judgement_count(points: int, count: int) -> void:
	var bucket := get_judgement_bucket(points)
	judgement_counts[bucket] = int(judgement_counts.get(bucket, 0)) + maxi(1, count)

func is_perfect_result() -> bool:
	if total_notes <= 0:
		return false
	if int(judgement_counts.get("PERFECT", 0)) < total_notes:
		return false
	for bucket in ["GREAT", "GOOD", "BAD", "MISS"]:
		if int(judgement_counts.get(bucket, 0)) > 0:
			return false
	return true

func is_max_combo_result() -> bool:
	return total_notes > 0 and max_combo >= total_notes

func apply_judgement_counts_from_record(record: Dictionary) -> void:
	reset_judgement_counts()
	var raw_counts = record.get("judgements", {})
	if typeof(raw_counts) != TYPE_DICTIONARY:
		return
	for key in judgement_counts.keys():
		judgement_counts[key] = int(raw_counts.get(key, 0))

func get_settings_item_count() -> int:
	if settings_page == SETTINGS_PAGE_KEYMAP:
		return settings_key_mode + 2
	if settings_page == SETTINGS_PAGE_RESET_CONFIRM:
		return SETTINGS_RESET_CONFIRM_ITEMS.size()
	return SETTINGS_MAIN_ITEMS.size()

func get_settings_item_name(index: int) -> String:
	if settings_page == SETTINGS_PAGE_KEYMAP:
		if index == 0:
			return "MODE"
		if index == settings_key_mode + 1:
			return "BACK"
		return "LANE %d" % index
	if settings_page == SETTINGS_PAGE_RESET_CONFIRM:
		return str(SETTINGS_RESET_CONFIRM_ITEMS[index])
	return str(SETTINGS_MAIN_ITEMS[index])

func show_settings_main_page() -> void:
	settings_page = SETTINGS_PAGE_MAIN
	remap_lane_index = -1
	settings_index = mini(settings_index, SETTINGS_MAIN_ITEMS.size() - 1)
	update_layout()

func show_key_mapping_page() -> void:
	settings_page = SETTINGS_PAGE_KEYMAP
	settings_key_mode = clampi(settings_key_mode, 4, MAX_LANE_COUNT)
	settings_index = 0
	remap_lane_index = -1
	update_layout()

func show_settings_reset_confirm_page() -> void:
	settings_page = SETTINGS_PAGE_RESET_CONFIRM
	settings_index = 0
	remap_lane_index = -1
	update_layout()

func accept_selected_setting() -> void:
	if settings_page == SETTINGS_PAGE_RESET_CONFIRM:
		if settings_index == 1:
			reset_all_settings_to_defaults()
		show_settings_main_page()
		return

	if settings_page == SETTINGS_PAGE_MAIN:
		if settings_index == SETTINGS_INDEX_RESET_ALL:
			show_settings_reset_confirm_page()
		elif settings_index == SETTINGS_INDEX_KEY_MAPPING:
			show_key_mapping_page()
		elif settings_index == SETTINGS_MAIN_ITEMS.size() - 1:
			close_settings()
		return

	if settings_index == settings_key_mode + 1:
		show_settings_main_page()
	elif settings_index > 0 and settings_index <= settings_key_mode:
		remap_lane_index = settings_index - 1
		update_settings_labels()
		queue_redraw()

func capture_key_mapping(code: int) -> void:
	if code == KEY_ESCAPE:
		remap_lane_index = -1
		update_settings_labels()
		queue_redraw()
		return

	if remap_lane_index < 0 or remap_lane_index >= settings_key_mode:
		remap_lane_index = -1
		return

	var keys := get_lane_keys_for_mode(settings_key_mode).duplicate()
	var previous_key := int(keys[remap_lane_index])
	var duplicate_index := keys.find(code)
	if duplicate_index != -1 and duplicate_index != remap_lane_index:
		keys[duplicate_index] = previous_key
	keys[remap_lane_index] = code
	set_lane_keys_for_mode(settings_key_mode, keys)
	remap_lane_index = -1
	reset_lane_pressed()
	apply_lane_count(current_lane_count)
	save_settings()
	update_all_labels()
	queue_redraw()

func change_settings_key_mode(delta: int) -> void:
	var current_index := KEY_MODE_TABS.find(settings_key_mode)
	if current_index == -1:
		current_index = 0
	current_index = wrap_index(current_index + delta, KEY_MODE_TABS.size())
	settings_key_mode = int(KEY_MODE_TABS[current_index])
	settings_index = mini(settings_index, get_settings_item_count() - 1)
	remap_lane_index = -1
	update_layout()

func get_chart_note_judgement_count(note_data: Dictionary) -> int:
	if bool(note_data.get("is_hold", false)):
		return 2
	return 1

func get_chart_lane_count(meta: Dictionary, notes: Array) -> int:
	var lane_count := int(meta.get("lane_count", meta.get("keys", DEFAULT_LANE_COUNT)))
	if lane_count <= 0:
		lane_count = DEFAULT_LANE_COUNT

	for raw_note in notes:
		if typeof(raw_note) != TYPE_DICTIONARY:
			continue
		lane_count = maxi(lane_count, int(raw_note.get("lane", -1)) + 1)

	if lane_count <= 4:
		return 4
	return clampi(lane_count, 5, MAX_LANE_COUNT)

func apply_lane_count(lane_count: int) -> void:
	current_lane_count = clampi(lane_count, 4, MAX_LANE_COUNT)
	var labels := get_lane_labels()
	for i in range(key_labels.size()):
		var label := key_labels[i] as Label
		if i < labels.size():
			label.text = str(labels[i])
			label.add_theme_color_override("font_color", get_lane_color(i))

func reset_lane_pressed() -> void:
	for i in range(lane_pressed.size()):
		lane_pressed[i] = false

func trigger_lane_press_effect(lane: int) -> void:
	if lane < 0 or lane >= lane_flash_until.size():
		return
	lane_flash_until[lane] = Time.get_ticks_msec() / 1000.0 + 0.14
	queue_redraw()

func get_song_key(info: Dictionary) -> String:
	return "%s||%s" % [
		str(info.get("title", "")),
		str(info.get("artist", "")),
	]

func get_audio_identity(path: String) -> String:
	if path == "":
		return ""
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path

func get_difficulty_rank(info: Dictionary) -> float:
	var difficulty := str(info.get("difficulty", "")).to_lower()
	var rank := 50.0
	for token in difficulty.split(" "):
		if token == "beginner":
			rank = 0.0
			break
		elif token == "easy":
			rank = 10.0
			break
		elif token == "normal":
			rank = 20.0
			break
		elif token == "medium":
			rank = 30.0
			break
		elif token == "hard":
			rank = 40.0
			break
		elif token == "expert":
			rank = 50.0
			break
		elif token == "challenge":
			rank = 60.0
			break
		elif token == "technical":
			rank = 70.0
			break
		elif token == "maniac":
			rank = 80.0
			break

	for part in difficulty.split(" "):
		if part.is_valid_int():
			rank += float(part.to_int()) / 100.0
	return rank

func load_fixed_audio() -> void:
	miss_player.stream = load(MISS_SOUND_PATH) as AudioStream

func load_settings() -> void:
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if file == null:
		save_settings()
		return

	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	var settings: Dictionary = parsed
	var should_save_settings := false
	if settings.has("speed_scale"):
		set_speed_to_closest(float(settings.get("speed_scale", speed_scale)))
	elif settings.has("speed_index"):
		speed_index = clampi(int(settings.get("speed_index", speed_index)), 0, SPEED_VALUES.size() - 1)
		speed_scale = float(SPEED_VALUES[speed_index])

	if settings.has("offset_ms"):
		offset_sec = clamp(float(settings.get("offset_ms", 0)) / 1000.0, -0.25, 0.25)

	if settings.has("note_shape"):
		note_shape_index = get_valid_note_shape_index(int(settings.get("note_shape", note_shape_index)))
	else:
		should_save_settings = true

	if settings.has("timing_hint_ms"):
		timing_hint_ms = get_valid_timing_hint_ms(int(settings.get("timing_hint_ms", timing_hint_ms)))
	else:
		should_save_settings = true

	if settings.has("key_mappings") and typeof(settings["key_mappings"]) == TYPE_DICTIONARY:
		load_key_mappings(settings["key_mappings"])
	else:
		should_save_settings = true

	if settings.has("random_ranges") and typeof(settings["random_ranges"]) == TYPE_DICTIONARY:
		load_random_ranges(settings["random_ranges"])
	else:
		should_save_settings = true

	if should_save_settings:
		save_settings()

func save_settings() -> void:
	var file := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if file == null:
		return

	var settings := {
		"speed_scale": speed_scale,
		"speed_index": speed_index,
		"offset_ms": get_offset_ms(),
		"note_shape": note_shape_index,
		"timing_hint_ms": timing_hint_ms,
		"random_ranges": build_random_ranges_settings(),
		"key_mappings": {
			"4": lane_keys_4,
			"5": lane_keys_5,
			"6": lane_keys_6,
		},
	}
	file.store_string(JSON.stringify(settings, "  "))

func build_random_ranges_settings() -> Dictionary:
	var ranges := {}
	for mode in KEY_MODE_TABS:
		var mode_key := str(int(mode))
		ranges[mode_key] = {
			"start": get_random_range_start(int(mode)),
			"end": get_random_range_end(int(mode)),
		}
	return ranges

func load_random_ranges(raw_ranges: Dictionary) -> void:
	for mode in KEY_MODE_TABS:
		var mode_key := str(int(mode))
		if not raw_ranges.has(mode_key) or typeof(raw_ranges[mode_key]) != TYPE_DICTIONARY:
			continue
		var range_data: Dictionary = raw_ranges[mode_key]
		var start_level := clampi(int(range_data.get("start", get_random_range_start(int(mode)))), RANDOM_LEVEL_MIN, RANDOM_LEVEL_MAX)
		var end_level := clampi(int(range_data.get("end", get_random_range_end(int(mode)))), RANDOM_LEVEL_MIN, RANDOM_LEVEL_MAX)
		if start_level > end_level:
			var temp := start_level
			start_level = end_level
			end_level = temp
		random_range_starts[mode_key] = start_level
		random_range_ends[mode_key] = end_level

func load_key_mappings(raw_mappings: Dictionary) -> void:
	for mode in KEY_MODE_TABS:
		var mode_int := int(mode)
		var mode_key := str(mode_int)
		if not raw_mappings.has(mode_key) or typeof(raw_mappings[mode_key]) != TYPE_ARRAY:
			continue

		var parsed_keys: Array = raw_mappings[mode_key]
		var expected_size := mode_int
		if parsed_keys.size() != expected_size:
			continue

		var keys := []
		var valid := true
		for key_code in parsed_keys:
			var code := int(key_code)
			if code == 0:
				valid = false
				break
			keys.append(code)

		if valid:
			set_lane_keys_for_mode(mode_int, keys)

func load_replay_records() -> void:
	replay_records.clear()
	var file := FileAccess.open(REPLAY_PATH, FileAccess.READ)
	if file == null:
		return

	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	var data: Dictionary = parsed
	if data.has("charts") and typeof(data["charts"]) == TYPE_DICTIONARY:
		replay_records = data["charts"]
		if migrate_replay_records():
			save_replay_records()

func save_replay_records() -> void:
	var file := FileAccess.open(REPLAY_PATH, FileAccess.WRITE)
	if file == null:
		return

	var data := {
		"version": 2,
		"charts": replay_records,
	}
	file.store_string(JSON.stringify(data, "  "))

func migrate_replay_records() -> bool:
	var changed := false
	for chart_key in replay_records.keys():
		var entry = replay_records[chart_key]
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var chart_path_key := str(chart_key)
		var entry_changed := false
		var entry_dict: Dictionary = entry

		if entry_dict.has("best") and typeof(entry_dict["best"]) == TYPE_DICTIONARY:
			var best_record: Dictionary = entry_dict["best"]
			if migrate_replay_record_markers(best_record, chart_path_key):
				entry_dict["best"] = best_record
				entry_changed = true

		if entry_dict.has("recent") and typeof(entry_dict["recent"]) == TYPE_ARRAY:
			var recent: Array = entry_dict["recent"]
			for i in range(recent.size()):
				if typeof(recent[i]) != TYPE_DICTIONARY:
					continue
				var recent_record: Dictionary = recent[i]
				if migrate_replay_record_markers(recent_record, chart_path_key):
					recent[i] = recent_record
					entry_changed = true
			if entry_changed:
				entry_dict["recent"] = recent

		if entry_changed:
			replay_records[chart_key] = entry_dict
			changed = true
	return changed

func migrate_replay_record_markers(record: Dictionary, fallback_chart_path: String) -> bool:
	var events = record.get("input_events", [])
	if typeof(events) != TYPE_ARRAY:
		return false

	var needs_migration := false
	for event in events:
		if typeof(event) == TYPE_DICTIONARY and bool(event.get("pressed", true)) and str(event.get("marker_kind", "")) == "":
			needs_migration = true
			break
	if not needs_migration:
		return false

	var chart_path_for_record := str(record.get("chart_path", fallback_chart_path))
	var lane_notes := read_replay_chart_lane_notes(chart_path_for_record)
	var consumed_note_indices := {}
	var changed := false
	for i in range(events.size()):
		if typeof(events[i]) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = events[i]
		if not bool(event.get("pressed", true)) or str(event.get("marker_kind", "")) != "":
			continue
		var lane := int(event.get("lane", -1))
		var event_time := float(event.get("time", 0.0))
		event["marker_kind"] = classify_replay_marker_against_lane_notes(lane, event_time, lane_notes, consumed_note_indices)
		events[i] = event
		changed = true

	if changed:
		record["version"] = 2
		record["input_events"] = events
	return changed

func read_replay_chart_lane_notes(path: String) -> Dictionary:
	var lane_notes := {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return lane_notes

	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return lane_notes
	var raw_notes = parsed.get("notes", [])
	if typeof(raw_notes) != TYPE_ARRAY:
		return lane_notes

	for raw_note in raw_notes:
		if typeof(raw_note) != TYPE_DICTIONARY:
			continue
		var lane := int(raw_note.get("lane", -1))
		if lane < 0 or lane >= MAX_LANE_COUNT:
			continue
		if not lane_notes.has(lane):
			lane_notes[lane] = []
		var notes: Array = lane_notes[lane]
		notes.append({"time": float(raw_note.get("time", 0.0))})

	for lane_key in lane_notes.keys():
		var notes: Array = lane_notes[lane_key]
		notes.sort_custom(func(a, b): return float(a.get("time", 0.0)) < float(b.get("time", 0.0)))
		lane_notes[lane_key] = notes
	return lane_notes

func set_speed_to_closest(value: float) -> void:
	var best_index := 0
	var best_delta := INF
	for i in range(SPEED_VALUES.size()):
		var delta := absf(float(SPEED_VALUES[i]) - value)
		if delta < best_delta:
			best_delta = delta
			best_index = i

	speed_index = best_index
	speed_scale = float(SPEED_VALUES[speed_index])

func get_random_range_start(mode: int) -> int:
	return clampi(int(random_range_starts.get(str(mode), RANDOM_LEVEL_MIN)), RANDOM_LEVEL_MIN, RANDOM_LEVEL_MAX)

func get_random_range_end(mode: int) -> int:
	return clampi(int(random_range_ends.get(str(mode), RANDOM_LEVEL_MAX)), RANDOM_LEVEL_MIN, RANDOM_LEVEL_MAX)

func set_random_range_start(mode: int, value: int) -> void:
	var mode_key := str(mode)
	var start_level := clampi(value, RANDOM_LEVEL_MIN, RANDOM_LEVEL_MAX)
	var end_level := get_random_range_end(mode)
	if start_level > end_level:
		end_level = start_level
	random_range_starts[mode_key] = start_level
	random_range_ends[mode_key] = end_level

func set_random_range_end(mode: int, value: int) -> void:
	var mode_key := str(mode)
	var end_level := clampi(value, RANDOM_LEVEL_MIN, RANDOM_LEVEL_MAX)
	var start_level := get_random_range_start(mode)
	if end_level < start_level:
		start_level = end_level
	random_range_starts[mode_key] = start_level
	random_range_ends[mode_key] = end_level

func reset_random_ranges() -> void:
	random_range_starts.clear()
	random_range_ends.clear()
	for mode in KEY_MODE_TABS:
		var mode_key := str(int(mode))
		random_range_starts[mode_key] = RANDOM_LEVEL_MIN
		random_range_ends[mode_key] = RANDOM_LEVEL_MAX

func adjust_selected_random_option(delta: int) -> void:
	if selected_random_option_index == 0:
		set_random_range_start(selected_key_mode, get_random_range_start(selected_key_mode) + delta)
	elif selected_random_option_index == 1:
		set_random_range_end(selected_key_mode, get_random_range_end(selected_key_mode) + delta)
	else:
		return
	save_settings()
	update_song_select_labels()
	queue_redraw()

func adjust_random_range_button(index: int, delta: int) -> void:
	if index < 0 or index > 1:
		return
	selected_random_option_index = index
	adjust_selected_random_option(delta)

func get_random_candidate_charts() -> Array:
	var candidates := []
	var start_level := get_random_range_start(selected_key_mode)
	var end_level := get_random_range_end(selected_key_mode)
	for info in chart_list:
		if typeof(info) != TYPE_DICTIONARY:
			continue
		if int(info.get("lane_count", DEFAULT_LANE_COUNT)) != selected_key_mode:
			continue
		var level := get_difficulty_level_value(info)
		if level >= start_level and level <= end_level:
			candidates.append(info)
	return candidates

func start_random_song() -> void:
	var candidates := get_random_candidate_charts()
	if candidates.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var selected: Dictionary = candidates[rng.randi_range(0, candidates.size() - 1)]
	start_song_run(selected, false, {})

func ensure_user_song_directories() -> void:
	var songs_path := ProjectSettings.globalize_path(USER_SONG_DIRECTORY)
	var charts_path := ProjectSettings.globalize_path(USER_CHART_DIRECTORY)
	var testing_path := ProjectSettings.globalize_path(USER_TEST_CHART_DIRECTORY)
	DirAccess.make_dir_recursive_absolute(songs_path)
	DirAccess.make_dir_recursive_absolute(charts_path)
	DirAccess.make_dir_recursive_absolute(testing_path)

func get_user_song_folder_path() -> String:
	ensure_user_song_directories()
	return ProjectSettings.globalize_path(USER_SONG_DIRECTORY)

func open_user_song_folder() -> void:
	var path := get_user_song_folder_path()
	OS.shell_open(path)
	chart_tool_message = "Folder opened"

func load_song_list() -> void:
	chart_list.clear()
	song_list.clear()
	ensure_user_song_directories()
	refresh_user_audio_files()
	add_charts_from_directory(CHART_DIRECTORY)
	add_charts_from_directory(USER_SONG_DIRECTORY, true)

	chart_list.sort_custom(func(a, b):
		var left := "%s %s" % [str(a.get("title", "")), str(a.get("difficulty", ""))]
		var right := "%s %s" % [str(b.get("title", "")), str(b.get("difficulty", ""))]
		return left < right
	)
	build_song_groups()
	selected_song_index = clampi(selected_song_index, 0, max(0, song_list.size() - 1))
	refresh_difficulty_list()

func build_song_groups() -> void:
	song_list.clear()
	var grouped := {}
	var chart_audio_identities := {}
	for info in chart_list:
		if str(info.get("validation_status", "")) == "testing":
			continue
		var key := get_song_key(info)
		if not grouped.has(key):
			var song := {
				"title": str(info.get("title", "Untitled")),
				"artist": str(info.get("artist", "Unknown Artist")),
				"bpm": int(info.get("bpm", 0)),
				"audio": str(info.get("audio", "")),
				"duration": float(info.get("duration", 0.0)),
				"max_lane_count": int(info.get("lane_count", DEFAULT_LANE_COUNT)),
				"note_count": 0,
				"hold_count": 0,
				"charts": [],
			}
			grouped[key] = song
			song_list.append(song)

		var song_entry: Dictionary = grouped[key]
		song_entry["duration"] = maxf(float(song_entry.get("duration", 0.0)), float(info.get("duration", 0.0)))
		song_entry["max_lane_count"] = maxi(int(song_entry.get("max_lane_count", DEFAULT_LANE_COUNT)), int(info.get("lane_count", DEFAULT_LANE_COUNT)))
		var audio_identity := get_audio_identity(str(info.get("audio", "")))
		if audio_identity != "":
			chart_audio_identities[audio_identity] = true
		if int(info.get("lane_count", DEFAULT_LANE_COUNT)) == selected_key_mode:
			var charts: Array = song_entry["charts"]
			charts.append(info)
			song_entry["note_count"] = maxi(int(song_entry.get("note_count", 0)), int(info.get("note_count", 0)))
			song_entry["hold_count"] = maxi(int(song_entry.get("hold_count", 0)), int(info.get("hold_count", 0)))

	for audio_info in user_audio_files:
		var audio_path := str(audio_info.get("path", ""))
		var audio_identity := get_audio_identity(audio_path)
		if audio_identity == "" or chart_audio_identities.has(audio_identity):
			continue
		var key := "audio||" + audio_identity
		if grouped.has(key):
			continue
		var song := {
			"title": str(audio_info.get("title", format_audio_title_from_path(audio_path))),
			"artist": "User Audio",
			"bpm": 0,
			"audio": audio_path,
			"duration": get_audio_duration(audio_path),
			"max_lane_count": selected_key_mode,
			"note_count": 0,
			"hold_count": 0,
			"charts": [],
			"is_audio_only": true,
		}
		grouped[key] = song
		song_list.append(song)

	for song in song_list:
		var charts: Array = song["charts"]
		charts.sort_custom(func(a, b): return get_difficulty_rank(a) < get_difficulty_rank(b))
		song["difficulty_count"] = charts.size()

	song_list.sort_custom(func(a, b):
		var left := "%s %s" % [str(a.get("title", "")), str(a.get("artist", ""))]
		var right := "%s %s" % [str(b.get("title", "")), str(b.get("artist", ""))]
		return left < right
	)
	song_list.insert(0, {
		"is_random_selector": true,
		"title": "Random Select",
		"artist": "%dK Range Picker" % selected_key_mode,
		"bpm": 0,
		"difficulty_count": 0,
		"charts": [],
	})

func refresh_difficulty_list() -> void:
	difficulty_list.clear()
	if song_list.is_empty():
		selected_difficulty_index = 0
		return

	var selected_song: Dictionary = song_list[selected_song_index]
	if bool(selected_song.get("is_random_selector", false)):
		selected_difficulty_index = 0
		return
	for info in selected_song.get("charts", []):
		difficulty_list.append(info)
	selected_difficulty_index = clampi(selected_difficulty_index, 0, max(0, difficulty_list.size() - 1))

func add_charts_from_directory(directory: String, quiet := false) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		if not quiet:
			push_error("Chart directory not found: " + directory)
		return

	dir.list_dir_begin()
	var filename := dir.get_next()
	while filename != "":
		if dir.current_is_dir():
			if not filename.begins_with("."):
				add_charts_from_directory(directory + "/" + filename, quiet)
		elif filename.ends_with(".json"):
			var path := directory + "/" + filename
			var info := read_chart_info(path)
			if not info.is_empty():
				chart_list.append(info)
		filename = dir.get_next()
	dir.list_dir_end()

func read_chart_info(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}

	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}

	var meta: Dictionary = parsed.get("meta", {})
	var raw_notes = parsed.get("notes", [])
	var lane_count := get_chart_lane_count(meta, raw_notes if typeof(raw_notes) == TYPE_ARRAY else [])
	var audio_path := resolve_chart_audio_path(path, str(meta.get("audio", "")))
	var note_count := 0
	var hold_count := 0
	if typeof(raw_notes) == TYPE_ARRAY:
		for raw_note in raw_notes:
			if typeof(raw_note) != TYPE_DICTIONARY:
				continue
			var lane := int(raw_note.get("lane", -1))
			if lane < 0 or lane >= lane_count:
				continue
			var start_time := float(raw_note.get("time", 0.0))
			var end_time := float(raw_note.get("end_time", start_time))
			if end_time > start_time + HOLD_MIN_DURATION:
				hold_count += 1
				note_count += 2
			else:
				note_count += 1

	return {
		"path": path,
		"title": str(meta.get("title", path.get_file().get_basename())),
		"artist": str(meta.get("artist", "Unknown Artist")),
		"bpm": int(meta.get("bpm", 0)),
		"difficulty": str(meta.get("difficulty", "TEST")),
		"lane_count": lane_count,
		"duration": float(meta.get("duration", 0.0)),
		"audio": audio_path,
		"validation_status": str(meta.get("validation_status", "")),
		"source": str(meta.get("source", "")),
		"note_count": note_count,
		"hold_count": hold_count,
	}

func resolve_chart_audio_path(chart_file_path: String, audio_path: String) -> String:
	if audio_path == "":
		return ""
	if audio_path.begins_with("res://") or audio_path.begins_with("user://") or audio_path.is_absolute_path():
		return audio_path
	return chart_file_path.get_base_dir() + "/" + audio_path

func load_audio_stream(audio_path: String) -> AudioStream:
	if audio_path == "":
		return null

	if ResourceLoader.exists(audio_path):
		var stream := load(audio_path) as AudioStream
		if stream != null:
			return stream

	var global_path := audio_path
	if audio_path.begins_with("res://") or audio_path.begins_with("user://"):
		global_path = ProjectSettings.globalize_path(audio_path)

	var extension := audio_path.get_extension().to_lower()
	match extension:
		"mp3":
			return AudioStreamMP3.load_from_file(global_path)
		"ogg":
			return AudioStreamOggVorbis.load_from_file(global_path)
		"wav":
			return AudioStreamWAV.load_from_file(global_path)
	return null

func refresh_user_audio_files() -> void:
	ensure_user_song_directories()
	user_audio_files.clear()
	add_audio_files_from_directory(USER_SONG_DIRECTORY)
	user_audio_files.sort_custom(func(a, b):
		return str(a.get("title", "")) < str(b.get("title", ""))
	)
	selected_user_audio_index = clampi(selected_user_audio_index, 0, max(0, user_audio_files.size() - 1))
	chart_tool_message = "%d audio files" % user_audio_files.size()

func add_audio_files_from_directory(directory: String) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return

	dir.list_dir_begin()
	var filename := dir.get_next()
	while filename != "":
		if dir.current_is_dir():
			if not filename.begins_with("."):
				add_audio_files_from_directory(directory + "/" + filename)
		else:
			var extension := filename.get_extension().to_lower()
			if SUPPORTED_AUDIO_EXTENSIONS.has(extension):
				var path := directory + "/" + filename
				user_audio_files.append({
					"path": path,
					"title": format_audio_title_from_path(path),
					"extension": extension.to_upper(),
				})
		filename = dir.get_next()
	dir.list_dir_end()

func format_audio_title_from_path(path: String) -> String:
	var title := path.get_file().get_basename().replace("_", " ").replace("-", " ")
	var words := title.split(" ", false)
	var cleaned := []
	for word in words:
		var text := str(word).strip_edges()
		if text != "":
			cleaned.append(text.capitalize())
	if cleaned.is_empty():
		return path.get_file().get_basename()
	return " ".join(cleaned)

func get_selected_user_audio() -> Dictionary:
	if user_audio_files.is_empty():
		return {}
	return user_audio_files[clampi(selected_user_audio_index, 0, user_audio_files.size() - 1)]

func get_audio_duration(audio_path: String) -> float:
	var stream := load_audio_stream(audio_path)
	if stream == null:
		return 0.0
	return maxf(0.0, stream.get_length())

func load_chart(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("Chart not found: " + path)
		return false

	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Chart JSON must be an object: " + path)
		return false

	chart_path = path
	chart_meta = parsed.get("meta", {})
	song_duration = float(chart_meta.get("duration", 0.0))
	chart_audio_offset_sec = float(chart_meta.get("audio_offset_sec", 0.0))
	chart.clear()
	last_chart_time = 0.0
	var raw_notes: Array = parsed.get("notes", [])
	apply_lane_count(get_chart_lane_count(chart_meta, raw_notes))
	update_layout()

	for raw_note in raw_notes:
		if typeof(raw_note) != TYPE_DICTIONARY:
			continue
		var lane := int(raw_note.get("lane", -1))
		if lane < 0 or lane >= current_lane_count:
			continue
		var start_time := float(raw_note.get("time", 0.0))
		var end_time := float(raw_note.get("end_time", start_time))
		var is_hold := end_time > start_time + HOLD_MIN_DURATION
		if not is_hold:
			end_time = start_time
		chart.append({
			"time": start_time,
			"end_time": end_time,
			"lane": lane,
			"is_hold": is_hold,
		})
		last_chart_time = maxf(last_chart_time, end_time)

	chart.sort_custom(func(a, b):
		if a["time"] == b["time"]:
			return a["lane"] < b["lane"]
		return a["time"] < b["time"]
	)
	total_notes = 0
	for note_data in chart:
		total_notes += get_chart_note_judgement_count(note_data)

	var audio_path := resolve_chart_audio_path(path, str(chart_meta.get("audio", "")))
	chart_meta["audio"] = audio_path
	var stream: AudioStream = load_audio_stream(audio_path)
	if stream == null:
		push_error("Audio not found or unsupported: " + audio_path)
		return false

	song_duration = maxf(song_duration, stream.get_length())
	song_player.stream = stream
	return true

func prepare_hud() -> void:
	for label in [score_label, combo_label, song_label, offset_label, state_label]:
		label.add_theme_color_override("font_color", Color(0.90, 0.93, 0.97))
		label.add_theme_font_size_override("font_size", 22)

	judge_label.add_theme_font_size_override("font_size", 42)
	judge_label.add_theme_color_override("font_color", Color.WHITE)
	state_label.add_theme_font_size_override("font_size", 28)

	play_speed_label = make_label("", 22, Color(0.90, 0.93, 0.97), HORIZONTAL_ALIGNMENT_LEFT)
	timing_label = make_label("", 24, Color(0.90, 0.93, 0.97), HORIZONTAL_ALIGNMENT_CENTER)
	timing_fast_label = make_label("", 21, Color(1.00, 0.86, 0.18), HORIZONTAL_ALIGNMENT_LEFT)
	timing_slow_label = make_label("", 21, Color(0.28, 0.52, 1.00), HORIZONTAL_ALIGNMENT_RIGHT)
	editor_save_label = make_label("SAVE", 24, Color(0.08, 0.12, 0.12), HORIZONTAL_ALIGNMENT_CENTER)
	editor_test_label = make_label("PLAYTEST", 24, Color(0.92, 0.96, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	editor_exit_label = make_label("EXIT", 24, Color(0.92, 0.96, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	for info_label in [score_label, combo_label, song_label, offset_label, play_speed_label]:
		info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_label.clip_text = true
		info_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		info_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	combo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combo_label.add_theme_font_size_override("font_size", 30)
	combo_label.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0, 0.66))

	for i in range(MAX_LANE_COUNT):
		var label := make_label("", 28, get_lane_color(i), HORIZONTAL_ALIGNMENT_CENTER)
		key_labels.append(label)
	apply_lane_count(DEFAULT_LANE_COUNT)

	for _i in range(EDITOR_TOOL_COUNT):
		var label := make_label("", 18, Color(0.90, 0.93, 0.97), HORIZONTAL_ALIGNMENT_CENTER)
		editor_tool_labels.append(label)

func make_label(text: String, font_size: int, color: Color, align: HorizontalAlignment) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	hud.add_child(label)
	return label

func build_menu_ui() -> void:
	title_label = make_label("PulseForge", 64, Color(0.96, 0.98, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	subtitle_label = make_label("RHYTHM LAB", 18, Color(0.50, 0.78, 1.00), HORIZONTAL_ALIGNMENT_LEFT)

	for item in MENU_ITEMS:
		var label := make_label(item, 34, Color(0.88, 0.92, 0.98), HORIZONTAL_ALIGNMENT_LEFT)
		menu_labels.append(label)

func build_song_select_ui() -> void:
	select_title_label = make_label("Song Select", 42, Color(0.96, 0.98, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	select_speed_label = make_label("", 24, Color(0.98, 0.78, 0.24), HORIZONTAL_ALIGNMENT_RIGHT)
	select_detail_label = make_label("", 24, Color(0.88, 0.92, 0.98), HORIZONTAL_ALIGNMENT_LEFT)
	select_record_label = make_label("", 22, Color(0.88, 0.92, 0.98), HORIZONTAL_ALIGNMENT_LEFT)
	select_grade_label = make_label("", 56, Color(0.66, 0.72, 0.80), HORIZONTAL_ALIGNMENT_RIGHT)
	select_judgement_label = make_label("", 21, Color(0.88, 0.92, 0.98), HORIZONTAL_ALIGNMENT_LEFT)
	select_meta_label = make_label("", 19, Color(0.98, 0.78, 0.24), HORIZONTAL_ALIGNMENT_LEFT)
	select_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	select_record_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	select_judgement_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	select_meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	select_meta_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP

	for mode in KEY_MODE_TABS:
		var label := make_label("%dK" % int(mode), 24, Color(0.88, 0.92, 0.98), HORIZONTAL_ALIGNMENT_CENTER)
		mode_tab_labels.append(label)

	for i in range(SONG_ROW_COUNT):
		var label := make_label("", 24, Color(0.88, 0.92, 0.98), HORIZONTAL_ALIGNMENT_LEFT)
		song_row_labels.append(label)

	for _i in range(2):
		var label := make_label("", 20, Color(0.96, 0.98, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
		select_replay_labels.append(label)

func build_settings_ui() -> void:
	settings_title_label = make_label("Settings", 44, Color(0.96, 0.98, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	settings_hint_label = make_label("RHYTHM OPTIONS", 18, Color(0.50, 0.78, 1.00), HORIZONTAL_ALIGNMENT_LEFT)

	for _i in range(SETTINGS_MAX_ROWS):
		var row_label := make_label("", 26, Color(0.88, 0.92, 0.98), HORIZONTAL_ALIGNMENT_LEFT)
		var value_label := make_label("", 26, Color(0.98, 0.78, 0.24), HORIZONTAL_ALIGNMENT_RIGHT)
		settings_row_labels.append(row_label)
		settings_value_labels.append(value_label)

func build_result_ui() -> void:
	result_title_label = make_label("Result Analysis", 42, Color(0.96, 0.98, 1.0), HORIZONTAL_ALIGNMENT_LEFT)
	result_score_label = make_label("", 34, Color(0.32, 1.00, 0.76), HORIZONTAL_ALIGNMENT_RIGHT)
	result_detail_label = make_label("", 22, Color(0.88, 0.92, 0.98), HORIZONTAL_ALIGNMENT_LEFT)
	result_stats_label = make_label("", 22, Color(0.88, 0.92, 0.98), HORIZONTAL_ALIGNMENT_LEFT)
	result_replay_label = make_label("", 20, Color(0.96, 0.98, 1.0), HORIZONTAL_ALIGNMENT_RIGHT)

	for _i in range(5):
		var label := make_label("", 14, Color(0.70, 0.76, 0.84), HORIZONTAL_ALIGNMENT_RIGHT)
		result_y_tick_labels.append(label)

	for _i in range(3):
		var label := make_label("", 14, Color(0.70, 0.76, 0.84), HORIZONTAL_ALIGNMENT_CENTER)
		result_x_tick_labels.append(label)

func build_pause_ui() -> void:
	pause_title_label = make_label("Paused", 46, Color(0.96, 0.98, 1.0), HORIZONTAL_ALIGNMENT_CENTER)
	pause_hint_label = make_label("ESC / RESUME: 3 SECOND READY", 17, Color(0.62, 0.70, 0.80), HORIZONTAL_ALIGNMENT_CENTER)
	for item in PAUSE_ITEMS:
		var label := make_label(item, 28, Color(0.88, 0.92, 0.98), HORIZONTAL_ALIGNMENT_CENTER)
		pause_button_labels.append(label)

func get_settings_row_gap() -> float:
	return 52.0

func get_settings_panel_rect(size: Vector2) -> Rect2:
	var item_count := get_settings_item_count()
	var panel_width: float = minf(620.0, size.x - 128.0)
	var panel_height: float = 132.0 + float(item_count) * get_settings_row_gap() + 24.0
	var panel_x: float = size.x * 0.5 - panel_width * 0.5
	var free_y: float = size.y - panel_height - 32.0
	var panel_y: float = clampf(size.y * 0.5 - panel_height * 0.5, 32.0, maxf(32.0, free_y))
	return Rect2(Vector2(panel_x, panel_y), Vector2(panel_width, panel_height))

func get_pause_panel_rect(size: Vector2) -> Rect2:
	var panel_size := Vector2(minf(420.0, size.x - 72.0), 330.0)
	return Rect2(size * 0.5 - panel_size * 0.5, panel_size)

func update_layout() -> void:
	var size := get_viewport_rect().size
	lane_gap = 0.0
	var lane_max_width := 84.0
	if current_lane_count >= 6:
		lane_max_width = 70.0
	elif current_lane_count == 5:
		lane_max_width = 76.0
	lane_width = clamp((size.x - 120.0 - lane_gap * float(current_lane_count - 1)) / float(current_lane_count), 42.0, lane_max_width)
	spawn_y = max(36.0, size.y * 0.045)
	hit_y = size.y - max(74.0, size.y * 0.10)
	update_scroll_speed()

	lane_centers.clear()
	var total_width := lane_width * float(current_lane_count) + lane_gap * float(current_lane_count - 1)
	var start_x := (size.x - total_width) * 0.5 + lane_width * 0.5
	for i in range(current_lane_count):
		lane_centers.append(start_x + i * (lane_width + lane_gap))

		if i < key_labels.size():
			var key_label := key_labels[i] as Label
			key_label.position = Vector2(lane_centers[i] - lane_width * 0.5, hit_y + 28.0)
			key_label.size = Vector2(lane_width, 42.0)

	for i in range(current_lane_count, key_labels.size()):
		var key_label := key_labels[i] as Label
		key_label.position = Vector2(-400.0, -400.0)
		key_label.size = Vector2.ZERO

	var play_info_width := 270.0 if current_lane_count >= 5 else 300.0
	score_label.position = Vector2(28.0, 22.0)
	score_label.size = Vector2(play_info_width, 34.0)
	combo_label.position = Vector2(size.x * 0.5 - 190.0, 20.0)
	combo_label.size = Vector2(380.0, 42.0)
	song_label.position = Vector2(28.0, 96.0)
	song_label.size = Vector2(min(play_info_width, size.x - 56.0), 50.0)
	offset_label.position = Vector2(28.0, 150.0)
	offset_label.size = Vector2(play_info_width, 52.0)
	play_speed_label.position = Vector2(28.0, 206.0)
	play_speed_label.size = Vector2(play_info_width, 74.0)

	judge_label.position = Vector2(size.x * 0.5 - 180.0, hit_y - 170.0)
	judge_label.size = Vector2(360.0, 70.0)
	timing_label.position = Vector2(size.x * 0.5 - 180.0, hit_y - 120.0)
	timing_label.size = Vector2(360.0, 34.0)
	var lane_left_for_timing := float(lane_centers[0]) - lane_width * 0.5 if not lane_centers.is_empty() else size.x * 0.5 - 160.0
	var lane_right_for_timing := float(lane_centers[current_lane_count - 1]) + lane_width * 0.5 if lane_centers.size() >= current_lane_count else size.x * 0.5 + 160.0
	timing_fast_label.position = Vector2(lane_left_for_timing, spawn_y + 10.0)
	timing_fast_label.size = Vector2(120.0, 28.0)
	timing_slow_label.position = Vector2(lane_right_for_timing - 120.0, spawn_y + 10.0)
	timing_slow_label.size = Vector2(120.0, 28.0)
	state_label.position = Vector2(size.x * 0.5 - 160.0, hit_y - 82.0)
	state_label.size = Vector2(320.0, 42.0)

	pause_button_rects.clear()
	var pause_panel := get_pause_panel_rect(size)
	pause_title_label.position = pause_panel.position + Vector2(28.0, 18.0)
	pause_title_label.size = Vector2(pause_panel.size.x - 56.0, 56.0)
	pause_hint_label.position = pause_panel.position + Vector2(28.0, 76.0)
	pause_hint_label.size = Vector2(pause_panel.size.x - 56.0, 30.0)
	for i in range(pause_button_labels.size()):
		var rect := Rect2(
			pause_panel.position + Vector2(42.0, 126.0 + float(i) * 58.0),
			Vector2(pause_panel.size.x - 84.0, 46.0)
		)
		pause_button_rects.append(rect)
		var label := pause_button_labels[i] as Label
		label.position = rect.position
		label.size = rect.size

	editor_save_button_rect = Rect2()
	editor_save_label.position = Vector2(-400.0, -400.0)
	editor_save_label.size = Vector2.ZERO
	editor_test_button_rect = Rect2(Vector2(size.x - 188.0, hit_y - 190.0), Vector2(160.0, 44.0))
	editor_test_label.position = editor_test_button_rect.position
	editor_test_label.size = editor_test_button_rect.size
	editor_exit_button_rect = Rect2(Vector2(size.x - 188.0, hit_y - 136.0), Vector2(160.0, 44.0))
	editor_exit_label.position = editor_exit_button_rect.position
	editor_exit_label.size = editor_exit_button_rect.size
	editor_tool_button_rects.clear()
	if not lane_centers.is_empty():
		var lane_right := float(lane_centers[current_lane_count - 1]) + lane_width * 0.5
		var tool_width := 112.0
		var tool_height := 36.0
		var tool_gap := 8.0
		var tool_panel_width := tool_width * 2.0 + tool_gap
		var tool_x := minf(lane_right + 32.0, size.x - tool_panel_width - 28.0)
		tool_x = maxf(tool_x, 28.0)
		var tool_y := maxf(72.0, spawn_y + 24.0)
		for i in range(editor_tool_labels.size()):
			var col := i % 2
			var row := int(i / 2)
			var rect := Rect2(
				Vector2(tool_x + float(col) * (tool_width + tool_gap), tool_y + float(row) * (tool_height + 10.0)),
				Vector2(tool_width, tool_height)
			)
			editor_tool_button_rects.append(rect)
			var label := editor_tool_labels[i] as Label
			label.position = rect.position
			label.size = rect.size

	title_label.position = Vector2(80.0, max(74.0, size.y * 0.16))
	title_label.size = Vector2(size.x - 160.0, 82.0)
	subtitle_label.position = Vector2(84.0, title_label.position.y - 30.0)
	subtitle_label.size = Vector2(size.x - 168.0, 28.0)

	for i in range(menu_labels.size()):
		var label := menu_labels[i] as Label
		label.position = Vector2(92.0, title_label.position.y + 136.0 + i * 68.0)
		label.size = Vector2(460.0, 48.0)

	var select_margin := clampf(size.x * 0.038, 36.0, 64.0)
	var select_gap := clampf(size.x * 0.015, 18.0, 28.0)
	var usable_select_width := maxf(760.0, size.x - select_margin * 2.0 - select_gap)
	var preferred_list_width := clampf(usable_select_width * 0.51, 540.0, 900.0)
	var minimum_detail_width := minf(540.0, usable_select_width * 0.43)
	select_list_x = select_margin
	select_list_y = max(92.0, size.y * 0.125)
	select_list_width = minf(preferred_list_width, usable_select_width - minimum_detail_width)
	select_row_height = clampf((size.y - select_list_y - 58.0) / float(SONG_ROW_COUNT), 62.0, 80.0)
	detail_x = select_list_x + select_list_width + select_gap
	detail_y = select_list_y
	detail_width = max(360.0, size.x - detail_x - select_margin)
	var select_panel_height := select_row_height * SONG_ROW_COUNT

	select_title_label.position = Vector2(select_list_x, select_list_y - 72.0)
	select_title_label.size = Vector2(360.0, 54.0)
	var mode_tab_start := select_list_x + maxf(430.0, select_list_width - 270.0)
	for i in range(mode_tab_labels.size()):
		var label := mode_tab_labels[i] as Label
		label.position = Vector2(mode_tab_start + i * 86.0, select_list_y - 63.0)
		label.size = Vector2(72.0, 40.0)
	select_speed_label.position = Vector2(max(detail_x, size.x - 390.0), select_list_y - 65.0)
	select_speed_label.size = Vector2(minf(312.0, size.x - detail_x - 64.0), 44.0)

	var detail_padding := 28.0
	var detail_content_x := detail_x + detail_padding
	var detail_content_width := detail_width - detail_padding * 2.0
	var replay_button_y := detail_y + select_panel_height - 64.0
	var record_y := detail_y + maxf(220.0, select_panel_height * 0.43)
	select_detail_label.position = Vector2(detail_content_x, detail_y + 28.0)
	select_detail_label.size = Vector2(detail_content_width, maxf(118.0, record_y - detail_y - 54.0))
	select_record_label.position = Vector2(detail_content_x, record_y)
	select_record_label.size = Vector2(detail_content_width * 0.62, 38.0)
	select_grade_label.position = Vector2(detail_content_x + detail_content_width * 0.55, record_y - 20.0)
	select_grade_label.size = Vector2(detail_content_width * 0.45, 76.0)
	select_judgement_label.position = Vector2(detail_content_x, record_y + 74.0)
	select_judgement_label.size = Vector2(detail_content_width, maxf(82.0, replay_button_y - record_y - 132.0))
	select_meta_label.position = Vector2(detail_content_x, replay_button_y - 82.0)
	select_meta_label.size = Vector2(detail_content_width, 56.0)

	select_replay_button_rects.clear()
	var replay_button_gap := 14.0
	var replay_button_width := (detail_width - 48.0 - replay_button_gap) * 0.5
	for i in range(select_replay_labels.size()):
		var rect := Rect2(
			Vector2(detail_x + 24.0 + float(i) * (replay_button_width + replay_button_gap), replay_button_y),
			Vector2(replay_button_width, 42.0)
		)
		select_replay_button_rects.append(rect)
		var label := select_replay_labels[i] as Label
		label.position = rect.position
		label.size = rect.size

	for i in range(song_row_labels.size()):
		var label := song_row_labels[i] as Label
		label.position = Vector2(select_list_x + 22.0, select_list_y + i * select_row_height + 4.0)
		label.size = Vector2(select_list_width - 44.0, select_row_height - 8.0)

	var settings_panel := get_settings_panel_rect(size)
	var settings_panel_width: float = settings_panel.size.x
	var settings_panel_x: float = settings_panel.position.x
	var settings_panel_y: float = settings_panel.position.y
	var settings_row_gap := get_settings_row_gap()
	settings_hint_label.position = Vector2(settings_panel_x + 36.0, settings_panel_y + 28.0)
	settings_hint_label.size = Vector2(settings_panel_width - 72.0, 28.0)
	settings_title_label.position = Vector2(settings_panel_x + 34.0, settings_panel_y + 56.0)
	settings_title_label.size = Vector2(settings_panel_width - 68.0, 58.0)

	for i in range(settings_row_labels.size()):
		var row_label := settings_row_labels[i] as Label
		var value_label := settings_value_labels[i] as Label
		var row_y: float = settings_panel_y + 132.0 + i * settings_row_gap
		row_label.position = Vector2(settings_panel_x + 42.0, row_y)
		row_label.size = Vector2(settings_panel_width * 0.52, 46.0)
		value_label.position = Vector2(settings_panel_x + settings_panel_width * 0.56, row_y)
		value_label.size = Vector2(settings_panel_width * 0.34, 46.0)

	var result_margin := clampf(size.x * 0.06, 46.0, 84.0)
	var result_top := maxf(42.0, size.y * 0.07)
	var compact_result := size.x < 920.0
	result_title_label.position = Vector2(result_margin, result_top)
	result_title_label.size = Vector2(size.x - result_margin * 2.0, 58.0)
	if compact_result:
		result_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		result_score_label.position = Vector2(result_margin, result_top + 54.0)
		result_score_label.size = Vector2(size.x - result_margin * 2.0, 52.0)
		result_replay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		result_replay_label.position = Vector2(result_margin, result_top + 96.0)
		result_replay_label.size = Vector2(size.x - result_margin * 2.0, 30.0)
		result_detail_label.position = Vector2(result_margin + 28.0, result_top + 118.0)
		result_stats_label.position = Vector2(result_margin + 28.0, result_top + 162.0)
	else:
		result_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		result_score_label.position = Vector2(size.x - result_margin - 440.0, result_top + 4.0)
		result_score_label.size = Vector2(440.0, 52.0)
		result_replay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		result_replay_label.position = Vector2(size.x - result_margin - 440.0, result_top + 55.0)
		result_replay_label.size = Vector2(440.0, 30.0)
		result_detail_label.position = Vector2(result_margin + 28.0, result_top + 74.0)
		result_stats_label.position = Vector2(result_margin + 28.0, result_top + 118.0)
	result_detail_label.size = Vector2(size.x - result_margin * 2.0 - 56.0, 34.0)
	result_stats_label.size = Vector2(size.x - result_margin * 2.0 - 56.0, 126.0)
	update_result_axis_labels(size)

	for note in active_notes:
		if is_instance_valid(note):
			note.lane_x = lane_centers[note.lane]
			note.hit_y = hit_y
			note.speed = note_speed
			note.lane_width = lane_width
			note.note_shape = note_shape_index
			note.queue_redraw()

	update_all_labels()
	queue_redraw()

func update_scroll_speed() -> void:
	var base_speed: float = (hit_y - spawn_y) / maxf(0.25, lead_time)
	note_speed = base_speed * speed_scale

func get_spawn_window() -> float:
	return lead_time / max(0.25, speed_scale)

func show_main_menu() -> void:
	song_player.stop()
	song_player.stream_paused = false
	clear_notes()
	clear_replay_overlay()
	reset_lane_pressed()
	replay_view_mode = false
	validation_mode = false
	validation_chart_path = ""
	validation_perfect_offsets.clear()
	state = GameState.MAIN_MENU
	started = false
	audio_started = false
	finished = false
	pause_resume_pending = false
	judge_label.text = ""
	update_all_labels()
	queue_redraw()

func show_song_select() -> void:
	song_player.stop()
	song_player.stream_paused = false
	clear_notes()
	clear_replay_overlay()
	reset_lane_pressed()
	replay_view_mode = false
	validation_mode = false
	validation_chart_path = ""
	validation_perfect_offsets.clear()
	select_replay_focus = -1
	load_song_list()
	state = GameState.SONG_SELECT
	started = false
	audio_started = false
	finished = false
	pause_resume_pending = false
	judge_label.text = ""
	update_all_labels()
	queue_redraw()

func show_import_tool() -> void:
	song_player.stop()
	song_player.stream_paused = false
	clear_notes()
	clear_replay_overlay()
	reset_lane_pressed()
	replay_view_mode = false
	select_replay_focus = -1
	refresh_user_audio_files()
	state = GameState.IMPORT_TOOL
	started = false
	audio_started = false
	finished = false
	pause_resume_pending = false
	judge_label.text = ""
	update_all_labels()
	queue_redraw()

func show_chart_editor() -> void:
	song_player.stop()
	song_player.stream_paused = false
	clear_notes()
	clear_replay_overlay()
	reset_lane_pressed()
	replay_view_mode = false
	select_replay_focus = -1
	refresh_user_audio_files()
	state = GameState.CHART_EDITOR
	started = false
	audio_started = false
	finished = false
	pause_resume_pending = false
	judge_label.text = ""
	update_all_labels()
	queue_redraw()

func show_chart_tool() -> void:
	song_player.stop()
	song_player.stream_paused = false
	clear_notes()
	clear_replay_overlay()
	reset_lane_pressed()
	replay_view_mode = false
	select_replay_focus = -1
	refresh_user_audio_files()
	state = GameState.CHART_TOOL
	started = false
	audio_started = false
	finished = false
	pause_resume_pending = false
	judge_label.text = ""
	update_all_labels()
	queue_redraw()

func show_chart_validation() -> void:
	song_player.stop()
	song_player.stream_paused = false
	clear_notes()
	clear_replay_overlay()
	reset_lane_pressed()
	replay_view_mode = false
	validation_mode = false
	validation_chart_path = ""
	select_replay_focus = -1
	refresh_validation_charts()
	state = GameState.CHART_VALIDATION
	started = false
	audio_started = false
	finished = false
	pause_resume_pending = false
	judge_label.text = ""
	update_all_labels()
	queue_redraw()

func close_chart_editor() -> void:
	song_player.stop()
	song_player.stream_paused = false
	editor_playing = false
	editor_dragging = false
	editor_selected_note_index = -1
	editor_exit_confirm = false
	editor_bpm_input_active = false
	reset_lane_pressed()
	state = GameState.CHART_EDITOR
	refresh_user_audio_files()
	load_song_list()
	update_all_labels()
	queue_redraw()

func request_close_chart_editor() -> void:
	if editor_bpm_input_active:
		cancel_editor_bpm_input()
		return
	if editor_dirty:
		editor_exit_confirm = true
		editor_message = "Unsaved: Enter save, D discard, Esc cancel"
		update_hud()
		queue_redraw()
		return
	close_chart_editor()

func discard_and_close_chart_editor() -> void:
	editor_dirty = false
	editor_exit_confirm = false
	close_chart_editor()

func save_and_close_chart_editor() -> void:
	if save_editor_chart():
		close_chart_editor()

func playtest_editor_chart() -> void:
	if editor_bpm_input_active:
		apply_editor_bpm_input()
		if editor_bpm_input_active:
			return
	if editor_playing:
		editor_current_time = get_editor_playback_chart_time()
		editor_playing = false
		song_player.stop()
	if not save_editor_chart():
		return
	var chart_info := read_chart_info(editor_save_path)
	if chart_info.is_empty():
		chart_info = {
			"path": editor_save_path,
			"title": str(editor_audio_info.get("title", "Untitled")),
			"artist": "User",
			"difficulty": "%dK User %d" % [current_lane_count, editor_level],
			"lane_count": current_lane_count,
		}
	start_song_run(chart_info, false, {})

func show_difficulty_select() -> void:
	if song_list.is_empty():
		show_song_select()
		return

	refresh_difficulty_list()
	select_replay_focus = -1
	state = GameState.DIFFICULTY_SELECT
	started = false
	audio_started = false
	finished = false
	judge_label.text = ""
	update_all_labels()
	queue_redraw()

func show_settings(previous_state: int) -> void:
	settings_previous_state = previous_state
	settings_page = SETTINGS_PAGE_MAIN
	settings_index = 0
	settings_key_mode = current_lane_count
	if previous_state == GameState.SONG_SELECT or previous_state == GameState.DIFFICULTY_SELECT:
		settings_key_mode = selected_key_mode
	remap_lane_index = -1
	state = GameState.SETTINGS
	if previous_state == GameState.PLAYING and song_player.playing:
		song_player.stream_paused = true
	elif previous_state == GameState.PLAYING and started and not audio_started:
		var audio_start_wall_time := chart_clock_start_time + get_chart_audio_start_time()
		paused_preroll_remaining = maxf(0.0, audio_start_wall_time - Time.get_ticks_msec() / 1000.0)
	elif previous_state == GameState.PLAYING and not started:
		paused_countdown_remaining = maxf(0.0, start_countdown_end_time - Time.get_ticks_msec() / 1000.0)
	update_all_labels()
	queue_redraw()

func pause_current_song() -> void:
	if state != GameState.PLAYING or finished:
		return

	if not started:
		paused_chart_time = 0.0
		paused_audio_time = 0.0
	else:
		paused_chart_time = maxf(0.0, get_adjusted_chart_time())
		paused_audio_time = maxf(0.0, paused_chart_time - chart_audio_offset_sec - offset_sec)
		if audio_started and song_player.stream != null:
			paused_audio_time = clampf(paused_audio_time, 0.0, song_player.stream.get_length())
	song_player.stop()
	song_player.stream_paused = false
	reset_lane_pressed()
	mouse_lane_pressed = -1
	pause_resume_pending = false
	pause_menu_index = 0
	state = GameState.PAUSED
	timing_label.text = ""
	timing_fast_label.text = ""
	timing_slow_label.text = ""
	clear_timing_direction_popups()
	show_judge("", Color.WHITE, 0.0)
	update_all_labels()
	queue_redraw()

func begin_pause_resume() -> void:
	if state != GameState.PAUSED:
		return

	pause_resume_pending = true
	started = false
	audio_started = false
	finished = false
	audio_end_wall_time = -1.0
	audio_end_chart_time = 0.0
	start_countdown_end_time = Time.get_ticks_msec() / 1000.0 + START_COUNTDOWN_SEC
	state = GameState.PLAYING
	clear_notes()
	reset_lane_pressed()
	timing_label.text = "GET READY"
	timing_fast_label.text = ""
	timing_slow_label.text = ""
	show_judge("%d" % int(ceil(START_COUNTDOWN_SEC)), Color(0.98, 0.78, 0.24), 0.7)
	update_all_labels()
	queue_redraw()

func begin_pause_resume_preroll() -> void:
	started = true
	audio_started = false
	finished = false
	audio_end_wall_time = -1.0
	audio_end_chart_time = 0.0
	var resume_window := get_spawn_window()
	var resume_chart_time := maxf(0.0, paused_chart_time - resume_window)
	chart_clock_start_time = Time.get_ticks_msec() / 1000.0 - (resume_chart_time - offset_sec)
	last_adjusted_chart_time = resume_chart_time
	next_note_index = find_first_note_index_at_or_after(paused_chart_time)
	clear_notes()
	reset_lane_pressed()
	song_player.stop()
	song_player.stream_paused = false
	timing_label.text = ""
	show_judge("GO", Color(0.18, 0.86, 0.58), 0.7)
	update_all_labels()

func begin_pause_resume_audio_playback() -> void:
	audio_started = true
	pause_resume_pending = false
	audio_end_wall_time = -1.0
	audio_end_chart_time = 0.0
	song_player.stop()
	song_player.stream_paused = false
	song_player.play(paused_audio_time)
	last_adjusted_chart_time = maxf(last_adjusted_chart_time, paused_chart_time)

func find_first_note_index_at_or_after(chart_time: float) -> int:
	for i in range(chart.size()):
		var note_data: Dictionary = chart[i]
		if float(note_data.get("time", 0.0)) >= chart_time - 0.001:
			return i
	return chart.size()

func close_settings() -> void:
	remap_lane_index = -1
	settings_page = SETTINGS_PAGE_MAIN
	state = settings_previous_state
	if state == GameState.PLAYING and song_player.stream_paused:
		song_player.stream_paused = false
	elif state == GameState.PLAYING and started and not audio_started and paused_preroll_remaining > 0.0:
		chart_clock_start_time = Time.get_ticks_msec() / 1000.0 + paused_preroll_remaining - get_chart_audio_start_time()
		paused_preroll_remaining = 0.0
	elif state == GameState.PLAYING and not started and paused_countdown_remaining > 0.0:
		start_countdown_end_time = Time.get_ticks_msec() / 1000.0 + paused_countdown_remaining
		paused_countdown_remaining = 0.0
	update_all_labels()
	queue_redraw()

func change_selected_user_audio(delta: int) -> void:
	if user_audio_files.is_empty():
		return
	selected_user_audio_index = wrap_index(selected_user_audio_index + delta, user_audio_files.size())
	update_all_labels()
	queue_redraw()

func change_selected_validation_chart(delta: int) -> void:
	if validation_chart_list.is_empty():
		return
	selected_validation_chart_index = wrap_index(selected_validation_chart_index + delta, validation_chart_list.size())
	update_all_labels()
	queue_redraw()

func refresh_validation_charts() -> void:
	ensure_user_song_directories()
	validation_chart_list.clear()
	add_validation_charts_from_directory(USER_TEST_CHART_DIRECTORY)
	validation_chart_list.sort_custom(func(a, b):
		var left := "%s %s" % [str(a.get("title", "")), str(a.get("difficulty", ""))]
		var right := "%s %s" % [str(b.get("title", "")), str(b.get("difficulty", ""))]
		return left < right
	)
	selected_validation_chart_index = clampi(selected_validation_chart_index, 0, max(0, validation_chart_list.size() - 1))
	validation_result_message = "%d testing charts" % validation_chart_list.size()

func add_validation_charts_from_directory(directory: String) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return

	dir.list_dir_begin()
	var filename := dir.get_next()
	while filename != "":
		if dir.current_is_dir():
			if not filename.begins_with("."):
				add_validation_charts_from_directory(directory + "/" + filename)
		elif filename.ends_with(".json"):
			var path := directory + "/" + filename
			var info := read_chart_info(path)
			if not info.is_empty() and str(info.get("validation_status", "")) == "testing":
				validation_chart_list.append(info)
		filename = dir.get_next()
	dir.list_dir_end()

func start_selected_validation_chart() -> void:
	if validation_chart_list.is_empty():
		validation_result_message = "No testing charts"
		update_all_labels()
		return
	var selected: Dictionary = validation_chart_list[selected_validation_chart_index]
	validation_mode = true
	validation_chart_path = str(selected.get("path", ""))
	validation_perfect_offsets.clear()
	start_song_run(selected, false, {})

func collect_validation_perfect_offset(signed_delta_sec: float) -> void:
	if validation_mode:
		validation_perfect_offsets.append(signed_delta_sec)

func finalize_validation_chart() -> void:
	if not validation_mode or validation_chart_path == "":
		return

	if validation_perfect_offsets.is_empty():
		validation_result_message = "Validation kept: no PERFECT samples"
		return

	var average_offset := 0.0
	for value in validation_perfect_offsets:
		average_offset += float(value)
	average_offset /= float(validation_perfect_offsets.size())

	var file := FileAccess.open(validation_chart_path, FileAccess.READ)
	if file == null:
		validation_result_message = "Validation failed: file missing"
		return
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		validation_result_message = "Validation failed: bad JSON"
		return

	var data: Dictionary = parsed
	var meta: Dictionary = data.get("meta", {})
	var raw_notes = data.get("notes", [])
	if typeof(raw_notes) != TYPE_ARRAY:
		validation_result_message = "Validation failed: no notes"
		return

	for i in range(raw_notes.size()):
		if typeof(raw_notes[i]) != TYPE_DICTIONARY:
			continue
		var note_data: Dictionary = raw_notes[i]
		var original_time := float(note_data.get("time", 0.0))
		note_data["time"] = snappedf(maxf(0.0, original_time + average_offset), 0.001)
		if note_data.has("end_time"):
			var original_end_time := float(note_data.get("end_time", original_time))
			note_data["end_time"] = snappedf(maxf(float(note_data["time"]), original_end_time + average_offset), 0.001)
		raw_notes[i] = note_data

	meta["validation_status"] = "validated"
	meta["validation"] = {
		"method": "perfect_average_offset_v1",
		"perfect_samples": validation_perfect_offsets.size(),
		"average_perfect_ms": snappedf(average_offset * 1000.0, 0.01),
		"applied_shift_ms": snappedf(average_offset * 1000.0, 0.01),
		"validated_at": int(Time.get_unix_time_from_system()),
	}
	data["meta"] = meta
	data["notes"] = raw_notes

	var title := str(meta.get("title", validation_chart_path.get_file().get_basename()))
	var slug := make_filename_slug(title)
	var final_name := "%s_validated_%s.json" % [
		slug,
		Time.get_datetime_string_from_system(false, true).replace(":", "").replace("-", "").replace("T", "_"),
	]
	var final_path := USER_CHART_DIRECTORY + "/" + final_name
	var out := FileAccess.open(final_path, FileAccess.WRITE)
	if out == null:
		validation_result_message = "Validation failed: save error"
		return
	out.store_string(JSON.stringify(data, "  "))
	current_chart_info["path"] = final_path
	current_chart_info["validation_status"] = "validated"
	chart_path = final_path
	DirAccess.remove_absolute(ProjectSettings.globalize_path(validation_chart_path))
	load_song_list()
	refresh_validation_charts()
	validation_result_message = "Validated %.1f ms from %d PERFECT" % [
		average_offset * 1000.0,
		validation_perfect_offsets.size(),
	]

func adjust_chart_tool_level(delta: int) -> void:
	chart_tool_level = clampi(chart_tool_level + delta, CHART_TOOL_LEVEL_MIN, CHART_TOOL_LEVEL_MAX)
	chart_tool_message = "Level %02d" % chart_tool_level
	update_all_labels()
	queue_redraw()

func adjust_editor_level(delta: int) -> void:
	editor_level = clampi(editor_level + delta, CHART_TOOL_LEVEL_MIN, CHART_TOOL_LEVEL_MAX)
	editor_message = "Level %02d" % editor_level
	update_all_labels()
	queue_redraw()

func get_editor_snapshot() -> Dictionary:
	return {
		"notes": editor_notes.duplicate(true),
		"bpm": editor_bpm,
		"snap_steps": editor_snap_steps,
		"level": editor_level,
		"audio_offset": editor_audio_offset_sec,
		"selected": editor_selected_note_index,
	}

func restore_editor_snapshot(snapshot: Dictionary) -> void:
	editor_notes = snapshot.get("notes", []).duplicate(true)
	editor_bpm = clampf(float(snapshot.get("bpm", EDITOR_DEFAULT_BPM)), 40.0, 300.0)
	editor_snap_steps = get_valid_editor_snap_steps(int(snapshot.get("snap_steps", EDITOR_DEFAULT_SNAP_STEPS)))
	editor_level = clampi(int(snapshot.get("level", editor_level)), CHART_TOOL_LEVEL_MIN, CHART_TOOL_LEVEL_MAX)
	editor_audio_offset_sec = clampf(float(snapshot.get("audio_offset", editor_audio_offset_sec)), -5.0, 5.0)
	editor_selected_note_index = clampi(int(snapshot.get("selected", -1)), -1, editor_notes.size() - 1)
	sort_editor_notes()
	if editor_playing:
		editor_play_start_time = Time.get_ticks_msec() / 1000.0
		editor_play_start_chart_time = editor_current_time
		sync_editor_audio_to_chart_time(true)
	update_hud()
	queue_redraw()

func mark_editor_dirty() -> void:
	editor_dirty = true
	editor_exit_confirm = false

func push_editor_undo() -> void:
	editor_undo_stack.append(get_editor_snapshot())
	if editor_undo_stack.size() > EDITOR_UNDO_LIMIT:
		editor_undo_stack.remove_at(0)
	editor_redo_stack.clear()

func undo_editor_change() -> void:
	if editor_undo_stack.is_empty():
		editor_message = "Nothing to undo"
		update_hud()
		return
	editor_redo_stack.append(get_editor_snapshot())
	var snapshot: Dictionary = editor_undo_stack.pop_back()
	restore_editor_snapshot(snapshot)
	mark_editor_dirty()
	editor_message = "Undo"
	update_hud()
	queue_redraw()

func redo_editor_change() -> void:
	if editor_redo_stack.is_empty():
		editor_message = "Nothing to redo"
		update_hud()
		return
	editor_undo_stack.append(get_editor_snapshot())
	var snapshot: Dictionary = editor_redo_stack.pop_back()
	restore_editor_snapshot(snapshot)
	mark_editor_dirty()
	editor_message = "Redo"
	update_hud()
	queue_redraw()

func get_valid_editor_snap_steps(value: int) -> int:
	if EDITOR_SNAP_STEP_OPTIONS.has(value):
		return value
	return EDITOR_DEFAULT_SNAP_STEPS

func format_editor_snap_text() -> String:
	if editor_snap_steps <= 1:
		return "1 BEAT"
	return "1/%d BEAT" % editor_snap_steps

func adjust_editor_bpm(delta: float) -> void:
	push_editor_undo()
	editor_bpm = clampf(editor_bpm + delta, 40.0, 300.0)
	mark_editor_dirty()
	editor_message = "BPM %d" % int(round(editor_bpm))
	update_hud()
	queue_redraw()

func start_editor_bpm_input() -> void:
	editor_bpm_input_active = true
	editor_bpm_input_buffer = "%.2f" % editor_bpm
	editor_bpm_input_buffer = editor_bpm_input_buffer.trim_suffix(".00")
	editor_message = "Type BPM, Enter apply"
	update_hud()
	queue_redraw()

func cancel_editor_bpm_input() -> void:
	editor_bpm_input_active = false
	editor_bpm_input_buffer = ""
	editor_message = "BPM canceled"
	update_hud()
	queue_redraw()

func apply_editor_bpm_input() -> void:
	var value := float(editor_bpm_input_buffer)
	if value < 40.0 or value > 300.0:
		editor_message = "BPM 40-300"
		update_hud()
		queue_redraw()
		return
	push_editor_undo()
	editor_bpm = snappedf(value, 0.01)
	mark_editor_dirty()
	editor_bpm_input_active = false
	editor_bpm_input_buffer = ""
	editor_message = "BPM %.2f" % editor_bpm
	update_hud()
	queue_redraw()

func handle_editor_bpm_text_input(event: InputEventKey) -> void:
	var code := get_event_key(event)
	if code == KEY_ESCAPE:
		cancel_editor_bpm_input()
		return
	if code == KEY_ENTER or code == KEY_KP_ENTER:
		apply_editor_bpm_input()
		return
	if code == KEY_BACKSPACE or code == KEY_DELETE:
		if editor_bpm_input_buffer.length() > 0:
			editor_bpm_input_buffer = editor_bpm_input_buffer.substr(0, editor_bpm_input_buffer.length() - 1)
		update_hud()
		queue_redraw()
		return

	var character := String.chr(event.unicode) if event.unicode > 0 else ""
	if character >= "0" and character <= "9":
		if editor_bpm_input_buffer.length() < 7:
			editor_bpm_input_buffer += character
	elif character == "." and editor_bpm_input_buffer.find(".") == -1:
		editor_bpm_input_buffer += character
	update_hud()
	queue_redraw()

func adjust_editor_snap(delta: int) -> void:
	var current_index := EDITOR_SNAP_STEP_OPTIONS.find(editor_snap_steps)
	if current_index == -1:
		current_index = EDITOR_SNAP_STEP_OPTIONS.find(EDITOR_DEFAULT_SNAP_STEPS)
	current_index = wrap_index(current_index + delta, EDITOR_SNAP_STEP_OPTIONS.size())
	editor_snap_steps = int(EDITOR_SNAP_STEP_OPTIONS[current_index])
	mark_editor_dirty()
	editor_message = "Snap " + format_editor_snap_text()
	update_hud()
	queue_redraw()

func adjust_editor_zoom(delta_seconds: float) -> void:
	editor_view_seconds = clampf(editor_view_seconds + delta_seconds, EDITOR_MIN_VIEW_SECONDS, EDITOR_MAX_VIEW_SECONDS)
	editor_message = "View %.1fs" % editor_view_seconds
	update_hud()
	queue_redraw()

func format_editor_audio_offset_text() -> String:
	var milliseconds := int(round(editor_audio_offset_sec * 1000.0))
	if milliseconds == 0:
		return "Song +0ms"
	return "Song %+dms" % milliseconds

func adjust_editor_audio_offset(delta_sec: float) -> void:
	push_editor_undo()
	editor_audio_offset_sec = snappedf(clampf(editor_audio_offset_sec + delta_sec, -5.0, 5.0), 0.001)
	mark_editor_dirty()
	if editor_playing:
		editor_play_start_time = Time.get_ticks_msec() / 1000.0
		editor_play_start_chart_time = editor_current_time
		sync_editor_audio_to_chart_time(true)
	editor_message = format_editor_audio_offset_text()
	update_hud()
	queue_redraw()

func shift_editor_notes(delta_sec: float) -> void:
	if editor_notes.is_empty():
		editor_message = "No notes to shift"
		update_hud()
		return
	push_editor_undo()
	for i in range(editor_notes.size()):
		var note_data: Dictionary = editor_notes[i]
		var start_time := maxf(0.0, float(note_data.get("time", 0.0)) + delta_sec)
		var end_time := maxf(start_time, float(note_data.get("end_time", start_time)) + delta_sec)
		note_data["time"] = snappedf(start_time, 0.001)
		if note_data.has("end_time"):
			note_data["end_time"] = snappedf(end_time, 0.001)
	mark_editor_dirty()
	editor_message = "Shift %+d ms" % int(round(delta_sec * 1000.0))
	update_hud()
	queue_redraw()

func nudge_selected_editor_note(delta_lane: int, delta_time: float) -> void:
	if editor_selected_note_index < 0 or editor_selected_note_index >= editor_notes.size():
		editor_message = "No note selected"
		update_hud()
		return
	push_editor_undo()
	var note_data: Dictionary = editor_notes[editor_selected_note_index]
	var lane := clampi(int(note_data.get("lane", 0)) + delta_lane, 0, current_lane_count - 1)
	var start_time := maxf(0.0, float(note_data.get("time", 0.0)) + delta_time)
	var end_time := maxf(start_time, float(note_data.get("end_time", start_time)) + delta_time)
	note_data["lane"] = lane
	note_data["time"] = snappedf(start_time, 0.001)
	if note_data.has("end_time"):
		note_data["end_time"] = snappedf(end_time, 0.001)
	sort_editor_notes()
	editor_selected_note_index = find_editor_note_index(lane, start_time)
	mark_editor_dirty()
	editor_message = "Nudged"
	update_hud()
	queue_redraw()

func clear_editor_notes() -> void:
	if editor_notes.is_empty():
		editor_message = "No notes"
		update_hud()
		return
	push_editor_undo()
	editor_notes.clear()
	editor_selected_note_index = -1
	mark_editor_dirty()
	editor_message = "Cleared"
	update_hud()
	queue_redraw()

func normalize_editor_audio_path(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path

func editor_audio_paths_match(left: String, right: String) -> bool:
	if left == right:
		return true
	return normalize_editor_audio_path(left) == normalize_editor_audio_path(right)

func find_latest_editor_chart_for_audio(audio_path: String, lane_count: int) -> String:
	ensure_user_song_directories()
	var best := {"path": "", "modified": -1}
	collect_editor_chart_candidates(USER_CHART_DIRECTORY, audio_path, lane_count, best)
	return str(best.get("path", ""))

func collect_editor_chart_candidates(directory: String, audio_path: String, lane_count: int, best: Dictionary) -> void:
	var dir := DirAccess.open(directory)
	if dir == null:
		return
	dir.list_dir_begin()
	var filename := dir.get_next()
	while filename != "":
		if dir.current_is_dir():
			if not filename.begins_with("."):
				collect_editor_chart_candidates(directory + "/" + filename, audio_path, lane_count, best)
		elif filename.ends_with(".json"):
			var path := directory + "/" + filename
			var info := read_chart_info(path)
			if not info.is_empty():
				var source := str(info.get("source", ""))
				if source.find("Manual Editor") != -1 and int(info.get("lane_count", DEFAULT_LANE_COUNT)) == lane_count:
					if editor_audio_paths_match(str(info.get("audio", "")), audio_path):
						var modified := int(FileAccess.get_modified_time(ProjectSettings.globalize_path(path)))
						if modified > int(best.get("modified", -1)):
							best["path"] = path
							best["modified"] = modified
		filename = dir.get_next()
	dir.list_dir_end()

func load_existing_editor_chart(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var meta: Dictionary = parsed.get("meta", {})
	var raw_notes = parsed.get("notes", [])
	if typeof(raw_notes) != TYPE_ARRAY:
		return false
	editor_notes.clear()
	for raw_note in raw_notes:
		if typeof(raw_note) != TYPE_DICTIONARY:
			continue
		var note_data: Dictionary = raw_note
		var lane := int(note_data.get("lane", -1))
		if lane < 0 or lane >= current_lane_count:
			continue
		var start_time := snappedf(maxf(0.0, float(note_data.get("time", 0.0))), 0.001)
		var end_time := snappedf(maxf(start_time, float(note_data.get("end_time", start_time))), 0.001)
		var editor_note := {
			"time": start_time,
			"lane": lane,
			"type": "tap",
		}
		if end_time - start_time > HOLD_MIN_DURATION:
			editor_note["end_time"] = end_time
			editor_note["type"] = "hold"
		editor_notes.append(editor_note)
	editor_bpm = clampf(float(meta.get("bpm", editor_bpm)), 40.0, 300.0)
	editor_snap_steps = get_valid_editor_snap_steps(int(meta.get("snap_steps", editor_snap_steps)))
	editor_audio_offset_sec = clampf(float(meta.get("audio_offset_sec", 0.0)), -5.0, 5.0)
	var parsed_level := get_difficulty_level_value(meta)
	if parsed_level >= 0:
		editor_level = clampi(parsed_level, CHART_TOOL_LEVEL_MIN, CHART_TOOL_LEVEL_MAX)
	sort_editor_notes()
	editor_save_path = path
	editor_loaded_existing = true
	editor_dirty = false
	editor_exit_confirm = false
	editor_selected_note_index = -1
	return true

func open_chart_editor_for_selected_audio() -> void:
	var audio_info := get_selected_user_audio()
	if audio_info.is_empty():
		editor_message = "No audio selected"
		update_all_labels()
		return

	var audio_path := str(audio_info.get("path", ""))
	var stream := load_audio_stream(audio_path)
	if stream == null:
		editor_message = "Unsupported audio"
		update_all_labels()
		return

	editor_audio_info = audio_info.duplicate(true)
	editor_notes.clear()
	editor_current_time = 0.0
	editor_selected_note_index = -1
	editor_dragging = false
	editor_drag_lane = -1
	editor_drag_start_time = 0.0
	editor_bpm = EDITOR_DEFAULT_BPM
	editor_snap_steps = EDITOR_DEFAULT_SNAP_STEPS
	editor_view_seconds = EDITOR_DEFAULT_VIEW_SECONDS
	editor_audio_offset_sec = 0.0
	editor_playing = false
	editor_play_start_time = 0.0
	editor_play_start_chart_time = 0.0
	editor_save_path = ""
	editor_loaded_existing = false
	editor_dirty = false
	editor_exit_confirm = false
	editor_undo_stack.clear()
	editor_redo_stack.clear()
	editor_message = "Click tap, drag hold"
	apply_lane_count(selected_key_mode)
	var existing_path := find_latest_editor_chart_for_audio(audio_path, current_lane_count)
	if existing_path != "" and load_existing_editor_chart(existing_path):
		editor_message = "Loaded " + existing_path.get_file()
	clear_notes()
	clear_replay_overlay()
	reset_lane_pressed()
	mouse_lane_pressed = -1
	song_player.stream = stream
	song_player.stop()
	song_player.stream_paused = false
	state = GameState.CHART_EDITING
	started = false
	audio_started = false
	finished = false
	update_all_labels()
	queue_redraw()

func update_chart_editor() -> void:
	if editor_playing:
		editor_current_time = get_editor_playback_chart_time()
		sync_editor_audio_to_chart_time(false)
	update_hud()

func get_editor_audio_time(chart_time: float) -> float:
	return chart_time - editor_audio_offset_sec

func get_editor_playback_chart_time() -> float:
	var now := Time.get_ticks_msec() / 1000.0
	return maxf(0.0, editor_play_start_chart_time + now - editor_play_start_time)

func sync_editor_audio_to_chart_time(force_seek: bool) -> void:
	if song_player.stream == null:
		return
	var audio_time := get_editor_audio_time(editor_current_time)
	if audio_time < 0.0:
		if song_player.playing:
			song_player.stop()
		return
	var stream_length := song_player.stream.get_length()
	if stream_length > 0.0 and audio_time > stream_length:
		song_player.stop()
		editor_playing = false
		return
	if not song_player.playing:
		song_player.play(audio_time)
	elif force_seek or absf(song_player.get_playback_position() - audio_time) > 0.08:
		song_player.play(audio_time)

func toggle_chart_editor_playback() -> void:
	if song_player.stream == null:
		return
	if editor_playing:
		editor_current_time = get_editor_playback_chart_time()
		editor_playing = false
		song_player.stop()
	else:
		editor_playing = true
		editor_play_start_time = Time.get_ticks_msec() / 1000.0
		editor_play_start_chart_time = editor_current_time
		sync_editor_audio_to_chart_time(true)
	update_hud()
	queue_redraw()

func seek_chart_editor(delta_sec: float) -> void:
	editor_current_time = maxf(0.0, editor_current_time + delta_sec)
	if editor_playing:
		editor_play_start_time = Time.get_ticks_msec() / 1000.0
		editor_play_start_chart_time = editor_current_time
		sync_editor_audio_to_chart_time(true)
	update_hud()
	queue_redraw()

func get_editor_snap_seconds() -> float:
	return 60.0 / maxf(1.0, editor_bpm) / float(editor_snap_steps)

func snap_editor_time(time_sec: float) -> float:
	return snappedf(maxf(0.0, time_sec), get_editor_snap_seconds())

func get_editor_pixels_per_second() -> float:
	return maxf(48.0, (hit_y - spawn_y) / maxf(EDITOR_MIN_VIEW_SECONDS, editor_view_seconds))

func get_editor_time_at_position(position: Vector2) -> float:
	var pixels_per_second := get_editor_pixels_per_second()
	return snap_editor_time(editor_current_time + (hit_y - position.y) / pixels_per_second)

func find_editor_note_index(lane: int, time_sec: float) -> int:
	var threshold := maxf(0.075, get_editor_snap_seconds() * 0.6)
	var best_index := -1
	var best_delta := INF
	for i in range(editor_notes.size()):
		var note_data: Dictionary = editor_notes[i]
		if int(note_data.get("lane", -1)) != lane:
			continue
		var start_time := float(note_data.get("time", 0.0))
		var end_time := float(note_data.get("end_time", start_time))
		var delta := minf(absf(start_time - time_sec), absf(end_time - time_sec))
		if time_sec >= start_time and time_sec <= end_time:
			delta = 0.0
		if delta < best_delta:
			best_delta = delta
			best_index = i
	return best_index if best_delta <= threshold else -1

func add_editor_note(lane: int, start_time: float, end_time: float) -> void:
	if lane < 0 or lane >= current_lane_count:
		return
	push_editor_undo()
	var note_start := minf(start_time, end_time)
	var note_end := maxf(start_time, end_time)
	var note_data := {
		"time": snappedf(note_start, 0.001),
		"lane": lane,
		"type": "tap",
	}
	if note_end - note_start > maxf(HOLD_MIN_DURATION, get_editor_snap_seconds() * 0.75):
		note_data["end_time"] = snappedf(note_end, 0.001)
		note_data["type"] = "hold"
	editor_notes.append(note_data)
	sort_editor_notes()
	editor_selected_note_index = find_editor_note_index(lane, note_start)
	mark_editor_dirty()
	editor_message = "Notes %d" % editor_notes.size()
	update_hud()
	queue_redraw()

func sort_editor_notes() -> void:
	editor_notes.sort_custom(func(a, b):
		if float(a.get("time", 0.0)) == float(b.get("time", 0.0)):
			return int(a.get("lane", 0)) < int(b.get("lane", 0))
		return float(a.get("time", 0.0)) < float(b.get("time", 0.0))
	)

func delete_selected_editor_note() -> void:
	if editor_selected_note_index < 0 or editor_selected_note_index >= editor_notes.size():
		return
	push_editor_undo()
	editor_notes.remove_at(editor_selected_note_index)
	editor_selected_note_index = -1
	mark_editor_dirty()
	editor_message = "Deleted"
	update_hud()
	queue_redraw()

func delete_editor_note_at_position(position: Vector2) -> void:
	var lane := get_lane_at_position(position)
	if lane == -1:
		return
	var note_time := get_editor_time_at_position(position)
	var note_index := find_editor_note_index(lane, note_time)
	if note_index == -1:
		return
	editor_selected_note_index = note_index
	delete_selected_editor_note()

func execute_editor_tool_button(index: int) -> void:
	match index:
		0:
			toggle_chart_editor_playback()
		1:
			save_editor_chart()
		2:
			adjust_editor_bpm(-1.0)
		3:
			adjust_editor_bpm(1.0)
		4:
			adjust_editor_snap(-1)
		5:
			adjust_editor_snap(1)
		6:
			adjust_editor_audio_offset(-get_editor_snap_seconds())
		7:
			adjust_editor_audio_offset(get_editor_snap_seconds())
		8:
			adjust_editor_zoom(-1.0)
		9:
			adjust_editor_zoom(1.0)
		10:
			shift_editor_notes(-get_editor_snap_seconds())
		11:
			shift_editor_notes(get_editor_snap_seconds())
		12:
			undo_editor_change()
		13:
			redo_editor_change()

func handle_chart_editing_mouse(event: InputEventMouseButton) -> void:
	if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		seek_chart_editor(-get_editor_snap_seconds())
		return
	if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		seek_chart_editor(get_editor_snap_seconds())
		return

	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			if editor_test_button_rect.has_point(event.position):
				playtest_editor_chart()
				return
			if editor_exit_button_rect.has_point(event.position):
				request_close_chart_editor()
				return
			for i in range(editor_tool_button_rects.size()):
				var rect: Rect2 = editor_tool_button_rects[i]
				if rect.has_point(event.position):
					execute_editor_tool_button(i)
					return
			var lane := get_lane_at_position(event.position)
			if lane == -1:
				return
			var note_time := get_editor_time_at_position(event.position)
			var existing_index := find_editor_note_index(lane, note_time)
			if existing_index != -1:
				editor_selected_note_index = existing_index
				editor_dragging = false
				editor_message = "Selected"
				update_hud()
				queue_redraw()
				return
			editor_dragging = true
			editor_drag_lane = lane
			editor_drag_start_time = note_time
		elif editor_dragging:
			var end_time := get_editor_time_at_position(event.position)
			add_editor_note(editor_drag_lane, editor_drag_start_time, end_time)
			editor_dragging = false
			editor_drag_lane = -1
	elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
		delete_editor_note_at_position(event.position)

func save_editor_chart() -> bool:
	if editor_audio_info.is_empty():
		editor_message = "No audio"
		update_hud()
		return false
	if editor_notes.is_empty():
		editor_message = "No notes to save"
		update_hud()
		return false

	ensure_user_song_directories()
	sort_editor_notes()
	var audio_path := str(editor_audio_info.get("path", ""))
	var title := str(editor_audio_info.get("title", format_audio_title_from_path(audio_path)))
	var duration := get_audio_duration(audio_path)
	var hold_count := 0
	var saved_notes := []
	for note in editor_notes:
		var note_data: Dictionary = note
		var out_note := {
			"time": snappedf(float(note_data.get("time", 0.0)), 0.001),
			"lane": int(note_data.get("lane", 0)),
			"type": "tap",
		}
		if note_data.has("end_time"):
			out_note["end_time"] = snappedf(float(note_data.get("end_time", note_data.get("time", 0.0))), 0.001)
			out_note["type"] = "hold"
			hold_count += 1
		saved_notes.append(out_note)

	var data := {
		"meta": {
			"title": title,
			"artist": "User",
			"bpm": int(round(editor_bpm)),
			"snap_steps": editor_snap_steps,
			"audio_offset_sec": snappedf(editor_audio_offset_sec, 0.001),
			"duration": snappedf(duration, 0.001),
			"difficulty": "%dK User %d" % [current_lane_count, editor_level],
			"lane_count": current_lane_count,
			"key_mode": "%dK" % current_lane_count,
			"audio": audio_path,
			"source": "PulseForge Manual Editor",
			"editor_version": 2,
			"hold_count": hold_count,
		},
		"notes": saved_notes,
	}
	var save_path := editor_save_path
	if save_path == "":
		var slug := make_filename_slug(title)
		var timestamp := Time.get_datetime_string_from_system(false, true).replace(":", "").replace("-", "").replace("T", "_")
		var filename := "%s_manual_%dk_%02d_%s.json" % [slug, current_lane_count, editor_level, timestamp]
		save_path = USER_CHART_DIRECTORY + "/" + filename
	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		editor_message = "Save failed"
		update_hud()
		return false
	file.store_string(JSON.stringify(data, "  "))
	editor_save_path = save_path
	editor_loaded_existing = true
	editor_dirty = false
	editor_exit_confirm = false
	editor_message = "Saved " + save_path.get_file()
	load_song_list()
	update_hud()
	queue_redraw()
	return true

func generate_ai_chart_for_selected_audio() -> void:
	var audio_info := get_selected_user_audio()
	if audio_info.is_empty():
		chart_tool_message = "No audio selected"
		update_all_labels()
		return

	var audio_user_path := str(audio_info.get("path", ""))
	var audio_global_path := ProjectSettings.globalize_path(audio_user_path)
	var script_path := ProjectSettings.globalize_path(AI_CHART_SCRIPT)
	var out_dir := ProjectSettings.globalize_path(USER_CHART_DIRECTORY)
	ensure_user_song_directories()
	if not FileAccess.file_exists(script_path):
		chart_tool_message = "AI script missing"
		update_all_labels()
		return

	chart_tool_message = "Generating AI..."
	update_all_labels()
	queue_redraw()

	var args := [
		script_path,
		"--audio-path", audio_global_path,
		"--audio-meta", audio_user_path,
		"--title", str(audio_info.get("title", "Untitled")),
		"--artist", "User",
		"--key-mode", str(selected_key_mode),
		"--level", str(chart_tool_level),
		"--out-dir", out_dir,
	]
	var output := []
	var exit_code := OS.execute("python3", args, output, true, false)
	var output_text := ""
	for item in output:
		output_text += str(item)

	if exit_code != 0:
		chart_tool_message = "AI failed %d" % exit_code
		if output_text.strip_edges() != "":
			var lines := output_text.strip_edges().split("\n")
			chart_tool_message += "  " + str(lines[lines.size() - 1]).left(44)
		update_all_labels()
		queue_redraw()
		return

	var generated_path := get_generated_chart_path_from_output(output_text)
	load_song_list()
	refresh_user_audio_files()
	if generated_path != "":
		chart_tool_message = "AI saved " + generated_path.get_file()
	else:
		chart_tool_message = "AI chart saved"
	update_all_labels()
	queue_redraw()

func get_generated_chart_path_from_output(output_text: String) -> String:
	for line in output_text.split("\n"):
		var cleaned := str(line).strip_edges()
		if cleaned.begins_with("chart:"):
			return cleaned.substr(6).strip_edges()
	return ""

func start_chart_recording() -> void:
	var audio_info := get_selected_user_audio()
	if audio_info.is_empty():
		chart_tool_message = "No audio selected"
		update_all_labels()
		return

	var audio_path := str(audio_info.get("path", ""))
	var stream := load_audio_stream(audio_path)
	if stream == null:
		chart_tool_message = "Unsupported audio"
		update_all_labels()
		return

	chart_tool_recording_audio = audio_info.duplicate(true)
	chart_tool_recorded_notes.clear()
	chart_tool_recording_started = false
	chart_tool_calibrating = true
	chart_tool_calibration_samples.clear()
	chart_tool_calibration_lanes.clear()
	chart_tool_latency_correction_sec = CHART_TOOL_INPUT_LATENCY_SEC
	chart_tool_last_save_path = ""
	apply_lane_count(selected_key_mode)
	update_scroll_speed()
	chart_tool_calibration_start_time = Time.get_ticks_msec() / 1000.0
	chart_tool_calibration_target_time = chart_tool_calibration_start_time + get_spawn_window()
	clear_notes()
	clear_replay_overlay()
	reset_lane_pressed()
	mouse_lane_pressed = -1
	song_player.stream = stream
	song_player.stop()
	song_player.stream_paused = false
	state = GameState.CHART_RECORDING
	started = true
	audio_started = false
	finished = false
	judge_label.text = ""
	timing_label.text = "SYNC CUE"
	show_judge("SYNC", Color(0.98, 0.78, 0.24), 0.6)
	update_all_labels()
	queue_redraw()

func record_chart_tool_note(lane: int) -> void:
	if state != GameState.CHART_RECORDING or not chart_tool_recording_started or chart_tool_calibrating:
		return
	if lane < 0 or lane >= current_lane_count:
		return
	var time := maxf(0.0, song_player.get_playback_position())
	chart_tool_recorded_notes.append({
		"time": snappedf(time, 0.001),
		"lane": lane,
	})
	show_judge("%d" % chart_tool_recorded_notes.size(), get_lane_color(lane), 0.18)
	update_all_labels()

func update_chart_recording() -> void:
	if chart_tool_calibrating:
		update_hud()
		var now := Time.get_ticks_msec() / 1000.0
		var target_time := chart_tool_calibration_target_time
		if now >= target_time + CHART_TOOL_CALIBRATION_POST_SEC:
			begin_chart_recording_audio()
		return

	if not chart_tool_recording_started:
		return
	update_hud()
	if song_player.stream != null and not song_player.playing:
		finish_chart_recording(true)

func record_chart_tool_calibration_hit(lane: int) -> void:
	if not chart_tool_calibrating or chart_tool_calibration_lanes.has(lane):
		return
	var now := Time.get_ticks_msec() / 1000.0
	var target_time := chart_tool_calibration_target_time
	var delta := now - target_time
	if absf(delta) > CHART_TOOL_CALIBRATION_WINDOW_SEC:
		return
	chart_tool_calibration_lanes[lane] = true
	chart_tool_calibration_samples.append(delta)
	show_judge("SYNC %s" % format_signed_ms(delta * 1000.0), get_lane_color(lane), 0.28)
	update_hud()

func begin_chart_recording_audio() -> void:
	if not chart_tool_calibrating:
		return
	chart_tool_calibrating = false
	chart_tool_recording_started = true
	audio_started = true
	if chart_tool_calibration_samples.is_empty():
		chart_tool_latency_correction_sec = CHART_TOOL_INPUT_LATENCY_SEC
	else:
		chart_tool_calibration_samples.sort()
		var middle := int(chart_tool_calibration_samples.size() / 2)
		chart_tool_latency_correction_sec = clampf(float(chart_tool_calibration_samples[middle]), -0.15, 0.15)
	song_player.stop()
	song_player.stream_paused = false
	song_player.play()
	show_judge("REC", Color(0.98, 0.78, 0.24), 0.6)
	update_hud()

func finish_chart_recording(save_chart := true) -> void:
	if state != GameState.CHART_RECORDING:
		return
	var saved_path := ""
	var canceled_empty := save_chart and chart_tool_recorded_notes.is_empty()
	if save_chart and not canceled_empty:
		saved_path = save_recorded_chart()
	song_player.stop()
	song_player.stream_paused = false
	chart_tool_recording_started = false
	chart_tool_calibrating = false
	reset_lane_pressed()
	mouse_lane_pressed = -1
	state = GameState.CHART_TOOL
	refresh_user_audio_files()
	load_song_list()
	if saved_path != "":
		chart_tool_last_save_path = saved_path
		chart_tool_message = "Testing saved " + saved_path.get_file()
	elif canceled_empty:
		chart_tool_message = "Canceled (no notes)"
	else:
		chart_tool_message = "No chart saved"
	update_all_labels()
	queue_redraw()

func correct_recorded_chart_notes(raw_notes: Array) -> Dictionary:
	var input_latency_sec := chart_tool_latency_correction_sec
	var sorted_notes := []
	for raw_note in raw_notes:
		if typeof(raw_note) != TYPE_DICTIONARY:
			continue
		var lane := int(raw_note.get("lane", -1))
		if lane < 0 or lane >= selected_key_mode:
			continue
		sorted_notes.append({
			"time": float(raw_note.get("time", 0.0)),
			"lane": lane,
		})

	sorted_notes.sort_custom(func(a, b):
		if float(a.get("time", 0.0)) == float(b.get("time", 0.0)):
			return int(a.get("lane", 0)) < int(b.get("lane", 0))
		return float(a.get("time", 0.0)) < float(b.get("time", 0.0))
	)

	var correction_meta := {
		"method": "latency_shift_and_chord_snap_v1",
		"input_latency_ms": int(round(input_latency_sec * 1000.0)),
		"chord_window_ms": int(round(CHART_TOOL_CHORD_WINDOW_SEC * 1000.0)),
		"calibration_samples": chart_tool_calibration_samples.size(),
		"raw_notes": sorted_notes.size(),
		"corrected_notes": 0,
		"chord_groups": 0,
	}
	var corrected_notes := []
	var cluster := []
	var cluster_lanes := {}
	var cluster_start_time := 0.0

	for note_data in sorted_notes:
		var note_time := float(note_data.get("time", 0.0))
		var lane := int(note_data.get("lane", -1))
		if cluster.is_empty():
			cluster = [note_data]
			cluster_lanes = {lane: true}
			cluster_start_time = note_time
			continue

		if note_time - cluster_start_time <= CHART_TOOL_CHORD_WINDOW_SEC and not cluster_lanes.has(lane):
			cluster.append(note_data)
			cluster_lanes[lane] = true
		else:
			append_corrected_note_cluster(cluster, corrected_notes, correction_meta, input_latency_sec)
			cluster = [note_data]
			cluster_lanes = {lane: true}
			cluster_start_time = note_time

	append_corrected_note_cluster(cluster, corrected_notes, correction_meta, input_latency_sec)
	corrected_notes.sort_custom(func(a, b):
		if float(a.get("time", 0.0)) == float(b.get("time", 0.0)):
			return int(a.get("lane", 0)) < int(b.get("lane", 0))
		return float(a.get("time", 0.0)) < float(b.get("time", 0.0))
	)
	correction_meta["corrected_notes"] = corrected_notes.size()
	return {
		"notes": corrected_notes,
		"meta": correction_meta,
	}

func append_corrected_note_cluster(cluster: Array, output: Array, correction_meta: Dictionary, input_latency_sec: float) -> void:
	if cluster.is_empty():
		return

	var raw_sum := 0.0
	for note_data in cluster:
		raw_sum += float(note_data.get("time", 0.0))
	var target_time := maxf(0.0, raw_sum / float(cluster.size()) - input_latency_sec)
	if cluster.size() > 1:
		correction_meta["chord_groups"] = int(correction_meta.get("chord_groups", 0)) + 1

	cluster.sort_custom(func(a, b): return int(a.get("lane", 0)) < int(b.get("lane", 0)))
	for note_data in cluster:
		var raw_time := float(note_data.get("time", 0.0))
		var corrected_note := {
			"time": snappedf(target_time, 0.001),
			"lane": int(note_data.get("lane", 0)),
		}
		if absf(raw_time - target_time) >= 0.001:
			corrected_note["raw_time"] = snappedf(raw_time, 0.001)
		output.append(corrected_note)

func save_recorded_chart() -> String:
	if chart_tool_recording_audio.is_empty():
		return ""

	var correction := correct_recorded_chart_notes(chart_tool_recorded_notes)
	var corrected_notes: Array = correction["notes"]
	var correction_meta: Dictionary = correction["meta"]

	var audio_path := str(chart_tool_recording_audio.get("path", ""))
	var title := str(chart_tool_recording_audio.get("title", format_audio_title_from_path(audio_path)))
	var slug := make_filename_slug(title)
	var timestamp := Time.get_datetime_string_from_system(false, true).replace(":", "").replace("-", "").replace("T", "_")
	var filename := "%s_%dk_testing_%02d_%s.json" % [slug, selected_key_mode, chart_tool_level, timestamp]
	var save_path := USER_TEST_CHART_DIRECTORY + "/" + filename
	var duration := get_audio_duration(audio_path)
	if duration <= 0.0:
		duration = maxf(0.0, song_player.get_playback_position())

	var data := {
		"meta": {
			"title": title,
			"artist": "User",
			"bpm": 0,
			"difficulty": "%dK User %d" % [selected_key_mode, chart_tool_level],
			"lane_count": selected_key_mode,
			"duration": snappedf(duration, 0.001),
			"audio": audio_path,
			"source": "PulseForge Chart Tool",
			"validation_status": "testing",
			"assist_correction": correction_meta,
		},
		"notes": corrected_notes,
	}

	var file := FileAccess.open(save_path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(data, "  "))
	return save_path

func make_filename_slug(text: String) -> String:
	var slug := ""
	var lower := text.to_lower()
	for i in range(lower.length()):
		var ch := lower.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			slug += ch
		elif slug.length() > 0 and not slug.ends_with("_"):
			slug += "_"
	slug = slug.trim_suffix("_")
	if slug == "":
		return "user_song"
	return slug

func show_random_select() -> void:
	state = GameState.RANDOM_SELECT
	selected_random_option_index = clampi(selected_random_option_index, 0, 2)
	select_replay_focus = -1
	update_all_labels()
	queue_redraw()

func start_current_song() -> void:
	var selected := {}
	if state == GameState.PLAYING or state == GameState.RESULT:
		selected = current_chart_info
	elif state == GameState.RANDOM_SELECT:
		start_random_song()
		return
	elif not difficulty_list.is_empty():
		selected = difficulty_list[selected_difficulty_index]
	elif not song_list.is_empty():
		var selected_song: Dictionary = song_list[selected_song_index]
		var charts: Array = selected_song.get("charts", [])
		if not charts.is_empty():
			selected = charts[0]

	if selected.is_empty():
		return

	start_song_run(selected, false, {})

func start_song_run(selected: Dictionary, as_replay_view: bool, replay_record: Dictionary) -> void:
	if not validation_mode:
		validation_result_message = ""
	if not load_chart(str(selected.get("path", chart_path))):
		show_song_select()
		return

	current_chart_info = selected
	clear_result_fanfare()
	clear_notes()
	reset_lane_pressed()
	next_note_index = 0
	score = 0
	score_units = 0
	combo = 0
	max_combo = 0
	judged_count = 0
	fast_count = 0
	slow_count = 0
	reset_judgement_counts()
	timing_offsets_ms.clear()
	current_replay_events.clear()
	reset_replay_press_event_indices()
	visible_replay_segments.clear()
	active_replay_record.clear()
	active_replay_label = ""
	replay_view_mode = as_replay_view
	if replay_view_mode:
		active_replay_record = replay_record.duplicate(true)
		active_replay_label = str(replay_record.get("label", "REPLAY"))
		score = int(replay_record.get("score", 0))
		max_combo = int(replay_record.get("max_combo", 0))
		fast_count = int(replay_record.get("fast_count", 0))
		slow_count = int(replay_record.get("slow_count", 0))
		var replay_timings = replay_record.get("timing_offsets_ms", [])
		if typeof(replay_timings) == TYPE_ARRAY:
			timing_offsets_ms = replay_timings.duplicate()
		apply_judgement_counts_from_record(replay_record)
		visible_replay_segments = build_replay_segments(replay_record.get("input_events", []))
	last_adjusted_chart_time = 0.0
	audio_end_wall_time = -1.0
	audio_end_chart_time = 0.0
	paused_chart_time = 0.0
	paused_audio_time = 0.0
	pause_resume_pending = false
	started = false
	audio_started = false
	finished = false
	chart_clock_start_time = 0.0
	paused_countdown_remaining = 0.0
	paused_preroll_remaining = 0.0
	start_countdown_end_time = Time.get_ticks_msec() / 1000.0 + START_COUNTDOWN_SEC
	state = GameState.PLAYING

	song_player.stop()
	song_player.stream_paused = false
	timing_label.text = "REPLAY" if replay_view_mode else "GET READY"
	show_judge("%d" % int(ceil(START_COUNTDOWN_SEC)), Color(0.98, 0.78, 0.24), 0.7)
	update_replay_ghost_layer(0.0)
	update_all_labels()

func update_start_countdown(now: float) -> void:
	var remaining := maxf(0.0, start_countdown_end_time - now)
	if remaining <= 0.0:
		if pause_resume_pending:
			begin_pause_resume_preroll()
		else:
			begin_note_preroll()
		return

	var count := int(ceil(remaining))
	judge_label.text = "%d" % count
	judge_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
	judge_text_until = now + 0.25
	timing_label.text = "GET READY"
	timing_label.add_theme_color_override("font_color", Color(0.90, 0.93, 0.97))
	timing_text_until = now + 0.25
	state_label.text = "STARTING %.1f" % remaining

func begin_note_preroll() -> void:
	started = true
	audio_started = false
	finished = false
	pause_resume_pending = false
	audio_end_wall_time = -1.0
	audio_end_chart_time = 0.0
	paused_countdown_remaining = 0.0
	paused_preroll_remaining = 0.0
	var preroll_duration := NOTE_PREROLL_SEC
	chart_clock_start_time = Time.get_ticks_msec() / 1000.0 + preroll_duration
	last_adjusted_chart_time = -preroll_duration + offset_sec
	reset_lane_pressed()
	song_player.stop()
	song_player.stream_paused = false
	timing_label.text = ""
	show_judge("GO", Color(0.18, 0.86, 0.58), 0.7)
	update_all_labels()

func begin_audio_playback() -> void:
	audio_started = true
	audio_end_wall_time = -1.0
	audio_end_chart_time = 0.0
	song_player.stop()
	song_player.stream_paused = false
	song_player.play(maxf(0.0, -chart_audio_offset_sec))

func clear_notes() -> void:
	for note in active_notes:
		if is_instance_valid(note):
			note.queue_free()
	active_notes.clear()
	clear_timing_direction_popups()

func clear_replay_overlay() -> void:
	visible_replay_segments.clear()
	if replay_ghosts_layer != null and replay_ghosts_layer.has_method("clear"):
		replay_ghosts_layer.call("clear")

func reset_replay_press_event_indices() -> void:
	for i in range(replay_press_event_indices.size()):
		replay_press_event_indices[i] = -1

func record_replay_input(lane: int, pressed: bool) -> void:
	var event := {
		"time": get_adjusted_chart_time(),
		"lane": lane,
		"pressed": pressed,
	}
	if pressed:
		event["marker_kind"] = "tap"
	current_replay_events.append(event)
	if lane >= 0 and lane < replay_press_event_indices.size():
		replay_press_event_indices[lane] = current_replay_events.size() - 1 if pressed else -1

func set_latest_replay_press_marker(lane: int, marker_kind: String) -> void:
	if replay_view_mode or lane < 0 or lane >= replay_press_event_indices.size():
		return
	var event_index := int(replay_press_event_indices[lane])
	if event_index < 0 or event_index >= current_replay_events.size():
		return
	var event: Dictionary = current_replay_events[event_index]
	event["marker_kind"] = marker_kind
	current_replay_events[event_index] = event

func build_replay_segments(raw_events) -> Array:
	var segments := []
	if typeof(raw_events) != TYPE_ARRAY:
		return segments

	var open_presses := {}
	for raw_event in raw_events:
		if typeof(raw_event) != TYPE_DICTIONARY:
			continue
		var lane := int(raw_event.get("lane", -1))
		if lane < 0 or lane >= MAX_LANE_COUNT:
			continue
		var event_time := float(raw_event.get("time", 0.0))
		var pressed := bool(raw_event.get("pressed", true))
		var marker_kind := str(raw_event.get("marker_kind", ""))
		if pressed:
			if open_presses.has(lane):
				var old_press: Dictionary = open_presses[lane]
				var old_start := float(old_press.get("time", 0.0))
				segments.append({
					"time": old_start,
					"end_time": old_start,
					"lane": lane,
					"is_hold": false,
					"marker_kind": str(old_press.get("marker_kind", "")),
				})
			open_presses[lane] = {
				"time": event_time,
				"marker_kind": marker_kind,
			}
		elif open_presses.has(lane):
			var open_press: Dictionary = open_presses[lane]
			var start_time := float(open_press.get("time", 0.0))
			open_presses.erase(lane)
			var end_time := maxf(start_time, event_time)
			segments.append({
				"time": start_time,
				"end_time": end_time,
				"lane": lane,
				"is_hold": end_time - start_time > HOLD_MIN_DURATION,
				"marker_kind": str(open_press.get("marker_kind", "")),
			})

	for lane_key in open_presses.keys():
		var open_press: Dictionary = open_presses[lane_key]
		var start_time := float(open_press.get("time", 0.0))
		segments.append({
			"time": start_time,
			"end_time": start_time,
			"lane": int(lane_key),
			"is_hold": false,
			"marker_kind": str(open_press.get("marker_kind", "")),
		})

	segments.sort_custom(func(a, b): return float(a.get("time", 0.0)) < float(b.get("time", 0.0)))
	assign_replay_segment_markers(segments)
	return segments

func assign_replay_segment_markers(segments: Array) -> void:
	var lane_notes := build_current_chart_lane_notes()
	var consumed_note_indices := {}
	for i in range(segments.size()):
		if typeof(segments[i]) != TYPE_DICTIONARY:
			continue
		var segment: Dictionary = segments[i]
		if str(segment.get("marker_kind", "")) != "":
			continue
		var lane := int(segment.get("lane", -1))
		var event_time := float(segment.get("time", 0.0))
		segment["marker_kind"] = classify_replay_marker_against_lane_notes(lane, event_time, lane_notes, consumed_note_indices)
		segments[i] = segment

func build_current_chart_lane_notes() -> Dictionary:
	var lane_notes := {}
	for note_data in chart:
		if typeof(note_data) != TYPE_DICTIONARY:
			continue
		var lane := int(note_data.get("lane", -1))
		if lane < 0 or lane >= MAX_LANE_COUNT:
			continue
		if not lane_notes.has(lane):
			lane_notes[lane] = []
		var notes: Array = lane_notes[lane]
		notes.append({"time": float(note_data.get("time", 0.0))})
	return lane_notes

func classify_replay_marker_against_lane_notes(lane: int, event_time: float, lane_notes: Dictionary, consumed_note_indices: Dictionary) -> String:
	var best_index := -1
	var best_delta := INF
	var best_signed_delta := 0.0
	var notes: Array = lane_notes.get(lane, [])
	var consumed: Dictionary = consumed_note_indices.get(lane, {})

	for i in range(notes.size()):
		if consumed.has(i):
			continue
		var note_data: Dictionary = notes[i]
		var note_time := float(note_data.get("time", 0.0))
		var signed_delta := event_time - note_time
		var delta := absf(signed_delta)
		if delta < best_delta:
			best_delta = delta
			best_signed_delta = signed_delta
			best_index = i

	if best_index == -1 or best_delta > MISS_WINDOW:
		return "tap"

	consumed[best_index] = true
	consumed_note_indices[lane] = consumed
	return get_replay_marker_kind_for_delta(best_signed_delta)

func get_chart_replay_key() -> String:
	return str(current_chart_info.get("path", chart_path))

func build_current_replay_record() -> Dictionary:
	return {
		"version": 1,
		"chart_path": get_chart_replay_key(),
		"title": str(chart_meta.get("title", "Untitled")),
		"difficulty": str(chart_meta.get("difficulty", "")),
		"lane_count": current_lane_count,
		"score": score,
		"max_combo": max_combo,
		"total_notes": total_notes,
		"judgements": judgement_counts.duplicate(),
		"fast_count": fast_count,
		"slow_count": slow_count,
		"timing_offsets_ms": timing_offsets_ms.duplicate(),
		"input_events": current_replay_events.duplicate(true),
		"speed_scale": speed_scale,
		"offset_ms": get_offset_ms(),
		"played_at": int(Time.get_unix_time_from_system()),
	}

func is_better_replay_record(candidate: Dictionary, current_best: Dictionary) -> bool:
	if current_best.is_empty():
		return true
	var candidate_score := int(candidate.get("score", 0))
	var best_score := int(current_best.get("score", 0))
	if candidate_score != best_score:
		return candidate_score > best_score
	return int(candidate.get("max_combo", 0)) > int(current_best.get("max_combo", 0))

func save_current_replay_record() -> void:
	if replay_view_mode:
		return

	var chart_key := get_chart_replay_key()
	var record := build_current_replay_record()
	var entry: Dictionary = replay_records.get(chart_key, {})
	var recent: Array = entry.get("recent", [])
	recent.insert(0, record)
	while recent.size() > REPLAY_RECENT_LIMIT:
		recent.pop_back()

	var best: Dictionary = entry.get("best", {})
	if is_better_replay_record(record, best):
		best = record

	entry["best"] = best
	entry["recent"] = recent
	replay_records[chart_key] = entry
	save_replay_records()

func refresh_result_replay_choices() -> void:
	result_replay_choices.clear()
	var entry: Dictionary = replay_records.get(get_chart_replay_key(), {})
	var recent: Array = entry.get("recent", [])
	for i in range(recent.size()):
		if typeof(recent[i]) != TYPE_DICTIONARY:
			continue
		var label := "LAST" if i == 0 else "PREV"
		var record: Dictionary = recent[i].duplicate(true)
		record["label"] = label
		result_replay_choices.append({
			"label": label,
			"record": record,
		})

	if entry.has("best") and typeof(entry["best"]) == TYPE_DICTIONARY:
		var best_source: Dictionary = entry["best"]
		if not best_source.is_empty():
			var best_record: Dictionary = best_source.duplicate(true)
			best_record["label"] = "BEST"
			result_replay_choices.append({
				"label": "BEST",
				"record": best_record,
			})

	if result_replay_choices.is_empty():
		result_replay_choices.append({
			"label": "NONE",
			"record": {},
		})
	result_replay_choice_index = clampi(result_replay_choice_index, 0, result_replay_choices.size() - 1)

func get_selected_replay_choice() -> Dictionary:
	if result_replay_choices.is_empty():
		refresh_result_replay_choices()
	return result_replay_choices[clampi(result_replay_choice_index, 0, result_replay_choices.size() - 1)]

func get_selected_replay_label() -> String:
	var choice := get_selected_replay_choice()
	var record: Dictionary = choice.get("record", {})
	var label := str(choice.get("label", "NONE"))
	if record.is_empty():
		return label
	return "%s  %07d" % [label, int(record.get("score", 0))]

func change_result_replay_choice(delta: int) -> void:
	refresh_result_replay_choices()
	result_replay_choice_index = wrap_index(result_replay_choice_index + delta, result_replay_choices.size())
	update_result_labels()
	queue_redraw()

func start_selected_replay_view() -> void:
	refresh_result_replay_choices()
	var choice := get_selected_replay_choice()
	var record: Dictionary = choice.get("record", {})
	if record.is_empty():
		return
	var selected := current_chart_info.duplicate()
	selected["path"] = str(record.get("chart_path", get_chart_replay_key()))
	start_song_run(selected, true, record)

func get_chart_info_by_path(path: String) -> Dictionary:
	for info in chart_list:
		if str(info.get("path", "")) == path:
			return info.duplicate()
	return {"path": path}

func get_chart_replay_entry(path: String) -> Dictionary:
	var entry: Dictionary = replay_records.get(path, {})
	return entry

func get_first_recent_record_for_chart(path: String) -> Dictionary:
	var entry := get_chart_replay_entry(path)
	var recent: Array = entry.get("recent", [])
	for record in recent:
		if typeof(record) == TYPE_DICTIONARY:
			return record
	return {}

func get_best_record_for_chart(path: String) -> Dictionary:
	var entry := get_chart_replay_entry(path)
	if entry.has("best") and typeof(entry["best"]) == TYPE_DICTIONARY:
		return entry["best"]
	return {}

func get_latest_record_for_song(song: Dictionary) -> Dictionary:
	var latest_record := {}
	var latest_time := -1
	for chart_info in song.get("charts", []):
		if typeof(chart_info) != TYPE_DICTIONARY:
			continue
		var path := str(chart_info.get("path", ""))
		var entry := get_chart_replay_entry(path)
		var recent: Array = entry.get("recent", [])
		for record in recent:
			if typeof(record) != TYPE_DICTIONARY:
				continue
			var played_at := int(record.get("played_at", 0))
			if latest_record.is_empty() or played_at > latest_time:
				latest_record = record
				latest_time = played_at
	return latest_record

func get_best_record_context_for_song(song: Dictionary) -> Dictionary:
	var best_record := {}
	var best_chart := {}
	var best_level := -1
	for chart_info in song.get("charts", []):
		if typeof(chart_info) != TYPE_DICTIONARY:
			continue
		var record := get_best_record_for_chart(str(chart_info.get("path", "")))
		if typeof(record) != TYPE_DICTIONARY or record.is_empty():
			continue
		var chart_level := get_difficulty_level_value(chart_info)
		if best_record.is_empty() or chart_level > best_level or (chart_level == best_level and is_better_replay_record(record, best_record)):
			best_record = record
			best_chart = chart_info
			best_level = chart_level
	return {
		"record": best_record,
		"chart": best_chart,
	}

func get_best_record_for_song(song: Dictionary) -> Dictionary:
	var context := get_best_record_context_for_song(song)
	return context.get("record", {})

func get_song_max_level_value(song: Dictionary) -> int:
	var max_level := -1
	for chart_info in song.get("charts", []):
		if typeof(chart_info) != TYPE_DICTIONARY:
			continue
		max_level = maxi(max_level, get_difficulty_level_value(chart_info))
	return max_level

func format_max_level_text(song: Dictionary) -> String:
	var charts: Array = song.get("charts", [])
	if charts.is_empty():
		return "CHARTS 0"
	var max_level := get_song_max_level_value(song)
	if max_level < 0:
		return "MAX LEVEL --"
	return "MAX LEVEL %d" % max_level

func get_selected_detail_chart() -> Dictionary:
	if state == GameState.DIFFICULTY_SELECT and not difficulty_list.is_empty():
		return difficulty_list[selected_difficulty_index]
	if not song_list.is_empty():
		var song: Dictionary = song_list[selected_song_index]
		var charts: Array = song.get("charts", [])
		if not charts.is_empty():
			return charts[0]
	return {}

func is_random_selector_selected() -> bool:
	if state != GameState.SONG_SELECT or song_list.is_empty():
		return false
	var selected_song: Dictionary = song_list[selected_song_index]
	return bool(selected_song.get("is_random_selector", false))

func get_current_select_replay_choices() -> Array:
	var last_record := {}
	var best_record := {}
	if state == GameState.DIFFICULTY_SELECT:
		var chart_info := get_selected_detail_chart()
		var path := str(chart_info.get("path", ""))
		last_record = get_first_recent_record_for_chart(path)
		best_record = get_best_record_for_chart(path)
	elif state == GameState.RANDOM_SELECT:
		return []
	elif not song_list.is_empty():
		var song: Dictionary = song_list[selected_song_index]
		if bool(song.get("is_random_selector", false)):
			return []
		last_record = get_latest_record_for_song(song)
		best_record = get_best_record_for_song(song)

	return [
		{"label": "LAST", "record": last_record},
		{"label": "BEST", "record": best_record},
	]

func start_select_replay_view(index: int) -> void:
	var choices := get_current_select_replay_choices()
	if index < 0 or index >= choices.size():
		return
	var choice: Dictionary = choices[index]
	var record: Dictionary = choice.get("record", {})
	if record.is_empty():
		return
	var selected := get_chart_info_by_path(str(record.get("chart_path", "")))
	var replay_record := record.duplicate(true)
	replay_record["label"] = str(choice.get("label", "REPLAY"))
	start_song_run(selected, true, replay_record)

func get_difficulty_level_value(info: Dictionary) -> int:
	var difficulty := str(info.get("difficulty", ""))
	for i in range(difficulty.split(" ").size() - 1, -1, -1):
		var token := difficulty.split(" ")[i]
		if token.is_valid_int():
			return token.to_int()
	return -1

func get_difficulty_level_text(info: Dictionary) -> String:
	var level := get_difficulty_level_value(info)
	if level >= 0:
		return "LEVEL %d" % level
	return "LEVEL --"

func get_difficulty_subtitle(info: Dictionary) -> String:
	var parts := str(info.get("difficulty", "TEST")).split(" ")
	var cleaned := []
	for i in range(parts.size()):
		var token := str(parts[i])
		if i == 0 and token.ends_with("K"):
			continue
		if i == parts.size() - 1 and token.is_valid_int():
			continue
		cleaned.append(token)
	if cleaned.is_empty():
		return "TEST"
	var result := ""
	for token in cleaned:
		if result != "":
			result += " "
		result += str(token)
	return result

func get_score_grade(score_value: int) -> String:
	if score_value >= GRADE_SSS_SCORE:
		return "SSS"
	if score_value >= GRADE_SS_SCORE:
		return "SS"
	if score_value >= GRADE_S_SCORE:
		return "S"
	if score_value >= GRADE_A_SCORE:
		return "A"
	if score_value >= GRADE_B_SCORE:
		return "B"
	return "C"

func get_score_grade_color(score_value: int) -> Color:
	match get_score_grade(score_value):
		"SSS":
			return Color(0.76, 0.42, 1.00)
		"SS":
			return Color(1.00, 0.78, 0.22)
		"S":
			return Color(0.82, 0.86, 0.92)
		"A", "B":
			return Color(0.78, 0.48, 0.24)
		_:
			return Color(0.66, 0.72, 0.80)

func format_replay_score(record: Dictionary) -> String:
	if record.is_empty():
		return "-------"
	var replay_score := int(record.get("score", 0))
	return "%07d" % replay_score

func get_replay_judgement_counts(record: Dictionary) -> Dictionary:
	var counts := {
		"PERFECT": 0,
		"GREAT": 0,
		"GOOD": 0,
		"BAD": 0,
		"MISS": 0,
	}
	if record.is_empty():
		return counts
	var raw_counts = record.get("judgements", {})
	if typeof(raw_counts) != TYPE_DICTIONARY:
		return counts
	for key in counts.keys():
		counts[key] = int(raw_counts.get(key, 0))
	return counts

func format_replay_judgement_summary(record: Dictionary) -> String:
	if record.is_empty():
		return "PERFECT --   GREAT --\nGOOD --   BAD --   MISS --"
	var counts := get_replay_judgement_counts(record)
	return "PERFECT %d   GREAT %d\nGOOD %d   BAD %d   MISS %d" % [
		int(counts.get("PERFECT", 0)),
		int(counts.get("GREAT", 0)),
		int(counts.get("GOOD", 0)),
		int(counts.get("BAD", 0)),
		int(counts.get("MISS", 0)),
	]

func update_select_record_summary(record: Dictionary, meta_text: String) -> void:
	select_record_label.text = "BEST RECORD  " + format_replay_score(record)
	select_judgement_label.text = format_replay_judgement_summary(record)
	select_meta_label.text = meta_text
	select_record_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_judgement_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_meta_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
	if record.is_empty():
		select_grade_label.text = ""
		return
	var replay_score := int(record.get("score", 0))
	select_grade_label.text = get_score_grade(replay_score)
	select_grade_label.add_theme_color_override("font_color", get_score_grade_color(replay_score))

func clear_select_record_summary() -> void:
	select_record_label.text = ""
	select_grade_label.text = ""
	select_judgement_label.text = ""
	select_meta_label.text = ""

func format_replay_record_line(label: String, record: Dictionary) -> String:
	if record.is_empty():
		return "%s  -------" % label
	var replay_score := int(record.get("score", 0))
	return "%s  %s %s  %s" % [
		label,
		format_replay_score(record),
		get_score_grade(replay_score),
		str(record.get("difficulty", "")),
	]

func open_selected_song() -> void:
	if song_list.is_empty():
		return

	var selected_song: Dictionary = song_list[selected_song_index]
	if bool(selected_song.get("is_random_selector", false)):
		start_random_song()
		return

	refresh_difficulty_list()
	show_difficulty_select()

func change_selected_song(delta: int) -> void:
	if song_list.is_empty():
		return
	select_replay_focus = -1
	selected_song_index = wrap_index(selected_song_index + delta, song_list.size())
	selected_difficulty_index = 0
	refresh_difficulty_list()
	update_song_select_labels()
	queue_redraw()

func change_selected_difficulty(delta: int) -> void:
	if difficulty_list.is_empty():
		return
	select_replay_focus = -1
	selected_difficulty_index = wrap_index(selected_difficulty_index + delta, difficulty_list.size())
	update_song_select_labels()
	queue_redraw()

func change_key_mode_tab(delta: int) -> void:
	var current_index := KEY_MODE_TABS.find(selected_key_mode)
	if current_index == -1:
		current_index = 0
	current_index = wrap_index(current_index + delta, KEY_MODE_TABS.size())
	set_selected_key_mode(int(KEY_MODE_TABS[current_index]))

func set_selected_key_mode(mode: int) -> void:
	selected_key_mode = int(mode)
	selected_song_index = 0
	selected_difficulty_index = 0
	select_replay_focus = -1
	build_song_groups()
	refresh_difficulty_list()
	if state == GameState.DIFFICULTY_SELECT:
		state = GameState.SONG_SELECT
	update_all_labels()
	queue_redraw()

func adjust_selected_setting(delta: int) -> void:
	if settings_page == SETTINGS_PAGE_KEYMAP:
		if settings_index == 0:
			change_settings_key_mode(delta)
		return
	if settings_page == SETTINGS_PAGE_RESET_CONFIRM:
		return

	if settings_index == SETTINGS_INDEX_NOTE_SPEED:
		adjust_speed(delta)
	elif settings_index == SETTINGS_INDEX_NOTE_OFFSET:
		adjust_offset_ms(delta * 5)
	elif settings_index == SETTINGS_INDEX_NOTE_SHAPE:
		adjust_note_shape(delta)
	elif settings_index == SETTINGS_INDEX_TIMING_HINT:
		adjust_timing_hint_range(delta)

func adjust_speed(delta: int) -> void:
	speed_index = clampi(speed_index + delta, 0, SPEED_VALUES.size() - 1)
	speed_scale = float(SPEED_VALUES[speed_index])
	save_settings()
	update_scroll_speed()
	for note in active_notes:
		if is_instance_valid(note):
			note.speed = note_speed
	update_all_labels()

	if state == GameState.PLAYING:
		show_judge("SPEED " + format_speed_scale(), Color(0.98, 0.78, 0.24), 0.45)

func adjust_note_shape(delta: int) -> void:
	note_shape_index = get_valid_note_shape_index(wrap_index(note_shape_index + delta, NOTE_SHAPES.size()))
	save_settings()
	apply_note_shape_to_active_notes()
	update_all_labels()

	if state == GameState.PLAYING:
		show_judge("NOTE " + get_note_shape_text(), Color(0.98, 0.78, 0.24), 0.45)

func get_valid_note_shape_index(value: int) -> int:
	return clampi(value, 0, NOTE_SHAPES.size() - 1)

func get_note_shape_text() -> String:
	return str(NOTE_SHAPES[get_valid_note_shape_index(note_shape_index)])

func apply_note_shape_to_active_notes() -> void:
	for note in active_notes:
		if is_instance_valid(note):
			note.note_shape = note_shape_index
			note.queue_redraw()

func adjust_timing_hint_range(delta: int) -> void:
	timing_hint_ms = get_valid_timing_hint_ms(timing_hint_ms + delta * TIMING_HINT_STEP_MS)
	save_settings()
	update_all_labels()

	if state == GameState.PLAYING:
		show_judge("FAST/SLOW " + get_timing_hint_value_text(), Color(0.98, 0.78, 0.24), 0.45)

func reset_all_settings_to_defaults() -> void:
	set_speed_to_closest(4.0)
	offset_sec = 0.0
	note_shape_index = NOTE_SHAPE_THICK_RECT
	timing_hint_ms = TIMING_HINT_DEFAULT_MS
	settings_key_mode = DEFAULT_LANE_COUNT
	remap_lane_index = -1
	reset_key_mappings()
	reset_random_ranges()
	save_settings()
	last_adjusted_chart_time = 0.0
	update_scroll_speed()
	for note in active_notes:
		if is_instance_valid(note):
			note.speed = note_speed
			note.note_shape = note_shape_index
			note.queue_redraw()
	update_all_labels()

	if state == GameState.PLAYING:
		show_judge("SETTINGS RESET", Color(0.98, 0.78, 0.24), 0.65)

func get_valid_timing_hint_ms(value: int) -> int:
	return clampi(value, TIMING_HINT_MIN_MS, TIMING_HINT_MAX_MS)

func get_timing_hint_window_sec() -> float:
	return float(get_valid_timing_hint_ms(timing_hint_ms)) / 1000.0

func get_timing_hint_value_text() -> String:
	var ms := get_valid_timing_hint_ms(timing_hint_ms)
	if ms == TIMING_HINT_DEFAULT_MS:
		return "%d ms DEFAULT" % ms
	return "%d ms" % ms

func format_speed_scale() -> String:
	var hundredths := int(round(speed_scale * 100.0))
	if hundredths % 100 == 0:
		return "%dx" % int(round(speed_scale))
	if hundredths % 50 == 0:
		return "%.1fx" % speed_scale
	return "%.2fx" % speed_scale

func get_offset_ms() -> int:
	return int(round(offset_sec * 1000.0))

func get_offset_value_text() -> String:
	var offset_ms := get_offset_ms()
	if offset_ms > 0:
		return "%+d ms EARLY" % offset_ms
	if offset_ms < 0:
		return "%+d ms LATE" % offset_ms
	return "+0 ms"

func get_precise_audio_time() -> float:
	var time := song_player.get_playback_position()
	time += AudioServer.get_time_since_last_mix()
	time -= AudioServer.get_output_latency()
	return max(0.0, time)

func get_raw_chart_time() -> float:
	return Time.get_ticks_msec() / 1000.0 - chart_clock_start_time

func get_chart_audio_start_time() -> float:
	return maxf(0.0, chart_audio_offset_sec)

func get_adjusted_chart_time() -> float:
	if not audio_started:
		var preroll_time := get_raw_chart_time() + offset_sec
		if preroll_time < last_adjusted_chart_time and last_adjusted_chart_time - preroll_time < 0.25:
			return last_adjusted_chart_time
		last_adjusted_chart_time = preroll_time
		return preroll_time

	if not song_player.playing:
		return last_adjusted_chart_time

	# Global offset adjusts judgement timing; chart audio offset moves the song relative to saved notes.
	var time := get_precise_audio_time()
	time += chart_audio_offset_sec
	time += offset_sec

	if time < last_adjusted_chart_time and last_adjusted_chart_time - time < 0.25:
		return last_adjusted_chart_time

	last_adjusted_chart_time = time
	return time

func is_audio_playback_finished() -> bool:
	return audio_started and song_player.stream != null and not song_player.playing and not song_player.stream_paused

func get_post_audio_chart_time(current_time: float) -> float:
	var now := Time.get_ticks_msec() / 1000.0
	if audio_end_wall_time < 0.0:
		audio_end_wall_time = now
		audio_end_chart_time = maxf(current_time, last_adjusted_chart_time)

	var continued_time := audio_end_chart_time + maxf(0.0, now - audio_end_wall_time)
	last_adjusted_chart_time = maxf(last_adjusted_chart_time, continued_time)
	return last_adjusted_chart_time

func should_finish_playback(chart_time: float, playback_ended: bool) -> bool:
	if replay_view_mode:
		return false
	if total_notes <= 0:
		return playback_ended
	if judged_count >= total_notes and chart_time > last_chart_time + 1.0:
		return true
	return playback_ended and judged_count >= total_notes

func spawn_due_notes(song_time: float) -> void:
	while next_note_index < chart.size():
		var note_data: Dictionary = chart[next_note_index]
		if float(note_data["time"]) - song_time > get_spawn_window():
			break

		spawn_note(note_data)
		next_note_index += 1

func spawn_note(note_data: Dictionary) -> void:
	var lane := int(note_data["lane"])
	var note = NOTE_SCENE.instantiate()
	notes_layer.add_child(note)
	note.setup(
		lane,
		float(note_data["time"]),
		float(note_data.get("end_time", note_data["time"])),
		lane_centers[lane],
		hit_y,
		note_speed,
		lane_width,
		get_lane_color(lane),
		note_shape_index
	)
	note.update_note(get_adjusted_chart_time())
	active_notes.append(note)

func update_replay_view_notes(song_time: float) -> void:
	for note in active_notes.duplicate():
		if not is_instance_valid(note):
			active_notes.erase(note)
			continue

		note.update_note(song_time)
		var note_end_time := float(note.end_time if note.is_hold else note.hit_time)
		if song_time - note_end_time > 0.55:
			active_notes.erase(note)
			note.queue_free()

func update_replay_ghost_layer(song_time: float) -> void:
	if replay_ghosts_layer == null or not replay_ghosts_layer.has_method("configure"):
		return
	if state != GameState.PLAYING or visible_replay_segments.is_empty():
		if replay_ghosts_layer.has_method("clear"):
			replay_ghosts_layer.call("clear")
		return
	replay_ghosts_layer.call(
		"configure",
		visible_replay_segments,
		lane_centers,
		lane_width,
		spawn_y,
		hit_y,
		note_speed,
		current_lane_count,
		song_time
	)

func update_active_notes(song_time: float) -> void:
	for note in active_notes.duplicate():
		if not is_instance_valid(note):
			active_notes.erase(note)
			continue

		note.update_note(song_time)
		if note.is_hold:
			if note.holding:
				if song_time >= note.end_time:
					if bool(lane_pressed[note.lane]):
						resolve_hold_end(note, "HOLD PERFECT", Color(0.32, 1.00, 0.76), 1000, false, 0.0, false)
					else:
						resolve_hold_end(note, "HOLD MISS", Color(0.72, 0.74, 0.82), 0, true, song_time - note.end_time, false)
			elif song_time - note.hit_time > MISS_WINDOW:
				resolve_note(note, "MISS", Color(0.72, 0.74, 0.82), 0, true, 2, song_time - note.hit_time, false)
		elif song_time - note.hit_time > MISS_WINDOW:
			resolve_note(note, "MISS", Color(0.72, 0.74, 0.82), 0, true, 1, song_time - note.hit_time, false)

func judge_lane(lane: int) -> void:
	var song_time := get_adjusted_chart_time()
	var best_note = null
	var best_delta: float = INF

	for note in active_notes:
		if not is_instance_valid(note) or note.judged or note.lane != lane:
			continue
		if note.is_hold and note.holding:
			continue

		var delta: float = absf(note.hit_time - song_time)
		if delta < best_delta:
			best_delta = delta
			best_note = note

	if best_note == null or best_delta > MISS_WINDOW:
		set_latest_replay_press_marker(lane, "tap")
		show_judge("TAP", Color(0.60, 0.68, 0.78), 0.22)
		return

	var signed_delta: float = song_time - best_note.hit_time
	set_latest_replay_press_marker(lane, get_replay_marker_kind_for_delta(signed_delta))
	if best_delta <= PERFECT_WINDOW:
		resolve_lane_note(best_note, "PERFECT", Color(0.32, 1.00, 0.76), 1000, false, signed_delta)
	elif best_delta <= GREAT_WINDOW:
		resolve_lane_note(best_note, "GREAT", Color(0.50, 0.78, 1.00), 700, false, signed_delta)
	elif best_delta <= GOOD_WINDOW:
		resolve_lane_note(best_note, "GOOD", Color(1.00, 0.82, 0.32), 400, false, signed_delta)
	else:
		resolve_lane_note(best_note, "BAD", Color(1.00, 0.44, 0.54), 100, true, signed_delta)

func release_lane(lane: int) -> void:
	var song_time := get_adjusted_chart_time()
	var hold_note = null

	for note in active_notes:
		if not is_instance_valid(note) or note.judged or note.lane != lane:
			continue
		if note.is_hold and note.holding:
			hold_note = note
			break

	if hold_note == null:
		return

	var signed_delta: float = song_time - hold_note.end_time
	if song_time < hold_note.end_time - MISS_WINDOW:
		resolve_hold_end(hold_note, "HOLD MISS", Color(0.72, 0.74, 0.82), 0, true, signed_delta, true)
	else:
		resolve_hold_end(hold_note, "HOLD PERFECT", Color(0.32, 1.00, 0.76), 1000, false, 0.0, false)

func resolve_lane_note(note, label: String, color: Color, points: int, breaks_combo: bool, signed_delta_sec: float) -> void:
	if label == "PERFECT":
		collect_validation_perfect_offset(signed_delta_sec)

	if note.is_hold and not breaks_combo:
		start_hold_note(note, label + " HOLD", color, points, signed_delta_sec)
	else:
		var judgement_count := 1
		if note.is_hold:
			judgement_count = 2
		resolve_note(note, label, color, points, breaks_combo, judgement_count, signed_delta_sec, true)

func start_hold_note(note, label: String, color: Color, points: int, signed_delta_sec: float) -> void:
	if not is_instance_valid(note) or note.judged or note.holding:
		return

	judged_count += 1
	apply_judgement_score(note.lane, color, points, false, 1)
	note.play_hold_start_effect(color)
	show_judge(label, color, 0.42)
	show_timing_feedback(signed_delta_sec, true)
	update_hud()

func resolve_hold_end(note, label: String, color: Color, points: int, breaks_combo: bool, signed_delta_sec: float, show_timing: bool) -> void:
	if not is_instance_valid(note) or note.judged:
		return

	active_notes.erase(note)
	judged_count += 1
	apply_judgement_score(note.lane, color, points, breaks_combo, 1)

	if breaks_combo:
		note.play_miss_effect()
	else:
		note.play_hold_end_effect(color)

	show_judge(label, color, 0.42)
	if show_timing:
		show_timing_feedback(signed_delta_sec, points > 0 or label == "HOLD MISS")
	update_hud()

func resolve_note(note, label: String, color: Color, points: int, breaks_combo: bool, judgement_count: int, signed_delta_sec: float, show_timing: bool) -> void:
	if not is_instance_valid(note) or note.judged:
		return

	active_notes.erase(note)
	judged_count += judgement_count
	apply_judgement_score(note.lane, color, points, breaks_combo, judgement_count)

	if breaks_combo:
		note.play_miss_effect()
	else:
		note.play_hit_effect(color)

	show_judge(label, color, 0.42)
	if show_timing:
		show_timing_feedback(signed_delta_sec, points > 0)
	update_hud()

func apply_judgement_score(lane: int, _color: Color, points: int, breaks_combo: bool, judgement_count: int) -> void:
	add_judgement_count(points, judgement_count)
	score_units += clampi(points, 0, MAX_JUDGEMENT_POINTS) * maxi(1, judgement_count)
	score = calculate_score()

	if breaks_combo:
		combo = 0
		if miss_player.stream != null:
			miss_player.play()
	else:
		combo += maxi(1, judgement_count)
		max_combo = max(max_combo, combo)

func calculate_score() -> int:
	var max_units := maxi(1, total_notes * MAX_JUDGEMENT_POINTS)
	var fixed_score := int(round(float(score_units) * float(MAX_SCORE) / float(max_units)))
	return clampi(fixed_score, 0, MAX_SCORE)

func show_timing_feedback(signed_delta_sec: float, count_timing: bool) -> void:
	var timing_ms := int(round(signed_delta_sec * 1000.0))
	if count_timing:
		timing_offsets_ms.append(timing_ms)
	if abs(timing_ms) <= 1:
		timing_label.text = "0 ms"
		timing_label.add_theme_color_override("font_color", Color(0.32, 1.00, 0.76))
	elif timing_ms < 0:
		timing_label.text = "%d ms" % abs(timing_ms)
		timing_label.add_theme_color_override("font_color", Color(1.00, 0.86, 0.18))
		if count_timing:
			fast_count += 1
	else:
		timing_label.text = "%d ms" % abs(timing_ms)
		timing_label.add_theme_color_override("font_color", Color(0.28, 0.52, 1.00))
		if count_timing:
			slow_count += 1
	show_timing_direction_feedback(signed_delta_sec)
	timing_text_until = Time.get_ticks_msec() / 1000.0 + 0.55

func show_timing_direction_feedback(signed_delta_sec: float) -> void:
	if absf(signed_delta_sec) <= get_timing_hint_window_sec():
		return
	var now := Time.get_ticks_msec() / 1000.0
	var is_fast := signed_delta_sec < 0.0
	var label := make_label(
		"FAST" if is_fast else "SLOW",
		21,
		Color(1.00, 0.86, 0.18) if is_fast else Color(0.28, 0.52, 1.00),
		HORIZONTAL_ALIGNMENT_LEFT if is_fast else HORIZONTAL_ALIGNMENT_RIGHT
	)
	label.z_index = 30
	label.size = Vector2(120.0, 30.0)
	timing_direction_popups.append({
		"label": label,
		"start": now,
		"side": -1 if is_fast else 1,
	})
	if timing_direction_popups.size() > 18:
		var oldest: Dictionary = timing_direction_popups.pop_front()
		var oldest_label = oldest.get("label")
		if is_instance_valid(oldest_label):
			oldest_label.queue_free()
	update_timing_direction_popups(now)

func update_timing_direction_popups(now: float) -> void:
	if timing_direction_popups.is_empty():
		return
	for i in range(timing_direction_popups.size() - 1, -1, -1):
		var popup: Dictionary = timing_direction_popups[i]
		var label = popup.get("label")
		if not is_instance_valid(label):
			timing_direction_popups.remove_at(i)
			continue
		var start := float(popup.get("start", now))
		var elapsed := now - start
		if elapsed >= TIMING_DIRECTION_DURATION:
			label.queue_free()
			timing_direction_popups.remove_at(i)
			continue
		var side := int(popup.get("side", -1))
		var fade := clampf(1.0 - elapsed / TIMING_DIRECTION_DURATION, 0.0, 1.0)
		var alpha := pow(fade, 0.7)
		var color := Color(1.00, 0.86, 0.18, alpha) if side < 0 else Color(0.28, 0.52, 1.00, alpha)
		label.add_theme_color_override("font_color", color)
		label.position = get_timing_direction_popup_position(side, elapsed)
	queue_redraw()

func get_timing_direction_popup_position(side: int, elapsed: float) -> Vector2:
	var y := spawn_y + 10.0 - elapsed * 10.0
	if side < 0:
		var lane_left := float(lane_centers[0]) - lane_width * 0.5 if not lane_centers.is_empty() else get_viewport_rect().size.x * 0.5 - 160.0
		return Vector2(lane_left, y)
	var lane_right := float(lane_centers[current_lane_count - 1]) + lane_width * 0.5 if lane_centers.size() >= current_lane_count else get_viewport_rect().size.x * 0.5 + 160.0
	return Vector2(lane_right - 120.0, y)

func clear_timing_direction_popups() -> void:
	for popup in timing_direction_popups:
		var label = popup.get("label")
		if is_instance_valid(label):
			label.queue_free()
	timing_direction_popups.clear()

func get_timing_stats() -> Dictionary:
	var count := timing_offsets_ms.size()
	var stats := {
		"count": count,
		"avg": 0.0,
		"stddev": 0.0,
		"mean_abs": 0.0,
		"min": 0.0,
		"max": 0.0,
	}
	if count == 0:
		return stats

	var sum := 0.0
	var abs_sum := 0.0
	var min_ms := float(timing_offsets_ms[0])
	var max_ms := min_ms
	for value in timing_offsets_ms:
		var ms := float(value)
		sum += ms
		abs_sum += absf(ms)
		min_ms = minf(min_ms, ms)
		max_ms = maxf(max_ms, ms)

	var avg := sum / float(count)
	var variance_sum := 0.0
	for value in timing_offsets_ms:
		var diff := float(value) - avg
		variance_sum += diff * diff

	stats["avg"] = avg
	stats["stddev"] = sqrt(variance_sum / float(count))
	stats["mean_abs"] = abs_sum / float(count)
	stats["min"] = min_ms
	stats["max"] = max_ms
	return stats

func format_signed_ms(value: float) -> String:
	if absf(value) < 0.05:
		return "+0.0 ms"
	return "%+.1f ms" % value

func format_duration(seconds: float) -> String:
	var total_seconds := maxi(0, int(round(seconds)))
	var minutes := total_seconds / 60
	var remaining := total_seconds % 60
	return "%d:%02d" % [minutes, remaining]

func get_result_margin(size: Vector2) -> float:
	return clampf(size.x * 0.06, 46.0, 84.0)

func get_result_stats_rect(size: Vector2) -> Rect2:
	var margin := get_result_margin(size)
	return Rect2(
		Vector2(margin, result_detail_label.position.y - 18.0),
		Vector2(size.x - margin * 2.0, result_stats_label.position.y - result_detail_label.position.y + 158.0)
	)

func get_result_plot_rect(size: Vector2) -> Rect2:
	var margin := get_result_margin(size)
	var stats_rect := get_result_stats_rect(size)
	var plot_y := stats_rect.end.y + 26.0
	var plot_height := maxf(170.0, size.y - plot_y - 54.0)
	return Rect2(Vector2(margin, plot_y), Vector2(size.x - margin * 2.0, plot_height))

func get_result_plot_max_abs() -> float:
	var max_abs := 50.0
	for value in timing_offsets_ms:
		max_abs = maxf(max_abs, absf(float(value)))
	return ceilf(max_abs / 10.0) * 10.0

func format_axis_tick(value: float) -> String:
	if absf(value) < 0.05:
		return "0 ms"
	if value < 0.0:
		return "FAST %.0fms" % absf(value)
	return "SLOW %.0fms" % value

func clear_result_fanfare() -> void:
	result_fanfare_text = ""
	result_fanfare_start_time = -10.0
	result_screen_due_time = -10.0
	result_fanfare_particles.clear()

func get_result_fanfare_text() -> String:
	if is_perfect_result():
		return "PERFECT MAX COMBO!"
	if is_max_combo_result():
		return "MAX COMBO!"
	return ""

func trigger_result_fanfare() -> void:
	var text := get_result_fanfare_text()
	if text == "":
		clear_result_fanfare()
		return

	result_fanfare_text = text
	result_fanfare_start_time = Time.get_ticks_msec() / 1000.0
	result_screen_due_time = result_fanfare_start_time + RESULT_FANFARE_DURATION
	result_fanfare_particles.clear()

	var size := get_viewport_rect().size
	var origin := get_result_fanfare_origin(size)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(Time.get_ticks_msec()) + score * 17 + max_combo
	var colors := [
		Color(0.32, 1.00, 0.76),
		Color(0.98, 0.78, 0.24),
		Color(0.72, 0.42, 1.00),
		Color(0.28, 0.52, 1.00),
		Color(1.00, 0.44, 0.54),
		Color(0.96, 0.98, 1.00),
	]
	for i in range(128):
		var angle := rng.randf_range(-PI * 0.94, -PI * 0.06)
		var speed := rng.randf_range(170.0, 560.0)
		result_fanfare_particles.append({
			"origin": origin + Vector2(rng.randf_range(-42.0, 42.0), rng.randf_range(-10.0, 18.0)),
			"velocity": Vector2(cos(angle), sin(angle)) * speed,
			"gravity": rng.randf_range(210.0, 390.0),
			"size": rng.randf_range(3.0, 8.0),
			"delay": rng.randf_range(0.0, 0.32),
			"color": colors[rng.randi_range(0, colors.size() - 1)],
			"shape": rng.randi_range(0, 1),
		})

func draw_result_fanfare(size: Vector2) -> void:
	if result_fanfare_text == "":
		return
	var elapsed := Time.get_ticks_msec() / 1000.0 - result_fanfare_start_time
	if elapsed < 0.0 or elapsed > RESULT_FANFARE_DURATION:
		return

	var fade := 1.0
	if elapsed > RESULT_FANFARE_DURATION - 0.8:
		fade = clampf((RESULT_FANFARE_DURATION - elapsed) / 0.8, 0.0, 1.0)
	var pop := clampf(elapsed / 0.26, 0.0, 1.0)
	var origin := get_result_fanfare_origin(size)

	for i in range(14):
		var angle := -PI + float(i) * PI / 13.0
		var length := (130.0 + 42.0 * sin(elapsed * 4.0 + float(i))) * fade
		var color := Color(0.98, 0.78, 0.24, 0.18 * fade)
		if i % 3 == 0:
			color = Color(0.32, 1.00, 0.76, 0.18 * fade)
		draw_line(origin, origin + Vector2(cos(angle), sin(angle)) * length, color, 4.0)

	for particle in result_fanfare_particles:
		var delay := float(particle.get("delay", 0.0))
		var t := elapsed - delay
		if t < 0.0:
			continue
		var p_origin: Vector2 = particle.get("origin", origin)
		var velocity: Vector2 = particle.get("velocity", Vector2.ZERO)
		var gravity := float(particle.get("gravity", 300.0))
		var position := p_origin + velocity * t + Vector2(0.0, gravity * t * t)
		if position.x < -20.0 or position.x > size.x + 20.0 or position.y > size.y + 30.0:
			continue
		var color: Color = particle.get("color", Color.WHITE)
		color.a = clampf((1.0 - t / RESULT_FANFARE_DURATION) * fade, 0.0, 1.0)
		var particle_size := float(particle.get("size", 5.0)) * (0.85 + 0.25 * sin(t * 12.0))
		if int(particle.get("shape", 0)) == 0:
			draw_circle(position, particle_size, color)
		else:
			draw_rect(Rect2(position - Vector2(particle_size, particle_size * 0.55), Vector2(particle_size * 2.0, particle_size * 1.1)), color)

	var font := result_title_label.get_theme_font("font")
	var font_size := int(46.0 + 14.0 * pop)
	var text_y := origin.y + 56.0 + sin(elapsed * 5.2) * 4.0
	var box_width := minf(size.x - 90.0, maxf(520.0, float(result_fanfare_text.length()) * float(font_size) * 0.58 + 92.0))
	var box_height := float(font_size) + 42.0
	var box_rect := Rect2(
		Vector2(size.x * 0.5 - box_width * 0.5, text_y - float(font_size) - 20.0),
		Vector2(box_width, box_height)
	)
	draw_rect(box_rect.grow(8.0), Color(0.98, 0.78, 0.24, 0.10 * fade))
	draw_rect(box_rect, Color(0.045, 0.052, 0.073, 0.88 * fade))
	draw_rect(box_rect, Color(0.98, 0.78, 0.24, 0.82 * fade), false, 3.0)
	draw_rect(box_rect.grow(-5.0), Color(0.32, 1.00, 0.76, 0.28 * fade), false, 1.0)
	draw_string(font, Vector2(0.0, text_y + 4.0), result_fanfare_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, Color(0.0, 0.0, 0.0, 0.58 * fade))
	draw_string(font, Vector2(0.0, text_y), result_fanfare_text, HORIZONTAL_ALIGNMENT_CENTER, size.x, font_size, Color(1.0, 0.94, 0.56, fade))

func get_result_fanfare_origin(size: Vector2) -> Vector2:
	var lane_center_x := size.x * 0.5
	if lane_centers.size() >= current_lane_count and current_lane_count > 0:
		var left := float(lane_centers[0]) - lane_width * 0.5
		var right := float(lane_centers[current_lane_count - 1]) + lane_width * 0.5
		lane_center_x = (left + right) * 0.5
	return Vector2(lane_center_x, maxf(spawn_y + 46.0, size.y * 0.15))

func update_result_axis_labels(size: Vector2) -> void:
	var plot_rect := get_result_plot_rect(size)
	var max_abs := get_result_plot_max_abs()
	var center_y := plot_rect.position.y + plot_rect.size.y * 0.5
	var half_height := plot_rect.size.y * 0.44
	var y_values := [-max_abs, -max_abs * 0.5, 0.0, max_abs * 0.5, max_abs]
	for i in range(result_y_tick_labels.size()):
		var label := result_y_tick_labels[i] as Label
		var value := float(y_values[i])
		var y := center_y + clampf(value / max_abs, -1.0, 1.0) * half_height
		label.text = format_axis_tick(value)
		label.position = Vector2(maxf(4.0, plot_rect.position.x - 88.0), y - 11.0)
		label.size = Vector2(80.0, 22.0)
		if value < 0.0:
			label.add_theme_color_override("font_color", Color(1.00, 0.86, 0.18))
		elif value > 0.0:
			label.add_theme_color_override("font_color", Color(0.28, 0.52, 1.00))
		else:
			label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))

	var x_values := [
		{"text": "START", "x": plot_rect.position.x + 18.0},
		{"text": "MID", "x": plot_rect.position.x + plot_rect.size.x * 0.5},
		{"text": "END", "x": plot_rect.end.x - 18.0},
	]
	for i in range(result_x_tick_labels.size()):
		var label := result_x_tick_labels[i] as Label
		var data: Dictionary = x_values[i]
		label.text = str(data["text"])
		label.position = Vector2(float(data["x"]) - 42.0, plot_rect.end.y + 8.0)
		label.size = Vector2(84.0, 22.0)
		label.add_theme_color_override("font_color", Color(0.70, 0.76, 0.84))

func adjust_offset_ms(delta_ms: int) -> void:
	offset_sec += float(delta_ms) / 1000.0
	offset_sec = clamp(offset_sec, -0.25, 0.25)
	save_settings()
	last_adjusted_chart_time = 0.0
	update_all_labels()
	show_judge(get_offset_value_text(), Color(0.92, 0.96, 1.0), 0.45)

func finish_song() -> void:
	if replay_view_mode:
		finish_replay_view()
		return

	var was_validation := validation_mode
	finished = true
	if was_validation:
		finalize_validation_chart()
		validation_mode = false
		validation_chart_path = ""
	else:
		save_current_replay_record()
	song_player.stop()
	clear_notes()
	clear_replay_overlay()
	reset_lane_pressed()
	show_judge("", Color.WHITE, 0.0)
	trigger_result_fanfare()
	if result_fanfare_text != "":
		state = GameState.SONG_COMPLETE
	else:
		enter_result_screen()
	update_all_labels()
	queue_redraw()

func enter_result_screen() -> void:
	state = GameState.RESULT
	clear_result_fanfare()
	update_all_labels()
	queue_redraw()

func finish_replay_view() -> void:
	finished = true
	replay_view_mode = false
	state = GameState.RESULT
	clear_result_fanfare()
	song_player.stop()
	clear_notes()
	clear_replay_overlay()
	reset_lane_pressed()
	show_judge("", Color.WHITE, 0.0)
	update_all_labels()
	queue_redraw()

func show_judge(text: String, color: Color, duration: float) -> void:
	judge_label.text = text
	judge_label.add_theme_color_override("font_color", color)
	judge_text_until = Time.get_ticks_msec() / 1000.0 + duration

func update_all_labels() -> void:
	update_visibility()
	update_menu_labels()
	update_song_select_labels()
	update_settings_labels()
	update_pause_labels()
	update_hud()
	update_result_labels()

func update_visibility() -> void:
	var is_menu := state == GameState.MAIN_MENU
	var is_select := state == GameState.SONG_SELECT or state == GameState.DIFFICULTY_SELECT or state == GameState.RANDOM_SELECT or state == GameState.IMPORT_TOOL or state == GameState.CHART_EDITOR or state == GameState.CHART_TOOL or state == GameState.CHART_VALIDATION
	var is_settings := state == GameState.SETTINGS
	var is_paused := state == GameState.PAUSED
	var is_complete := state == GameState.SONG_COMPLETE
	var is_play := state == GameState.PLAYING or state == GameState.CHART_RECORDING or is_paused or is_complete
	var is_editor := state == GameState.CHART_EDITING
	var is_result := state == GameState.RESULT

	title_label.visible = is_menu
	subtitle_label.visible = is_menu
	for label in menu_labels:
		label.visible = is_menu

	select_title_label.visible = is_select
	select_speed_label.visible = is_select
	select_detail_label.visible = is_select
	select_record_label.visible = is_select
	select_grade_label.visible = is_select
	select_judgement_label.visible = is_select
	select_meta_label.visible = is_select
	for label in mode_tab_labels:
		label.visible = is_select and state != GameState.IMPORT_TOOL and state != GameState.CHART_VALIDATION
	for label in song_row_labels:
		label.visible = is_select
	for label in select_replay_labels:
		label.visible = is_select and state != GameState.RANDOM_SELECT

	settings_title_label.visible = is_settings
	settings_hint_label.visible = is_settings
	var settings_item_count := get_settings_item_count()
	for i in range(settings_row_labels.size()):
		var row_label := settings_row_labels[i] as Label
		var value_label := settings_value_labels[i] as Label
		var is_visible := is_settings and i < settings_item_count
		row_label.visible = is_visible
		value_label.visible = is_visible

	result_title_label.visible = is_result
	result_score_label.visible = is_result
	result_detail_label.visible = is_result
	result_stats_label.visible = is_result
	result_replay_label.visible = false
	for y_tick_label in result_y_tick_labels:
		y_tick_label.visible = is_result
	for x_tick_label in result_x_tick_labels:
		x_tick_label.visible = is_result

	pause_title_label.visible = is_paused
	pause_hint_label.visible = is_paused
	for label in pause_button_labels:
		label.visible = is_paused

	for hud_label in [score_label, combo_label, song_label, offset_label, play_speed_label, judge_label, timing_label, timing_fast_label, timing_slow_label, state_label]:
		hud_label.visible = is_play or is_editor
	state_label.visible = is_play
	editor_save_label.visible = false
	editor_test_label.visible = is_editor
	editor_exit_label.visible = is_editor
	for i in range(key_labels.size()):
		var key_label := key_labels[i] as Label
		key_label.visible = (is_play or is_editor) and i < current_lane_count
	for tool_label in editor_tool_labels:
		tool_label.visible = is_editor

func update_menu_labels() -> void:
	for i in range(menu_labels.size()):
		var label := menu_labels[i] as Label
		label.text = MENU_ITEMS[i]
		if i == menu_index:
			label.add_theme_color_override("font_color", Color(0.32, 1.00, 0.76))
			label.add_theme_font_size_override("font_size", 38)
		else:
			label.add_theme_color_override("font_color", Color(0.82, 0.87, 0.94))
			label.add_theme_font_size_override("font_size", 32)

func update_pause_labels() -> void:
	if pause_button_labels.is_empty():
		return
	pause_menu_index = clampi(pause_menu_index, 0, PAUSE_ITEMS.size() - 1)
	for i in range(pause_button_labels.size()):
		var label := pause_button_labels[i] as Label
		label.text = PAUSE_ITEMS[i]
		if i == pause_menu_index:
			label.add_theme_color_override("font_color", Color(0.32, 1.00, 0.76))
			label.add_theme_font_size_override("font_size", 31)
		else:
			label.add_theme_color_override("font_color", Color(0.84, 0.89, 0.96))
			label.add_theme_font_size_override("font_size", 27)

func update_settings_labels() -> void:
	var item_count := get_settings_item_count()
	settings_index = clampi(settings_index, 0, max(0, item_count - 1))
	if settings_page == SETTINGS_PAGE_KEYMAP:
		settings_title_label.text = "Key Mapping"
		settings_hint_label.text = "INPUT MAPPING"
	elif settings_page == SETTINGS_PAGE_RESET_CONFIRM:
		settings_title_label.text = "Reset Settings"
		settings_hint_label.text = "CONFIRM DEFAULTS"
	else:
		settings_title_label.text = "Settings"
		settings_hint_label.text = "RHYTHM OPTIONS"
	for i in range(settings_row_labels.size()):
		var row_label := settings_row_labels[i] as Label
		var value_label := settings_value_labels[i] as Label
		if i >= item_count:
			row_label.text = ""
			value_label.text = ""
			row_label.visible = false
			value_label.visible = false
			continue

		row_label.visible = state == GameState.SETTINGS
		value_label.visible = state == GameState.SETTINGS
		row_label.text = get_settings_item_name(i)
		value_label.text = get_setting_value_text(i)

		if i == settings_index:
			row_label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
			row_label.add_theme_font_size_override("font_size", 27)
			value_label.add_theme_color_override("font_color", Color(0.32, 1.00, 0.76))
			value_label.add_theme_font_size_override("font_size", 27)
		else:
			row_label.add_theme_color_override("font_color", Color(0.64, 0.70, 0.78))
			row_label.add_theme_font_size_override("font_size", 25)
			value_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
			value_label.add_theme_font_size_override("font_size", 25)

func update_mode_tab_labels() -> void:
	for i in range(mode_tab_labels.size()):
		var label := mode_tab_labels[i] as Label
		var mode := int(KEY_MODE_TABS[i])
		label.text = "%dK" % mode
		if mode == selected_key_mode:
			label.add_theme_color_override("font_color", Color(0.32, 1.00, 0.76))
			label.add_theme_font_size_override("font_size", 25)
		else:
			label.add_theme_color_override("font_color", Color(0.64, 0.70, 0.78))
			label.add_theme_font_size_override("font_size", 23)

func get_setting_value_text(index: int) -> String:
	if settings_page == SETTINGS_PAGE_KEYMAP:
		if index == 0:
			return "%dK" % settings_key_mode
		if index > 0 and index <= settings_key_mode:
			var lane_index := index - 1
			if lane_index == remap_lane_index:
				return "PRESS KEY"
			var keys := get_lane_keys_for_mode(settings_key_mode)
			return format_key_label(int(keys[lane_index]))
		return ""
	if settings_page == SETTINGS_PAGE_RESET_CONFIRM:
		if index == 0:
			return "BACK"
		if index == 1:
			return "DEFAULTS"
		return ""

	if index == SETTINGS_INDEX_NOTE_SPEED:
		return format_speed_scale()
	if index == SETTINGS_INDEX_NOTE_OFFSET:
		return get_offset_value_text()
	if index == SETTINGS_INDEX_NOTE_SHAPE:
		return get_note_shape_text()
	if index == SETTINGS_INDEX_TIMING_HINT:
		return get_timing_hint_value_text()
	if index == SETTINGS_INDEX_RESET_ALL:
		return "CONFIRM"
	return ""

func update_select_replay_labels() -> void:
	if state == GameState.IMPORT_TOOL:
		var labels := ["OPEN FOLDER", "REFRESH"]
		update_tool_button_labels(labels)
		return
	if state == GameState.CHART_TOOL:
		var labels := ["LEVEL %02d" % chart_tool_level, "AI GENERATE"]
		update_tool_button_labels(labels)
		return
	if state == GameState.CHART_EDITOR:
		var labels := ["LEVEL %02d" % editor_level, "OPEN EDITOR"]
		update_tool_button_labels(labels)
		return
	if state == GameState.CHART_VALIDATION:
		var labels := ["PLAY TEST", "REFRESH"]
		update_tool_button_labels(labels)
		return
	if state == GameState.RANDOM_SELECT:
		for label in select_replay_labels:
			label.text = ""
		return
	if is_random_selector_selected():
		var labels := [
			"START LV %02d" % get_random_range_start(selected_key_mode),
			"END LV %02d" % get_random_range_end(selected_key_mode),
		]
		for i in range(select_replay_labels.size()):
			var label := select_replay_labels[i] as Label
			if i >= labels.size():
				label.text = ""
				continue
			label.text = str(labels[i])
			if i == select_replay_focus:
				label.add_theme_color_override("font_color", Color(0.32, 1.00, 0.76))
				label.add_theme_font_size_override("font_size", 21)
			else:
				label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
				label.add_theme_font_size_override("font_size", 20)
		return
	var choices := get_current_select_replay_choices()
	for i in range(select_replay_labels.size()):
		var label := select_replay_labels[i] as Label
		if i >= choices.size():
			label.text = ""
			continue
		var choice: Dictionary = choices[i]
		var record: Dictionary = choice.get("record", {})
		label.text = str(choice.get("label", "REPLAY"))
		if record.is_empty():
			var disabled_color := Color(0.48, 0.54, 0.62)
			if i == select_replay_focus:
				disabled_color = Color(0.70, 0.76, 0.84)
			label.add_theme_color_override("font_color", disabled_color)
			label.add_theme_font_size_override("font_size", 19)
		else:
			if i == select_replay_focus:
				label.add_theme_color_override("font_color", Color(0.32, 1.00, 0.76))
				label.add_theme_font_size_override("font_size", 21)
			else:
				label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
				label.add_theme_font_size_override("font_size", 20)

func update_tool_button_labels(labels: Array) -> void:
	for i in range(select_replay_labels.size()):
		var label := select_replay_labels[i] as Label
		if i >= labels.size():
			label.text = ""
			continue
		label.text = str(labels[i])
		if i == select_replay_focus:
			label.add_theme_color_override("font_color", Color(0.32, 1.00, 0.76))
			label.add_theme_font_size_override("font_size", 21)
		else:
			label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
			label.add_theme_font_size_override("font_size", 20)

func update_song_select_labels() -> void:
	select_speed_label.text = "Speed " + format_speed_scale()
	update_mode_tab_labels()

	if state == GameState.IMPORT_TOOL:
		update_import_tool_labels()
		return

	if state == GameState.CHART_TOOL:
		update_chart_tool_labels()
		return

	if state == GameState.CHART_EDITOR:
		update_chart_editor_labels()
		return

	if state == GameState.CHART_VALIDATION:
		update_chart_validation_labels()
		return

	if state == GameState.RANDOM_SELECT:
		update_random_select_labels()
		return

	if state == GameState.DIFFICULTY_SELECT:
		update_difficulty_select_labels()
		return

	select_title_label.text = "Song Select"
	if song_list.is_empty():
		select_detail_label.text = "No %dK songs" % selected_key_mode
		clear_select_record_summary()
		for label in song_row_labels:
			label.text = ""
		update_select_replay_labels()
		return

	var first := get_select_window_start(song_list.size(), selected_song_index)
	for row in range(song_row_labels.size()):
		var label := song_row_labels[row] as Label
		var song_index := first + row
		if song_index >= song_list.size():
			label.text = ""
			continue

		var song: Dictionary = song_list[song_index]
		label.text = str(song.get("title", "Untitled")).to_upper() if bool(song.get("is_random_selector", false)) else str(song.get("title", "Untitled"))

		if song_index == selected_song_index:
			label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
			label.add_theme_font_size_override("font_size", 25)
		else:
			label.add_theme_color_override("font_color", Color(0.64, 0.70, 0.78))
			label.add_theme_font_size_override("font_size", 23)

	var selected: Dictionary = song_list[selected_song_index]
	if bool(selected.get("is_random_selector", false)):
		var start_level := get_random_range_start(selected_key_mode)
		var end_level := get_random_range_end(selected_key_mode)
		var candidates := get_random_candidate_charts()
		select_detail_label.text = "Random Select\n%dK Chart Pool" % selected_key_mode
		select_record_label.text = "LEVEL %02d - %02d" % [start_level, end_level]
		select_record_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
		select_grade_label.text = "?"
		select_grade_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
		select_judgement_label.text = "CANDIDATES %d\nENTER TO PLAY" % candidates.size()
		select_judgement_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
		select_meta_label.text = "LEFT/RIGHT RANGE BUTTONS\nUP/DOWN ADJUST"
		select_meta_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
		update_select_replay_labels()
		return

	var best_context := get_best_record_context_for_song(selected)
	var best_record: Dictionary = best_context.get("record", {})
	var best_chart: Dictionary = best_context.get("chart", {})
	var chart_count := int(selected.get("difficulty_count", 0))
	select_detail_label.text = "%s\n%s" % [
		str(selected.get("title", "Untitled")),
		str(selected.get("artist", "Unknown Artist")),
	]
	var meta_text := ""
	if chart_count <= 0:
		meta_text = "CHARTS 0\n%d BPM   NO %dK CHARTS" % [
			int(selected.get("bpm", 0)),
			selected_key_mode,
		]
		select_record_label.text = "CHARTS 0"
		select_grade_label.text = ""
		select_judgement_label.text = "NO %dK CHARTS\nADD OR GENERATE A CHART" % selected_key_mode
		select_record_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
		select_judgement_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
		select_meta_label.text = meta_text
		select_meta_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
		update_select_replay_labels()
		return
	meta_text = "%s\n%d BPM   %d LEVELS" % [
		format_max_level_text(selected),
		int(selected.get("bpm", 0)),
		chart_count,
	]
	if not best_record.is_empty() and not best_chart.is_empty():
		meta_text = "BEST ON %s   %s\n%d BPM   %d LEVELS" % [
			get_difficulty_level_text(best_chart),
			format_max_level_text(selected),
			int(selected.get("bpm", 0)),
			int(selected.get("difficulty_count", 1)),
		]
	update_select_record_summary(best_record, meta_text)
	update_select_replay_labels()

func update_import_tool_labels() -> void:
	select_title_label.text = "Import Songs"
	select_speed_label.text = "User Folder"
	for row in range(song_row_labels.size()):
		var label := song_row_labels[row] as Label
		var audio_index := get_select_window_start(user_audio_files.size(), selected_user_audio_index) + row
		if audio_index >= user_audio_files.size():
			label.text = ""
			continue
		var audio_info: Dictionary = user_audio_files[audio_index]
		label.text = str(audio_info.get("title", "Untitled"))
		if audio_index == selected_user_audio_index:
			label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
			label.add_theme_font_size_override("font_size", 25)
		else:
			label.add_theme_color_override("font_color", Color(0.64, 0.70, 0.78))
			label.add_theme_font_size_override("font_size", 23)

	var folder_path := get_user_song_folder_path()
	select_detail_label.text = "User Songs\n%s" % folder_path
	select_record_label.text = "%d AUDIO FILES" % user_audio_files.size()
	select_record_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_grade_label.text = "+"
	select_grade_label.add_theme_color_override("font_color", Color(0.32, 1.00, 0.76))
	select_judgement_label.text = "MP3 / OGG / WAV\nJSON CHARTS AUTO SCAN"
	select_judgement_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_meta_label.text = chart_tool_message if chart_tool_message != "" else "DROP AUDIO AND CHARTS HERE"
	select_meta_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
	update_select_replay_labels()

func update_chart_tool_labels() -> void:
	select_title_label.text = "Chart Generator"
	select_speed_label.text = "%dK" % selected_key_mode
	for row in range(song_row_labels.size()):
		var label := song_row_labels[row] as Label
		var audio_index := get_select_window_start(user_audio_files.size(), selected_user_audio_index) + row
		if audio_index >= user_audio_files.size():
			label.text = ""
			continue
		var audio_info: Dictionary = user_audio_files[audio_index]
		label.text = str(audio_info.get("title", "Untitled"))
		if audio_index == selected_user_audio_index:
			label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
			label.add_theme_font_size_override("font_size", 25)
		else:
			label.add_theme_color_override("font_color", Color(0.64, 0.70, 0.78))
			label.add_theme_font_size_override("font_size", 23)

	var selected_audio := get_selected_user_audio()
	if selected_audio.is_empty():
		select_detail_label.text = "No Audio\nOpen Import Songs"
		select_record_label.text = "LEVEL %02d" % chart_tool_level
		select_judgement_label.text = "0 FILES\nOPEN USER FOLDER"
	else:
		var audio_path := str(selected_audio.get("path", ""))
		var duration := get_audio_duration(audio_path)
		select_detail_label.text = "%s\n%s" % [
			str(selected_audio.get("title", "Untitled")),
			str(selected_audio.get("extension", "AUDIO")),
		]
		select_record_label.text = "LEVEL %02d   %dK" % [chart_tool_level, selected_key_mode]
		select_judgement_label.text = "DURATION %s\nNEURAL RERANK EXPORT" % format_duration(duration)
	select_record_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_grade_label.text = "AI"
	select_grade_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
	select_judgement_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_meta_label.text = chart_tool_message if chart_tool_message != "" else "AI GENERATE ONLY   TAB KEY MODE"
	select_meta_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
	update_select_replay_labels()

func update_chart_editor_labels() -> void:
	select_title_label.text = "Chart Editor"
	select_speed_label.text = "%dK" % selected_key_mode
	for row in range(song_row_labels.size()):
		var label := song_row_labels[row] as Label
		var audio_index := get_select_window_start(user_audio_files.size(), selected_user_audio_index) + row
		if audio_index >= user_audio_files.size():
			label.text = ""
			continue
		var audio_info: Dictionary = user_audio_files[audio_index]
		label.text = str(audio_info.get("title", "Untitled"))
		if audio_index == selected_user_audio_index:
			label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
			label.add_theme_font_size_override("font_size", 25)
		else:
			label.add_theme_color_override("font_color", Color(0.64, 0.70, 0.78))
			label.add_theme_font_size_override("font_size", 23)

	var selected_audio := get_selected_user_audio()
	if selected_audio.is_empty():
		select_detail_label.text = "No Audio\nOpen Import Songs"
		select_record_label.text = "LEVEL %02d" % editor_level
		select_judgement_label.text = "0 FILES\nOPEN USER FOLDER"
	else:
		var audio_path := str(selected_audio.get("path", ""))
		var duration := get_audio_duration(audio_path)
		select_detail_label.text = "%s\n%s" % [
			str(selected_audio.get("title", "Untitled")),
			str(selected_audio.get("extension", "AUDIO")),
		]
		select_record_label.text = "LEVEL %02d   %dK" % [editor_level, selected_key_mode]
		var existing_path := find_latest_editor_chart_for_audio(audio_path, selected_key_mode)
		var edit_state := "AUTO LOAD LATEST" if existing_path != "" else "NEW CHART"
		select_judgement_label.text = "DURATION %s\n%s" % [format_duration(duration), edit_state]
	select_record_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_grade_label.text = "EDIT"
	select_grade_label.add_theme_color_override("font_color", Color(0.32, 1.00, 0.76))
	select_judgement_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_meta_label.text = editor_message if editor_message != "" else "MANUAL EDITOR   CLICK TAP / DRAG HOLD"
	select_meta_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
	update_select_replay_labels()

func update_chart_validation_labels() -> void:
	select_title_label.text = "Validate Charts"
	select_speed_label.text = "%d TESTING" % validation_chart_list.size()
	for row in range(song_row_labels.size()):
		var label := song_row_labels[row] as Label
		var chart_index := get_select_window_start(validation_chart_list.size(), selected_validation_chart_index) + row
		if chart_index >= validation_chart_list.size():
			label.text = ""
			continue
		var chart_info: Dictionary = validation_chart_list[chart_index]
		label.text = "%s  %s" % [
			str(chart_info.get("title", "Untitled")),
			get_difficulty_level_text(chart_info),
		]
		if chart_index == selected_validation_chart_index:
			label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
			label.add_theme_font_size_override("font_size", 25)
		else:
			label.add_theme_color_override("font_color", Color(0.64, 0.70, 0.78))
			label.add_theme_font_size_override("font_size", 23)

	if validation_chart_list.is_empty():
		select_detail_label.text = "No Testing Charts"
		select_record_label.text = "0 PENDING"
		select_grade_label.text = "-"
		select_judgement_label.text = "RECORD A CHART FIRST"
		select_meta_label.text = validation_result_message
	else:
		var selected: Dictionary = validation_chart_list[selected_validation_chart_index]
		select_detail_label.text = "%s\n%s\n\n%s   %dK" % [
			str(selected.get("title", "Untitled")),
			str(selected.get("artist", "Unknown Artist")),
			get_difficulty_level_text(selected),
			int(selected.get("lane_count", DEFAULT_LANE_COUNT)),
		]
		select_record_label.text = "NOTES %d   HOLDS %d" % [
			int(selected.get("note_count", 0)),
			int(selected.get("hold_count", 0)),
		]
		select_grade_label.text = "TEST"
		select_judgement_label.text = "PLAY RESULT CALIBRATES\nPERFECT AVG TO ZERO"
		select_meta_label.text = validation_result_message
	select_record_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_grade_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
	select_judgement_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_meta_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
	update_select_replay_labels()

func update_random_select_labels() -> void:
	select_title_label.text = "Random Select"
	var start_level := get_random_range_start(selected_key_mode)
	var end_level := get_random_range_end(selected_key_mode)
	var candidates := get_random_candidate_charts()
	var items := [
		"START LEVEL  %02d" % start_level,
		"END LEVEL    %02d" % end_level,
		"PLAY RANDOM",
	]
	for row in range(song_row_labels.size()):
		var label := song_row_labels[row] as Label
		if row >= items.size():
			label.text = ""
			continue
		label.text = str(items[row])
		if row == selected_random_option_index:
			label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
			label.add_theme_font_size_override("font_size", 25)
		else:
			label.add_theme_color_override("font_color", Color(0.64, 0.70, 0.78))
			label.add_theme_font_size_override("font_size", 23)

	select_detail_label.text = "Random Select\n%dK Chart Pool" % selected_key_mode
	select_record_label.text = "LEVEL %02d - %02d" % [start_level, end_level]
	select_record_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_grade_label.text = "?"
	select_grade_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
	select_judgement_label.text = "CANDIDATES %d\n%s" % [
		candidates.size(),
		"READY" if not candidates.is_empty() else "NO MATCHING CHARTS",
	]
	select_judgement_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
	select_meta_label.text = "LEFT/RIGHT ADJUST RANGE\nENTER ON PLAY RANDOM"
	select_meta_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
	update_select_replay_labels()

func update_difficulty_select_labels() -> void:
	select_title_label.text = "Difficulty Select"
	if difficulty_list.is_empty() or song_list.is_empty():
		var selected_song := {}
		if not song_list.is_empty():
			selected_song = song_list[clampi(selected_song_index, 0, song_list.size() - 1)]
		select_detail_label.text = "%s\n%s" % [
			str(selected_song.get("title", "No difficulties")),
			str(selected_song.get("artist", "Unknown Artist")),
		]
		select_record_label.text = "CHARTS 0"
		select_grade_label.text = ""
		select_judgement_label.text = "NO %dK CHARTS\nADD OR GENERATE A CHART" % selected_key_mode
		select_meta_label.text = "CHARTS 0\nNO PLAYABLE DIFFICULTIES"
		select_record_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
		select_judgement_label.add_theme_color_override("font_color", Color(0.88, 0.92, 0.98))
		select_meta_label.add_theme_color_override("font_color", Color(0.98, 0.78, 0.24))
		for label in song_row_labels:
			label.text = ""
		update_select_replay_labels()
		return

	var first := get_select_window_start(difficulty_list.size(), selected_difficulty_index)
	for row in range(song_row_labels.size()):
		var label := song_row_labels[row] as Label
		var difficulty_index := first + row
		if difficulty_index >= difficulty_list.size():
			label.text = ""
			continue

		var chart_info: Dictionary = difficulty_list[difficulty_index]
		label.text = get_difficulty_subtitle(chart_info).to_upper()

		if difficulty_index == selected_difficulty_index:
			label.add_theme_color_override("font_color", Color(0.96, 0.98, 1.0))
			label.add_theme_font_size_override("font_size", 25)
		else:
			label.add_theme_color_override("font_color", Color(0.64, 0.70, 0.78))
			label.add_theme_font_size_override("font_size", 23)

	var selected_song: Dictionary = song_list[selected_song_index]
	var selected_chart: Dictionary = difficulty_list[selected_difficulty_index]
	var best_chart_record := get_best_record_for_chart(str(selected_chart.get("path", "")))
	select_detail_label.text = "%s\n%s\n\n%s\n%s   %dK" % [
		str(selected_song.get("title", "Untitled")),
		str(selected_song.get("artist", "Unknown Artist")),
		get_difficulty_level_text(selected_chart),
		get_difficulty_subtitle(selected_chart).to_upper(),
		int(selected_chart.get("lane_count", DEFAULT_LANE_COUNT)),
	]
	update_select_record_summary(best_chart_record, "")
	update_select_replay_labels()

func get_select_window_start(item_count: int, selected_index: int) -> int:
	if item_count <= SONG_ROW_COUNT:
		return 0
	var half := int(SONG_ROW_COUNT / 2)
	var max_start: int = maxi(0, item_count - SONG_ROW_COUNT)
	return clampi(selected_index - half, 0, max_start)

func update_editor_tool_labels() -> void:
	var labels := [
		"PAUSE" if editor_playing else "PLAY",
		"SAVE",
		"BPM -",
		"BPM +",
		"SNAP -",
		"SNAP +",
		"SONG -",
		"SONG +",
		"ZOOM +",
		"ZOOM -",
		"SHIFT -",
		"SHIFT +",
		"UNDO",
		"REDO",
	]
	for i in range(editor_tool_labels.size()):
		var label := editor_tool_labels[i] as Label
		label.text = labels[i] if i < labels.size() else ""
		if i == 12 and editor_undo_stack.is_empty():
			label.add_theme_color_override("font_color", Color(0.46, 0.50, 0.58))
		elif i == 13 and editor_redo_stack.is_empty():
			label.add_theme_color_override("font_color", Color(0.46, 0.50, 0.58))
		else:
			label.add_theme_color_override("font_color", Color(0.90, 0.93, 0.97))

func update_hud() -> void:
	if state == GameState.CHART_EDITING:
		var editor_title := str(editor_audio_info.get("title", "Untitled"))
		var save_state := "EDITING" if editor_loaded_existing else "NEW"
		if editor_dirty:
			save_state += " *"
		score_label.text = "Chart Editor"
		combo_label.text = "Notes %d" % editor_notes.size()
		song_label.text = editor_title
		offset_label.text = "Time %s   %s   %s" % [format_duration(editor_current_time), save_state, format_editor_audio_offset_text()]
		if editor_bpm_input_active:
			play_speed_label.text = "BPM > %s" % editor_bpm_input_buffer
		else:
			play_speed_label.text = "BPM %.2f   %s   View %.1fs   Level %02d   %dK" % [
				editor_bpm,
				format_editor_snap_text(),
				editor_view_seconds,
				editor_level,
				current_lane_count,
			]
		if editor_exit_confirm:
			timing_label.text = "Unsaved changes   Enter/S save   D discard   Esc cancel"
		else:
			timing_label.text = editor_message
		state_label.text = "PAUSE" if editor_playing else "PLAY"
		editor_exit_label.text = "DISCARD?" if editor_exit_confirm else "EXIT"
		editor_exit_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.88) if editor_exit_confirm else Color(0.92, 0.96, 1.0))
		update_editor_tool_labels()
		return

	if state == GameState.CHART_RECORDING:
		var recording_title := str(chart_tool_recording_audio.get("title", "Untitled"))
		song_label.text = recording_title
		play_speed_label.text = "Level %02d   %dK" % [chart_tool_level, current_lane_count]
		if chart_tool_calibrating:
			var now := Time.get_ticks_msec() / 1000.0
			var target_time := chart_tool_calibration_target_time
			score_label.text = "Sync Calibration"
			combo_label.text = "Samples %d" % chart_tool_calibration_samples.size()
			offset_label.text = "Cue %.1f" % maxf(0.0, target_time - now)
			timing_label.text = "HIT THE FULL LINE"
			state_label.text = "SYNC"
		else:
			var position := song_player.get_playback_position() if song_player.stream != null else 0.0
			score_label.text = "Recording"
			combo_label.text = "Notes %d" % chart_tool_recorded_notes.size()
			offset_label.text = "Time " + format_duration(position)
			timing_label.text = "TAP LANES TO RECORD"
			state_label.text = "ESC SAVE"
		return

	score_label.text = "Score %07d" % score
	combo_label.text = "COMBO %d" % combo
	combo_label.add_theme_color_override("font_color", Color(0.90, 0.96, 1.0, 0.66))
	offset_label.text = "Offset " + get_offset_value_text()
	play_speed_label.text = "Speed " + format_speed_scale()

	var title := str(chart_meta.get("title", "Untitled"))
	var artist := str(chart_meta.get("artist", "Unknown"))
	song_label.text = "%s - %s" % [title, artist]

	if state == GameState.SONG_COMPLETE:
		state_label.text = "CLEAR"
	elif state == GameState.PAUSED:
		state_label.text = "PAUSED"
	elif state == GameState.PLAYING and replay_view_mode:
		state_label.text = "REPLAY " + active_replay_label
	elif state == GameState.PLAYING:
		state_label.text = "%03d/%03d" % [judged_count, total_notes]
	else:
		state_label.text = ""

func update_result_labels() -> void:
	if state != GameState.RESULT:
		return

	update_result_axis_labels(get_viewport_rect().size)
	var title := str(chart_meta.get("title", "Untitled"))
	var stats := get_timing_stats()
	result_score_label.text = "%s  Score %07d" % [get_score_grade(score), score]
	result_score_label.add_theme_color_override("font_color", get_score_grade_color(score))
	result_replay_label.text = ""
	result_detail_label.text = "%s   Max Combo %d / %d   Speed %s   Offset %s" % [
		title,
		max_combo,
		total_notes,
		format_speed_scale(),
		get_offset_value_text(),
	]
	var judgement_text := "PERFECT %d   GREAT %d   GOOD %d   BAD %d   MISS %d" % [
		int(judgement_counts.get("PERFECT", 0)),
		int(judgement_counts.get("GREAT", 0)),
		int(judgement_counts.get("GOOD", 0)),
		int(judgement_counts.get("BAD", 0)),
		int(judgement_counts.get("MISS", 0)),
	]
	if int(stats["count"]) == 0:
		result_stats_label.text = "%s\nNo timing samples" % judgement_text
	else:
		result_stats_label.text = "%s\nAVG %s   STDDEV %.1f ms   MEAN ABS %.1f ms\nFAST %d   SLOW %d   MAX FAST %s   MAX SLOW %s" % [
			judgement_text,
			format_signed_ms(float(stats["avg"])),
			float(stats["stddev"]),
			float(stats["mean_abs"]),
			fast_count,
			slow_count,
			format_signed_ms(float(stats["min"])),
			format_signed_ms(float(stats["max"])),
		]
	if validation_result_message != "":
		result_stats_label.text += "\n" + validation_result_message

func _draw() -> void:
	var size := get_viewport_rect().size
	draw_background(size)

	if state == GameState.MAIN_MENU:
		draw_main_menu(size)
	elif state == GameState.SONG_SELECT or state == GameState.DIFFICULTY_SELECT or state == GameState.RANDOM_SELECT or state == GameState.IMPORT_TOOL or state == GameState.CHART_EDITOR or state == GameState.CHART_TOOL or state == GameState.CHART_VALIDATION:
		draw_song_select(size)
	elif state == GameState.SETTINGS:
		draw_settings(size)
	elif state == GameState.CHART_EDITING:
		draw_chart_editor_screen(size)
	elif state == GameState.PLAYING or state == GameState.CHART_RECORDING:
		draw_lanes()
	elif state == GameState.SONG_COMPLETE:
		draw_lanes()
		draw_result_fanfare(size)
	elif state == GameState.PAUSED:
		draw_lanes()
		draw_pause_menu(size)
	elif state == GameState.RESULT:
		draw_result_screen(size)

func draw_background(size: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.041, 0.058))
	var stripe_width: float = maxf(80.0, size.x / 16.0)
	for i in range(18):
		var x: float = float(i) * stripe_width - stripe_width * 0.4
		var color := Color(0.08, 0.09, 0.12, 0.36)
		if i % 4 == 1:
			color = Color(0.06, 0.13, 0.13, 0.30)
		elif i % 4 == 2:
			color = Color(0.12, 0.10, 0.05, 0.26)
		draw_rect(Rect2(Vector2(x, 0.0), Vector2(stripe_width * 0.46, size.y)), color)

func draw_main_menu(size: Vector2) -> void:
	var hero_rect := Rect2(Vector2(64.0, max(58.0, size.y * 0.13)), Vector2(size.x - 128.0, min(320.0, size.y * 0.46)))
	draw_rect(hero_rect, Color(0.07, 0.08, 0.11, 0.78))
	draw_rect(hero_rect, Color(1.0, 1.0, 1.0, 0.09), false, 1.0)

	for i in range(28):
		var bar_height := 22.0 + float((i * 17) % 84)
		var x: float = hero_rect.position.x + 30.0 + i * 23.0
		var y := hero_rect.end.y - 34.0 - bar_height
		var color: Color = get_lane_color(i)
		color.a = 0.42
		draw_rect(Rect2(Vector2(x, y), Vector2(8.0, bar_height)), color)

	for i in range(menu_labels.size()):
		var label := menu_labels[i] as Label
		if i == menu_index:
			var rect := Rect2(label.position + Vector2(-18.0, 4.0), Vector2(480.0, 46.0))
			draw_rect(rect, Color(0.11, 0.16, 0.18, 0.88))
			draw_rect(rect, Color(0.32, 1.00, 0.76, 0.80), false, 2.0)

func draw_song_select(_size: Vector2) -> void:
	var list_rect := Rect2(Vector2(select_list_x, select_list_y), Vector2(select_list_width, select_row_height * SONG_ROW_COUNT))
	var detail_rect := Rect2(Vector2(detail_x, detail_y), Vector2(detail_width, select_row_height * SONG_ROW_COUNT))
	draw_rect(list_rect, Color(0.065, 0.073, 0.10, 0.94))
	draw_rect(list_rect, Color(1.0, 1.0, 1.0, 0.08), false, 1.0)
	draw_rect(detail_rect, Color(0.065, 0.073, 0.10, 0.94))
	draw_rect(detail_rect, Color(1.0, 1.0, 1.0, 0.08), false, 1.0)

	if state != GameState.IMPORT_TOOL and state != GameState.CHART_VALIDATION:
		for i in range(mode_tab_labels.size()):
			var label := mode_tab_labels[i] as Label
			var mode := int(KEY_MODE_TABS[i])
			var tab_rect := Rect2(label.position + Vector2(-4.0, 3.0), label.size + Vector2(8.0, -6.0))
			if mode == selected_key_mode:
				draw_rect(tab_rect, Color(0.11, 0.16, 0.18, 0.95))
				draw_rect(tab_rect, Color(0.32, 1.00, 0.76, 0.82), false, 2.0)
			else:
				draw_rect(tab_rect, Color(0.065, 0.073, 0.10, 0.80))
				draw_rect(tab_rect, Color(1.0, 1.0, 1.0, 0.09), false, 1.0)

	var item_count := song_list.size()
	var selected_index := selected_song_index
	if state == GameState.DIFFICULTY_SELECT:
		item_count = difficulty_list.size()
		selected_index = selected_difficulty_index
	elif state == GameState.RANDOM_SELECT:
		item_count = 3
		selected_index = selected_random_option_index
	elif state == GameState.IMPORT_TOOL or state == GameState.CHART_EDITOR or state == GameState.CHART_TOOL:
		item_count = user_audio_files.size()
		selected_index = selected_user_audio_index
	elif state == GameState.CHART_VALIDATION:
		item_count = validation_chart_list.size()
		selected_index = selected_validation_chart_index

	var first := get_select_window_start(item_count, selected_index)
	for row in range(SONG_ROW_COUNT):
		var item_index := first + row
		if item_index >= item_count:
			continue
		var row_rect := Rect2(Vector2(select_list_x + 8.0, select_list_y + row * select_row_height + 7.0), Vector2(select_list_width - 16.0, select_row_height - 14.0))
		if item_index == selected_index:
			draw_rect(row_rect, Color(0.12, 0.16, 0.18, 0.95))
			draw_rect(row_rect, Color(0.32, 1.00, 0.76, 0.80), false, 2.0)
		elif row % 2 == 0:
			draw_rect(row_rect, Color(1.0, 1.0, 1.0, 0.025))

	if state == GameState.RANDOM_SELECT:
		return

	if state == GameState.IMPORT_TOOL or state == GameState.CHART_EDITOR or state == GameState.CHART_TOOL or state == GameState.CHART_VALIDATION:
		for i in range(select_replay_button_rects.size()):
			var button_rect: Rect2 = select_replay_button_rects[i]
			draw_rect(button_rect, Color(0.11, 0.16, 0.18, 0.96))
			var border_color := Color(0.32, 1.00, 0.76, 0.55)
			var border_width := 2.0
			if i == select_replay_focus:
				border_color = Color(0.32, 1.00, 0.76, 1.0)
				border_width = 3.0
			draw_rect(button_rect, border_color, false, border_width)
		return

	if is_random_selector_selected():
		for i in range(select_replay_button_rects.size()):
			var button_rect: Rect2 = select_replay_button_rects[i]
			draw_rect(button_rect, Color(0.11, 0.16, 0.18, 0.96))
			var border_color := Color(0.32, 1.00, 0.76, 0.55)
			var border_width := 2.0
			if i == select_replay_focus:
				border_color = Color(0.32, 1.00, 0.76, 1.0)
				border_width = 3.0
			draw_rect(button_rect, border_color, false, border_width)
		return

	var replay_choices := get_current_select_replay_choices()
	for i in range(select_replay_button_rects.size()):
		var button_rect: Rect2 = select_replay_button_rects[i]
		var enabled := i < replay_choices.size()
		if enabled:
			var choice: Dictionary = replay_choices[i]
			var record: Dictionary = choice.get("record", {})
			enabled = not record.is_empty()
		if enabled:
			draw_rect(button_rect, Color(0.11, 0.16, 0.18, 0.96))
			var border_color := Color(0.32, 1.00, 0.76, 0.75)
			var border_width := 2.0
			if i == select_replay_focus:
				border_color = Color(0.32, 1.00, 0.76, 1.0)
				border_width = 3.0
			draw_rect(button_rect, border_color, false, border_width)
		else:
			draw_rect(button_rect, Color(0.055, 0.062, 0.085, 0.88))
			var disabled_border := Color(1.0, 1.0, 1.0, 0.12)
			var disabled_width := 1.0
			if i == select_replay_focus:
				disabled_border = Color(0.70, 0.76, 0.84, 0.55)
				disabled_width = 2.0
			draw_rect(button_rect, disabled_border, false, disabled_width)

func draw_settings(size: Vector2) -> void:
	var panel_rect := get_settings_panel_rect(size)
	var panel_pos := panel_rect.position
	var panel_width: float = panel_rect.size.x
	var row_gap := get_settings_row_gap()
	draw_rect(panel_rect, Color(0.065, 0.073, 0.10, 0.96))
	draw_rect(panel_rect, Color(1.0, 1.0, 1.0, 0.10), false, 1.0)

	for i in range(get_settings_item_count()):
		var row_rect := Rect2(panel_pos + Vector2(24.0, 124.0 + i * row_gap), Vector2(panel_width - 48.0, 44.0))
		if i == settings_index:
			draw_rect(row_rect, Color(0.12, 0.16, 0.18, 0.96))
			draw_rect(row_rect, Color(0.32, 1.00, 0.76, 0.80), false, 2.0)
		elif i % 2 == 0:
			draw_rect(row_rect, Color(1.0, 1.0, 1.0, 0.025))

func draw_lanes() -> void:
	if lane_centers.size() < current_lane_count:
		return

	var now := Time.get_ticks_msec() / 1000.0
	for i in range(current_lane_count):
		var x := float(lane_centers[i]) - lane_width * 0.5
		var lane_rect := Rect2(Vector2(x, spawn_y - 26.0), Vector2(lane_width, hit_y - spawn_y + 112.0))
		var flash := 1.0 if bool(lane_pressed[i]) else clampf((float(lane_flash_until[i]) - now) / 0.14, 0.0, 1.0)
		var base_color := Color(0.08, 0.09, 0.12, 0.92)
		draw_rect(lane_rect, base_color)
		if flash > 0.0:
			var glow_top := lane_rect.position.y + lane_rect.size.y * 0.33
			var glow_height := lane_rect.end.y - glow_top
			var segment_count := 12
			for segment in range(segment_count):
				var start_ratio := float(segment) / float(segment_count)
				var end_ratio := float(segment + 1) / float(segment_count)
				var y0 := glow_top + glow_height * start_ratio
				var y1 := glow_top + glow_height * end_ratio
				var strength := pow(end_ratio, 2.4)
				var alpha := 0.23 * flash * strength
				draw_rect(
					Rect2(Vector2(lane_rect.position.x, y0), Vector2(lane_rect.size.x, y1 - y0 + 1.0)),
					Color(0.68, 1.00, 0.78, alpha)
				)
		draw_rect(lane_rect, Color(1.0, 1.0, 1.0, 0.08), false, 1.0)

		var line_left := float(lane_centers[i]) - lane_width * 0.5 + 5.0
		var line_right := float(lane_centers[i]) + lane_width * 0.5 - 5.0
		if flash > 0.0:
			draw_line(Vector2(line_left, hit_y), Vector2(line_right, hit_y), Color(0.68, 1.00, 0.78, 0.32 * flash), 8.0)
		draw_line(Vector2(line_left, hit_y), Vector2(line_right, hit_y), get_lane_color(i), 3.0)

	var rail_y := hit_y + 67.0
	draw_line(Vector2(lane_centers[0] - lane_width * 0.5, rail_y), Vector2(lane_centers[current_lane_count - 1] + lane_width * 0.5, rail_y), Color(1.0, 1.0, 1.0, 0.12), 2.0)
	if state == GameState.CHART_RECORDING and chart_tool_calibrating:
		draw_chart_tool_calibration_cue()

func draw_pause_menu(size: Vector2) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.0, 0.0, 0.46))
	var panel_rect := get_pause_panel_rect(size)
	draw_rect(panel_rect, Color(0.055, 0.064, 0.088, 0.96))
	draw_rect(panel_rect, Color(1.0, 1.0, 1.0, 0.11), false, 1.0)
	for i in range(pause_button_rects.size()):
		var rect: Rect2 = pause_button_rects[i]
		if i == pause_menu_index:
			draw_rect(rect, Color(0.12, 0.16, 0.18, 0.96))
			draw_rect(rect, Color(0.32, 1.00, 0.76, 0.82), false, 2.0)
		else:
			draw_rect(rect, Color(1.0, 1.0, 1.0, 0.035))
			draw_rect(rect, Color(1.0, 1.0, 1.0, 0.09), false, 1.0)

func draw_chart_editor_screen(_size: Vector2) -> void:
	if lane_centers.size() < current_lane_count:
		return

	var pixels_per_second := get_editor_pixels_per_second()
	var left := float(lane_centers[0]) - lane_width * 0.5
	var right := float(lane_centers[current_lane_count - 1]) + lane_width * 0.5
	var editor_top := spawn_y - 18.0
	var editor_bottom := hit_y + 84.0

	for i in range(current_lane_count):
		var x := float(lane_centers[i]) - lane_width * 0.5
		var lane_rect := Rect2(Vector2(x, editor_top), Vector2(lane_width, editor_bottom - editor_top))
		draw_rect(lane_rect, Color(0.08, 0.09, 0.12, 0.92))
		draw_rect(lane_rect, Color(1.0, 1.0, 1.0, 0.08), false, 1.0)

	draw_editor_toolbar()

	var beat_seconds: float = 60.0 / maxf(1.0, editor_bpm)
	var snap_seconds: float = get_editor_snap_seconds()
	var grid_start: float = floor(maxf(0.0, editor_current_time - 1.0) / snap_seconds) * snap_seconds
	var grid_end: float = editor_current_time + editor_view_seconds
	var grid_time: float = grid_start
	while grid_time <= grid_end:
		var y: float = hit_y - (grid_time - editor_current_time) * pixels_per_second
		if y >= editor_top and y <= editor_bottom:
			var beat_index: int = int(round(grid_time / beat_seconds))
			var is_beat: bool = absf(grid_time - float(beat_index) * beat_seconds) < snap_seconds * 0.35
			var is_measure := is_beat and beat_index % 4 == 0
			var color := Color(1.0, 1.0, 1.0, 0.075)
			var width: float = 1.0
			if is_measure:
				color = Color(0.98, 0.78, 0.24, 0.36)
				width = 3.0
			elif is_beat:
				color = Color(0.50, 0.78, 1.00, 0.22)
				width = 2.0
			draw_line(Vector2(left, y), Vector2(right, y), color, width)
		grid_time += snap_seconds

	draw_line(Vector2(left, hit_y), Vector2(right, hit_y), Color(0.32, 1.00, 0.76, 0.92), 3.0)

	for i in range(editor_notes.size()):
		var note_data: Dictionary = editor_notes[i]
		draw_editor_note(note_data, i == editor_selected_note_index, pixels_per_second)

	if editor_dragging and editor_drag_lane >= 0:
		var preview_time := get_editor_time_at_position(get_viewport().get_mouse_position())
		var preview_note := {
			"time": minf(editor_drag_start_time, preview_time),
			"end_time": maxf(editor_drag_start_time, preview_time),
			"lane": editor_drag_lane,
			"type": "hold",
		}
		draw_editor_note(preview_note, true, pixels_per_second)

	var rail_y := hit_y + 67.0
	draw_line(Vector2(left, rail_y), Vector2(right, rail_y), Color(1.0, 1.0, 1.0, 0.12), 2.0)

func draw_editor_toolbar() -> void:
	draw_rect(editor_test_button_rect, Color(0.11, 0.16, 0.18, 0.94))
	draw_rect(editor_test_button_rect, Color(0.50, 0.78, 1.00, 0.62), false, 2.0)
	var exit_fill := Color(0.30, 0.10, 0.12, 0.96) if editor_exit_confirm else Color(0.11, 0.16, 0.18, 0.94)
	var exit_border := Color(1.00, 0.42, 0.42, 0.96) if editor_exit_confirm else Color(1.0, 1.0, 1.0, 0.18)
	draw_rect(editor_exit_button_rect, exit_fill)
	draw_rect(editor_exit_button_rect, exit_border, false, 2.0)
	for i in range(editor_tool_button_rects.size()):
		var rect: Rect2 = editor_tool_button_rects[i]
		var enabled := true
		if i == 12:
			enabled = not editor_undo_stack.is_empty()
		elif i == 13:
			enabled = not editor_redo_stack.is_empty()
		var fill := Color(0.11, 0.16, 0.18, 0.94) if enabled else Color(0.055, 0.062, 0.085, 0.88)
		var border := Color(0.32, 1.00, 0.76, 0.55) if enabled else Color(1.0, 1.0, 1.0, 0.12)
		if i == 1 and enabled:
			fill = Color(0.24, 0.68, 0.53, 0.96)
			border = Color(0.85, 1.00, 0.93, 0.82)
		draw_rect(rect, fill)
		draw_rect(rect, border, false, 2.0 if enabled else 1.0)

func draw_editor_note(note_data: Dictionary, selected: bool, pixels_per_second: float) -> void:
	var lane := int(note_data.get("lane", -1))
	if lane < 0 or lane >= current_lane_count:
		return
	var start_time := float(note_data.get("time", 0.0))
	var end_time := float(note_data.get("end_time", start_time))
	var y := hit_y - (start_time - editor_current_time) * pixels_per_second
	var end_y := hit_y - (end_time - editor_current_time) * pixels_per_second
	if maxf(y, end_y) < spawn_y - 80.0 or minf(y, end_y) > hit_y + 110.0:
		return

	var note_width := lane_width * 0.82
	var x := float(lane_centers[lane]) - note_width * 0.5
	var color := get_lane_color(lane)
	if selected:
		color = Color(0.32, 1.00, 0.76)
	if end_time - start_time > HOLD_MIN_DURATION:
		var top_y := minf(y, end_y)
		var height := maxf(18.0, absf(end_y - y))
		var hold_rect := Rect2(Vector2(x, top_y - 9.0), Vector2(note_width, height + 18.0))
		draw_rect(hold_rect, Color(color.r, color.g, color.b, 0.42))
		draw_rect(hold_rect, color, false, 2.0 if not selected else 3.0)
	else:
		var note_rect := Rect2(Vector2(x, y - 13.0), Vector2(note_width, 26.0))
		draw_rect(note_rect, Color(color.r, color.g, color.b, 0.88))
		draw_rect(note_rect, Color(1.0, 1.0, 1.0, 0.55), false, 1.0)

func draw_chart_tool_calibration_cue() -> void:
	if lane_centers.size() < current_lane_count:
		return
	var now := Time.get_ticks_msec() / 1000.0
	var cue_y := hit_y - (chart_tool_calibration_target_time - now) * note_speed
	cue_y = clampf(cue_y, spawn_y, hit_y)
	var left := float(lane_centers[0]) - lane_width * 0.5
	var right := float(lane_centers[current_lane_count - 1]) + lane_width * 0.5
	var cue_rect := Rect2(Vector2(left, cue_y - 14.0), Vector2(right - left, 28.0))
	draw_rect(cue_rect, Color(0.98, 0.78, 0.24, 0.86))
	draw_rect(cue_rect, Color(1.0, 0.96, 0.72, 1.0), false, 3.0)
	for i in range(current_lane_count):
		var lane_rect := Rect2(Vector2(float(lane_centers[i]) - lane_width * 0.36, cue_y - 18.0), Vector2(lane_width * 0.72, 36.0))
		draw_rect(lane_rect, get_lane_color(i), false, 2.0)

func draw_result_screen(size: Vector2) -> void:
	var stats_rect := get_result_stats_rect(size)
	draw_rect(stats_rect, Color(0.065, 0.073, 0.10, 0.96))
	draw_rect(stats_rect, Color(1.0, 1.0, 1.0, 0.10), false, 1.0)

	var plot_rect := get_result_plot_rect(size)
	draw_rect(plot_rect, Color(0.045, 0.052, 0.073, 0.96))
	draw_rect(plot_rect, Color(1.0, 1.0, 1.0, 0.13), false, 1.0)

	var center_y := plot_rect.position.y + plot_rect.size.y * 0.5
	var max_abs := get_result_plot_max_abs()
	var half_height := plot_rect.size.y * 0.44
	draw_rect(Rect2(plot_rect.position, Vector2(plot_rect.size.x, plot_rect.size.y * 0.5)), Color(1.00, 0.82, 0.24, 0.045))
	draw_rect(Rect2(Vector2(plot_rect.position.x, center_y), Vector2(plot_rect.size.x, plot_rect.size.y * 0.5)), Color(0.28, 0.52, 1.00, 0.045))

	var y_grid_values := [-max_abs, -max_abs * 0.5, 0.0, max_abs * 0.5, max_abs]
	for value in y_grid_values:
		var y := center_y + clampf(float(value) / max_abs, -1.0, 1.0) * half_height
		draw_line(Vector2(plot_rect.position.x, y), Vector2(plot_rect.end.x, y), Color(1.0, 1.0, 1.0, 0.055), 1.0)
	for i in range(6):
		var x := plot_rect.position.x + plot_rect.size.x * float(i) / 5.0
		draw_line(Vector2(x, plot_rect.position.y), Vector2(x, plot_rect.end.y), Color(1.0, 1.0, 1.0, 0.040), 1.0)

	draw_line(Vector2(plot_rect.position.x, center_y), Vector2(plot_rect.end.x, center_y), Color(0.96, 0.98, 1.0, 0.62), 2.0)

	var sample_count := timing_offsets_ms.size()
	if sample_count == 0:
		return

	var stats := get_timing_stats()
	var avg_ms := float(stats["avg"])
	var stddev_ms := float(stats["stddev"])

	var avg_y := center_y + clampf(avg_ms / max_abs, -1.0, 1.0) * half_height
	var std_high_y := center_y + clampf((avg_ms - stddev_ms) / max_abs, -1.0, 1.0) * half_height
	var std_low_y := center_y + clampf((avg_ms + stddev_ms) / max_abs, -1.0, 1.0) * half_height
	var std_rect_y := minf(std_high_y, std_low_y)
	var std_rect_height := maxf(2.0, absf(std_low_y - std_high_y))
	draw_rect(Rect2(Vector2(plot_rect.position.x, std_rect_y), Vector2(plot_rect.size.x, std_rect_height)), Color(0.32, 1.00, 0.76, 0.10))
	draw_line(Vector2(plot_rect.position.x, avg_y), Vector2(plot_rect.end.x, avg_y), Color(0.32, 1.00, 0.76, 0.72), 2.0)

	var point_radius := 3.3
	if sample_count > 900:
		point_radius = 1.8
	elif sample_count > 420:
		point_radius = 2.3

	for i in range(sample_count):
		var ms := float(timing_offsets_ms[i])
		var x := plot_rect.position.x + 18.0
		if sample_count > 1:
			x += (plot_rect.size.x - 36.0) * float(i) / float(sample_count - 1)
		else:
			x = plot_rect.position.x + plot_rect.size.x * 0.5

		var y := center_y + clampf(ms / max_abs, -1.0, 1.0) * half_height
		var point_color := Color(0.32, 1.00, 0.76, 0.82)
		if ms < -1.0:
			point_color = Color(1.00, 0.86, 0.18, 0.86)
		elif ms > 1.0:
			point_color = Color(0.28, 0.52, 1.00, 0.86)
		draw_circle(Vector2(x, y), point_radius, point_color)
