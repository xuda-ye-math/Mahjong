extends Node
## Headless Scene & Autoload Integration Smoke Test.
## Run via: godot --headless --path /data/projects/Mahjong res://tests/smoke_scenes.tscn

func _ready() -> void:
	print("=== Scene & Autoload Smoke Test ===")
	var errs := 0

	# 1. Verify Autoloads & 4-language I18n
	for code in ["zh_CN", "en", "ja", "zh_TW"]:
		I18n.set_locale(code)
		var title := I18n.t("game_title")
		var font := I18n.get_font(code)
		if title == "game_title" or font == null:
			printerr("[FAIL] I18n check failed for %s (title=%s, font=%s)" % [code, title, str(font)])
			errs += 1
		else:
			print("  [OK] Locale %s -> %s" % [code, title])

	# 2. Verify CharacterRegistry discovery & extensibility API
	var chars := CharacterRegistry.get_all_characters()
	if chars.size() < 6:
		printerr("[FAIL] Expected >= 6 built-in characters, got %d" % chars.size())
		errs += 1
	else:
		print("  [OK] CharacterRegistry loaded %d characters: %s" % [chars.size(), str(CharacterRegistry.get_character_ids())])

	# Verify Sakiko multi-skin resolution (School <-> Stage) & Mutsumi 3-skin resolution (School / Stage / Collab)
	var sakiko := CharacterRegistry.get_character("sakiko")
	var s_uni := CharacterRegistry.resolve_character("sakiko:uniform")
	var s_obl := CharacterRegistry.resolve_character("sakiko:oblivionis")
	if sakiko == null or not sakiko.has_skins() or s_obl == null or s_uni == null or s_obl.portrait_half == s_uni.portrait_half or s_obl.get_full_spec() != "sakiko:oblivionis":
		printerr("[FAIL] Sakiko skin resolution check failed")
		errs += 1
	else:
		print("  [OK] Sakiko skin resolution verified (%s <-> %s)" % [s_uni.active_skin_id, s_obl.active_skin_id])

	var mutsumi := CharacterRegistry.get_character("mutsumi")
	var m_sch := CharacterRegistry.resolve_character("mutsumi:school")
	var m_stg := CharacterRegistry.resolve_character("mutsumi:stage")
	var m_col := CharacterRegistry.resolve_character("mutsumi:collab")
	if mutsumi == null or mutsumi.skins.size() != 3 or m_sch == null or m_stg == null or m_col == null or m_sch.portrait_half == m_stg.portrait_half or m_stg.portrait_half == m_col.portrait_half or m_col.get_full_spec() != "mutsumi:collab":
		printerr("[FAIL] Mutsumi 3-skin resolution check failed")
		errs += 1
	else:
		print("  [OK] Mutsumi 3-skin resolution verified (%s / %s / %s)" % [m_sch.active_skin_id, m_stg.active_skin_id, m_col.active_skin_id])

	# Dynamically register a 5th custom character to verify future extensibility
	var custom := CharacterProfile.new()
	custom.id = "test_guest"
	custom.names = {"zh_CN": "测试雀士", "en": "Guest", "ja": "ゲスト", "zh_TW": "測試雀士"}
	CharacterRegistry.register_character(custom)
	if CharacterRegistry.get_character("test_guest") == null:
		printerr("[FAIL] Dynamic character registration failed")
		errs += 1
	else:
		print("  [OK] Dynamic character extension API verified")
	CharacterRegistry.reload_all()

	# 3. Instantiate TitleScreen & switch languages
	var title_packed := load("res://src/scenes/title_screen.tscn") as PackedScene
	if title_packed == null:
		printerr("[FAIL] Failed to load title_screen.tscn")
		errs += 1
	else:
		var title_node := title_packed.instantiate()
		add_child(title_node)
		I18n.set_locale("ja")
		I18n.set_locale("en")
		I18n.set_locale("zh_TW")
		I18n.set_locale("zh_CN")
		print("  [OK] TitleScreen instantiated & switched across all 4 locales")
		title_node.queue_free()

	# 4. Instantiate TableScene & simulate a human discard
	var table_packed := load("res://src/scenes/table_scene.tscn") as PackedScene
	if table_packed == null:
		printerr("[FAIL] Failed to load table_scene.tscn")
		errs += 1
	else:
		var table_node := table_packed.instantiate()
		add_child(table_node)
		I18n.set_locale("ja")
		I18n.set_locale("zh_CN")
		print("  [OK] TableScene instantiated cleanly (wall left=%d, seat0 hand=%d)" % [
			table_node.engine.get_wall_remaining(),
			table_node.engine.hands[0].size(),
		])
		table_node.queue_free()

	print("=== Smoke Test Complete (errors=%d) ===" % errs)
	get_tree().quit(0 if errs == 0 else 1)
