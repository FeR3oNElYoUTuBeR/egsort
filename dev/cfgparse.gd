extends SceneTree
func _init() -> void:
	_run()

# the exact shape the plugin emits for config/app: numbers as numbers, the prize
# table as a plain JSON string, the empty strings as empty strings
func _run() -> void:
	Ads._loaded = true
	Ads.enabled = false
	var m: Node = load("res://main.tscn").instantiate()
	get_root().add_child(m)
	await process_frame
	var payload := "{\"channel_url\": \"\", \"download_url\": \"\", \"maintenance\": false, \"maintenance_message\": \"\", \"season_end_at\": 0, \"prize_pool\": 10000, \"prize_table\": \"[1000,1000,1000,95,95,94,94,93,93,92,92,91,91,90,90,89,89,89,88,87,86,86,85,85,84,84,83,83,83,82,82,81,81,80,80,79,79,78,78,78,77,77,76,76,75,75,74,74,73,73,72,72,72,71,71,70,70,69,69,68,68,67,67,66,66,66,65,65,64,64,63,63,62,62,61,61,61,60,60,59,59,58,58,57,57,56,56,56,55,55,54,54,53,53,52,52,51,51,50,50]\", \"season_id\": \"s1\", \"withdraw_condition\": true, \"withdraw_days_per_band\": 30}"
	m._on_config_loaded(payload)
	print("PARSE table=", App.prize_table.size(), " sum=", App.prize_pool(), " pool=", App.prize_pool_declared, " ok=", App.prize_table_ok(), " season=", App.season_end, " maint=", App.maintenance, " channel=[", App.channel_url, "] condition=", App.condition_on(), " perband=", App.withdraw_days_per_band)
	print("FIRST ", App.prize_table.slice(0, 3))
	quit()
