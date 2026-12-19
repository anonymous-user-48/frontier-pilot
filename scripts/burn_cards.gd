class_name BurnCards
extends RefCounted
## Burn card catalogue (Logan approved 2026-12-19: all Titanfall 1
## cards except Titan Salvage and the Amped Titan weapons).
## Amped cards 37-52 are OUR 16 guns. 31 Atlas = HMG card,
## 32 Ogre = Shield card, 33 Stryder = Smart Pistol card: specials
## are card-only now, burning the matching card grants the special
## for that life. Amped launchers (GL / RPG / Auto GL) reload AND
## shoot faster (Logan). One card burns per life, max 3 per match;
## deck/slots/pick logic lives in main.gd, effects in player.gd
## (apply_burn_card) + main.gd intel/AI ticks.
## Rarity: always-on tactical versions, Map Hack, Spectre Camo,
## instant-special Ogre/Stryder, Roll the Dice, amped heavies
## (Thunder/RPG/Auto GL) and the ex-Titan cards 53-56 are Rare.

const CARDS := [
	# --- Stealth / speed / tactical (1-6) ---
	{"id": "active_camo", "name": "Active Camo", "rare": false, "cat": "stealth", "desc": "Your tactical becomes a longer Cloak for this life."},
	{"id": "ghost_squad", "name": "Ghost Squad", "rare": true, "cat": "stealth", "desc": "Always-on Cloak this life, and you keep your tactical. Firing breaks cloak briefly."},
	{"id": "smuggled_stimulant", "name": "Smuggled Stimulant", "rare": false, "cat": "stealth", "desc": "Your tactical becomes a longer Stim for this life."},
	{"id": "adrenaline", "name": "Adrenaline Transfusion", "rare": true, "cat": "stealth", "desc": "Permanent Stim speed this life, and you keep your tactical."},
	{"id": "prosthetic_legs", "name": "Prosthetic Legs", "rare": false, "cat": "stealth", "desc": "+10% move, slide and wall-run speed this life."},
	{"id": "aural_implant", "name": "Aural Implant", "rare": false, "cat": "intel", "desc": "Your tactical becomes a long Pulse Blade sonar for this life."},
	# --- Intel (7-11) ---
	{"id": "echo_vision", "name": "Echo Vision", "rare": true, "cat": "intel", "desc": "Always-on radar pulse this life: enemy outlines through walls every 2s. You keep your tactical."},
	{"id": "packet_sniffer", "name": "Packet Sniffer", "rare": false, "cat": "intel", "desc": "Auto radar pulse reveals enemies through walls every 6s this life."},
	{"id": "satellite_uplink", "name": "Satellite Uplink", "rare": false, "cat": "intel", "desc": "All enemies flash as outlines through walls every 10s this life."},
	{"id": "map_hack", "name": "Map Hack", "rare": true, "cat": "intel", "desc": "Permanent through-wall enemy outlines this life."},
	{"id": "spider_sense", "name": "Spider Sense", "rare": false, "cat": "intel", "desc": "Audio beep + direction icon when an enemy is within 18m."},
	# --- AI / NPC (12-15) ---
	{"id": "conscription", "name": "Conscription", "rare": false, "cat": "ai", "desc": "Crimson AI within 25m turn friendly and fight for you this life."},
	{"id": "double_agent", "name": "Double Agent", "rare": false, "cat": "ai", "desc": "Enemy AI ignore you this life. Players still see you."},
	{"id": "wifi_virus", "name": "WiFi Virus", "rare": false, "cat": "ai", "desc": "Stalkers within 20m are auto-hacked and fight for you."},
	{"id": "spectre_camo", "name": "Spectre Camo", "rare": true, "cat": "ai", "desc": "You look like a crimson AI pilot with no nametag this life."},
	# --- Ordnance (16-19) ---
	{"id": "bottomless_frags", "name": "Bottomless Frags", "rare": false, "cat": "ordnance", "desc": "Infinite stronger frag grenades this life, short cooldown."},
	{"id": "shock_rocks", "name": "Shock Rocks", "rare": false, "cat": "ordnance", "desc": "Infinite Arc Stars this life."},
	{"id": "personal_alarm", "name": "Personal Alarm System", "rare": false, "cat": "ordnance", "desc": "Infinite proximity Arc Mines with a wider blast this life."},
	{"id": "surplus_satchel", "name": "Surplus Satchels", "rare": false, "cat": "ordnance", "desc": "Infinite remote-detonated satchel charges this life."},
	# --- Respawn / misc (20-22) ---
	{"id": "rematch", "name": "Rematch", "rare": false, "cat": "respawn", "desc": "Respawn where you died, with spawn protection."},
	{"id": "massive_payload", "name": "Massive Payload", "rare": false, "cat": "respawn", "desc": "You explode in a big blast when you die this life."},
	{"id": "super_charger", "name": "Super Charger", "rare": false, "cat": "respawn", "desc": "Special + tactical ready at spawn; cooldowns halved this life."},
	# --- XP / economy (23-26, 28-30; 27 Titan Salvage rejected) ---
	{"id": "fast_learner", "name": "Fast Learner", "rare": false, "cat": "economy", "desc": "Double XP this life."},
	{"id": "most_wanted", "name": "Most Wanted List", "rare": false, "cat": "economy", "desc": "Pilot kills pay bonus XP + credits and cut your cooldowns this life."},
	{"id": "thin_ranks", "name": "Thin the Ranks", "rare": false, "cat": "economy", "desc": "Crimson grunt kills pay bonus XP + credits this life."},
	{"id": "urban_renewal", "name": "Urban Renewal", "rare": false, "cat": "economy", "desc": "Stalker / Brute kills pay bonus XP + credits this life."},
	{"id": "outsource", "name": "Outsource", "rare": false, "cat": "economy", "desc": "Every kill pays bonus XP + credits this life."},
	{"id": "decisive_action", "name": "Decisive Action", "rare": false, "cat": "economy", "desc": "On burn: special ready now and tactical cooldown cleared."},
	{"id": "pull_rank", "name": "Pull Rank", "rare": false, "cat": "economy", "desc": "On burn: special + tactical ready, +500 credits, cooldowns halved this life."},
	# --- Instant-special cards (31-33; specials are card-only) ---
	{"id": "atlas_hmg", "name": "Atlas Refurb", "rare": false, "cat": "special", "desc": "M2 HMG special ready this life."},
	{"id": "ogre_shield", "name": "Reserve Ogre", "rare": true, "cat": "special", "desc": "Ballistic Shield special ready + bonus HP this life."},
	{"id": "stryder_smart", "name": "Spare Stryder", "rare": true, "cat": "special", "desc": "Smart Pistol special ready + a stim burst on spawn."},
	# --- Wild (34-36) ---
	{"id": "roll_dice", "name": "Roll the Dice", "rare": true, "cat": "wild", "desc": "A random card effect every 20s this life."},
	{"id": "select_card", "name": "Select a Burn Card", "rare": false, "cat": "wild", "desc": "Wild card: pick 1 of 3 random card effects when you burn it."},
	{"id": "stack_deck", "name": "Stack the Deck", "rare": false, "cat": "wild", "desc": "On burn: +250 credits and your next card pack is guaranteed a Rare."},
	# --- Amped weapons: our 16 guns (37-52) ---
	{"id": "amped_ar", "name": "Amped Assault Rifle", "rare": false, "cat": "amped", "desc": "Amped AR this life: +damage, 40rd mag, less spread."},
	{"id": "amped_smg", "name": "Amped SMG", "rare": false, "cat": "amped", "desc": "Amped SMG this life: +damage, faster reload, tighter hipfire."},
	{"id": "amped_gl", "name": "Amped Grenade Launcher", "rare": false, "cat": "amped", "desc": "Amped GL this life: bigger blast, 8rd drum, reloads and shoots faster."},
	{"id": "amped_pistol", "name": "Amped Pistol", "rare": false, "cat": "amped", "desc": "Amped Pistol this life: full-auto, 18rd mag."},
	{"id": "amped_lmg", "name": "Amped LMG", "rare": false, "cat": "amped", "desc": "Amped LMG this life: +damage, 150rd belt, no ADS move penalty."},
	{"id": "amped_revolver", "name": "Amped Revolver", "rare": false, "cat": "amped", "desc": "Amped Revolver this life: fan-fire double-action, 6rd cylinder."},
	{"id": "amped_shotgun", "name": "Amped Shotgun", "rare": false, "cat": "amped", "desc": "Amped Shotgun this life: fully automatic."},
	{"id": "amped_smart", "name": "Amped Smart Pistol", "rare": false, "cat": "amped", "desc": "Amped Smart Pistol this life: locks in 0.45s. Still 3 shots to kill a pilot."},
	{"id": "amped_sniper", "name": "Amped Double-Barrel Sniper", "rare": false, "cat": "amped", "desc": "Amped Sniper this life: sonar scope pulses while ADS, faster rechamber."},
	{"id": "amped_thunder", "name": "Amped Triple Action Thunder", "rare": true, "cat": "amped", "desc": "Amped Thunder this life: 2 shells loaded, faster reload."},
	{"id": "amped_burst", "name": "Amped Burst Pistol", "rare": false, "cat": "amped", "desc": "Amped Burst Pistol this life: 5-round burst, +damage."},
	{"id": "amped_ak", "name": "Amped AK Rifle", "rare": false, "cat": "amped", "desc": "Amped AK this life: +damage, less kick, 40rd mag."},
	{"id": "amped_hp_revolver", "name": "Amped High-Powered Revolver", "rare": false, "cat": "amped", "desc": "Amped HP Revolver this life: +damage vs AI, faster cocking, small explosive splash."},
	{"id": "amped_rpg", "name": "Amped RPG-7", "rare": true, "cat": "amped", "desc": "Amped RPG this life: faster rocket, bigger splash, reloads and shoots faster, +2 reserve rockets."},
	{"id": "amped_auto_gl", "name": "Amped Auto Grenade Launcher", "rare": true, "cat": "amped", "desc": "Amped Auto GL this life: magnetised grenades, reloads and shoots faster."},
	{"id": "amped_dmr", "name": "Amped DMR", "rare": false, "cat": "amped", "desc": "Amped DMR this life: sonar scope + faster fire rate."},
	# --- Ex-Titan cards mapped to our kit (53-56) ---
	{"id": "amped_awall", "name": "Amped A-Wall", "rare": true, "cat": "tactical", "desc": "Your A-Wall is bigger, amps shots x2 and lasts longer this life."},
	{"id": "amped_shield", "name": "Amped Shield", "rare": true, "cat": "tactical", "desc": "Your shield catches bullets and fires them back, with a bigger HP pool."},
	{"id": "amped_smoke", "name": "Amped Smoke", "rare": true, "cat": "tactical", "desc": "Your smoke damages and reveals enemies inside it this life."},
	{"id": "turbo_engine", "name": "Turbo Engine", "rare": true, "cat": "tactical", "desc": "Extra Booster Pack charge + faster stim recharge this life."},
]


static func by_id(id: String) -> Dictionary:
	for c in CARDS:
		if String(c["id"]) == id:
			return c
	return {}


static func ids() -> Array:
	var out: Array = []
	for c in CARDS:
		out.append(String(c["id"]))
	return out


static func is_rare(id: String) -> bool:
	var c := by_id(id)
	return bool(c.get("rare", false))


static func display_name(id: String) -> String:
	var c := by_id(id)
	return String(c.get("name", id))
