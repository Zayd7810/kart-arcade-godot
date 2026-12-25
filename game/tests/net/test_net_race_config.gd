extends GutTest


func _data() -> Dictionary:
	return {
		"protocol": NetLobby.PROTOCOL, "track_path": RaceSession.TRACKS[2].resource_path,
		"laps": 7, "item_preset": 1, "colour_boxes": true, "deck_model": 0,
		"slipstream": true, "bot_level": 2, "race_seed": 3982584129,
		"players": [
			{"peer_id": 1, "name": "Hôte", "character_path": RaceSession.CHARACTERS[1].resource_path,
				"kart_stats_path": RaceSession.KART_TYPES[0].resource_path, "decks": NetRaceConfig.empty_decks()},
			{"peer_id": 123, "name": "Invité", "character_path": RaceSession.CHARACTERS[2].resource_path,
				"kart_stats_path": RaceSession.KART_TYPES[1].resource_path, "decks": NetRaceConfig.empty_decks()},
		],
	}


func test_serialization_round_trip_keeps_grid_order_and_copies_players() -> void:
	var data := _data()
	var config := NetRaceConfig.from_dict(data)
	assert_not_null(config)
	if config == null:
		return
	assert_eq(config.to_dict(), data)
	var copy := config.to_dict()
	copy["players"][0]["name"] = "Autre"
	assert_eq(config.players[0]["name"], "Hôte")


func test_refuses_missing_fields_wrong_protocol_and_invalid_choices() -> void:
	for field: String in _data().keys():
		var data := _data()
		data.erase(field)
		assert_null(NetRaceConfig.from_dict(data), "Missing " + field)
	var data := _data()
	data["protocol"] = NetLobby.PROTOCOL + 1
	assert_null(NetRaceConfig.from_dict(data))
	data = _data()
	data["laps"] = 10
	assert_null(NetRaceConfig.from_dict(data))
	data = _data()
	data["players"][1].erase("kart_stats_path")
	assert_null(NetRaceConfig.from_dict(data))
	data = _data()
	data["players"][1]["character_path"] = "res://unlisted.tres"
	assert_null(NetRaceConfig.from_dict(data))
	data = _data()
	data["players"][1]["peer_id"] = 1
	assert_null(NetRaceConfig.from_dict(data))


func test_decks_round_trip_for_all_models_and_reject_invalid_resources() -> void:
	var data := _data()
	var decks := NetRaceConfig.empty_decks()
	var rules := RaceSession.ITEM_PRESETS[0]
	for model: int in decks.size():
		var deck := rules.ready_decks(model)[0]
		decks[model] = NetRaceConfig.deck_paths(deck, model)
		var restored := NetRaceConfig.read_deck(decks[model], model)
		assert_not_null(restored)
		if restored != null:
			assert_true(deck.matches(restored) if model == ItemRules.DeckModel.CLASSIC else deck.matches6(restored))
	data["players"][1]["decks"] = decks
	var config := NetRaceConfig.from_dict(data)
	assert_not_null(config)
	if config != null:
		assert_eq(config.to_dict(), data)
	var bad := decks[0]
	bad[0] = RaceSession.KART_TYPES[0].resource_path
	decks[0] = bad
	assert_null(NetRaceConfig.from_dict(data))
	bad[0] = bad[1]
	decks[0] = bad
	assert_null(NetRaceConfig.from_dict(data), "a defence item cannot occupy the attack slot")
