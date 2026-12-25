extends GutTest

const LOOPBACK_PORT: int = 34691


func test_encode_decode_and_ignore_malformed_packets() -> void:
	var packet := LanDiscovery.encode("Hôte", 24680, 2, 8)
	assert_eq(packet, "projet-kart|%d|Hôte|24680|2/8" % NetLobby.PROTOCOL)
	assert_eq(LanDiscovery.decode(packet), {"name": "Hôte", "port": 24680, "players": 2, "maximum": 8})
	for invalid: String in ["", "other|%d|Hôte|24680|2/8", "projet-kart|5|Hôte|24680|2/8",
			"projet-kart|%d||24680|2/8", "projet-kart|%d|Hôte|0|2/8", "projet-kart|%d|Hôte|abc|2/8",
			"projet-kart|%d|Hôte|24680|2", "projet-kart|%d|Hôte|24680|3/2", "projet-kart|%d|Hôte|24680|2/9"]:
		if "%d" in invalid:
			invalid = invalid % NetLobby.PROTOCOL
		assert_eq(LanDiscovery.decode(invalid), {}, invalid)


func test_a_new_announcement_refreshes_the_expiration() -> void:
	var listener := LanDiscovery.new()
	add_child_autofree(listener)
	var packet := LanDiscovery.encode("Hôte", 24680, 2, 8)
	assert_true(listener._remember(packet, "192.168.0.2", 0))
	assert_false(listener._remember(packet, "192.168.0.2", 1000), "same content, newer timestamp")
	assert_false(listener._remember("malformed", "192.168.0.2", 2000))
	assert_false(listener._expire(3999))
	assert_eq(listener.sessions().size(), 1)
	assert_true(listener._expire(4000))
	assert_true(listener.sessions().is_empty())


func test_receives_a_real_announcement_and_uses_the_packet_address() -> void:
	var listener := LanDiscovery.new()
	var host := LanDiscovery.new()
	add_child_autofree(listener)
	add_child_autofree(host)
	var error := listener.listen(LOOPBACK_PORT)
	assert_eq(error, OK, "bind UDP on the local test port")
	if error != OK:
		return
	assert_eq(host.announce("Hôte", NetLobby.GAME_PORT, 2, 8, "127.0.0.1", LOOPBACK_PORT), OK)
	var found: bool = await wait_until(func() -> bool: return not listener.sessions().is_empty(), 6.0)
	assert_true(found, "a UDP packet went through loopback")
	if found:
		assert_eq(listener.sessions()[0]["address"], "127.0.0.1")
		assert_eq(listener.sessions()[0]["port"], NetLobby.GAME_PORT)


func test_each_local_network_gets_its_own_broadcast_real_one_first() -> void:
	# The desktop PC of 29/11: a VirtualBox card took the limited broadcast.
	var local := PackedStringArray(["fe80:0:0:0:1:2:3:4", "192.168.56.1", "127.0.0.1",
			"2001:db8:18d2:b600:7005:17c4:5436:2907", "192.168.1.10", "169.254.3.4", "172.20.0.1"])
	assert_eq(LanDiscovery.lan_addresses(local), PackedStringArray(["192.168.1.10", "192.168.56.1", "172.20.0.1"]))
	assert_eq(LanDiscovery.broadcast_targets(local), PackedStringArray(["255.255.255.255", "192.168.1.255",
			"192.168.56.255", "172.20.0.255"]))
	assert_eq(LanDiscovery.broadcast_targets(PackedStringArray(["10.0.0.5", "10.0.0.6"])),
			PackedStringArray(["255.255.255.255", "10.0.0.255"]))


func test_the_host_shows_the_likeliest_address_first() -> void:
	assert_eq(LobbyScreen.address_text(PackedStringArray(["192.168.1.10", "192.168.56.1"])),
			"Adresse IP locale · 192.168.1.10   (autres : 192.168.56.1)")
	assert_eq(LobbyScreen.address_text(PackedStringArray(["192.168.1.10"])), "Adresse IP locale · 192.168.1.10")
	assert_eq(LobbyScreen.address_text(PackedStringArray()), "Adresse IP locale · indisponible")
