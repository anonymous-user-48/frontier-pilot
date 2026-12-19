class_name FpAchievements
extends RefCounted
## Achievement catalogue (Logan 2026-12-19). Local unlocks are the
## source of truth on-device (settings["achievements"]); the EOS
## build also unlocks the same id via HAchievements once the
## definitions exist in the Epic Developer Portal (Achievements >
## Create achievement, id exactly as below — see EOS_NOTES.md).
## stat = counter key in settings["ach_stats"] (or a derived value
## main.gd supplies); goal = value needed. credits = reward paid
## once on unlock (earned currency only, no real money).

const ACHIEVEMENTS := [
	{"id": "first_blood", "name": "First Blood", "desc": "Score your first kill", "stat": "kills", "goal": 1, "credits": 50},
	{"id": "kills_100", "name": "Centurion", "desc": "Score 100 kills", "stat": "kills", "goal": 100, "credits": 200},
	{"id": "kills_1000", "name": "Frontier Legend", "desc": "Score 1,000 kills", "stat": "kills", "goal": 1000, "credits": 1000},
	{"id": "pvp_first", "name": "Pilot Down", "desc": "Kill a real player in multiplayer", "stat": "pvp_kills", "goal": 1, "credits": 100},
	{"id": "pvp_50", "name": "Ace Pilot", "desc": "Kill 50 real players", "stat": "pvp_kills", "goal": 50, "credits": 500},
	{"id": "matches_1", "name": "First Deployment", "desc": "Finish a match", "stat": "matches", "goal": 1, "credits": 50},
	{"id": "matches_25", "name": "Veteran", "desc": "Finish 25 matches", "stat": "matches", "goal": 25, "credits": 300},
	{"id": "level_5", "name": "Getting Warmed Up", "desc": "Reach pilot level 5", "stat": "level", "goal": 5, "credits": 150},
	{"id": "level_10", "name": "Seasoned Pilot", "desc": "Reach pilot level 10", "stat": "level", "goal": 10, "credits": 300},
	{"id": "level_25", "name": "Elite Pilot", "desc": "Reach pilot level 25", "stat": "level", "goal": 25, "credits": 750},
	{"id": "level_50", "name": "Max Pilot", "desc": "Reach pilot level 50", "stat": "level", "goal": 50, "credits": 2000},
	{"id": "burn_first", "name": "Burn Baby Burn", "desc": "Burn your first burn card", "stat": "burns", "goal": 1, "credits": 50},
	{"id": "burn_25", "name": "Card Shark", "desc": "Burn 25 burn cards", "stat": "burns", "goal": 25, "credits": 300},
	{"id": "deck_46", "name": "Full Deck", "desc": "Hold a full deck of 46 burn cards", "stat": "deck", "goal": 46, "credits": 400},
	{"id": "gauntlet_first", "name": "Certified", "desc": "Finish the Gauntlet", "stat": "gauntlet_finishes", "goal": 1, "credits": 100},
	{"id": "gauntlet_bronze", "name": "Bronze Pilot", "desc": "Earn Gauntlet bronze or better", "stat": "gauntlet_medal", "goal": 1, "credits": 150},
	{"id": "gauntlet_silver", "name": "Silver Pilot", "desc": "Earn Gauntlet silver or better", "stat": "gauntlet_medal", "goal": 2, "credits": 300},
	{"id": "gauntlet_gold", "name": "Gold Pilot", "desc": "Earn Gauntlet gold", "stat": "gauntlet_medal", "goal": 3, "credits": 750},
	{"id": "gauntlet_clean", "name": "Clean Sweep", "desc": "Finish the Gauntlet hitting every target", "stat": "gauntlet_clean", "goal": 1, "credits": 400},
	{"id": "gauntlet_10", "name": "Course Runner", "desc": "Finish the Gauntlet 10 times", "stat": "gauntlet_finishes", "goal": 10, "credits": 300},
	{"id": "online_first", "name": "Connected", "desc": "Play in an online (Epic) lobby", "stat": "online_matches", "goal": 1, "credits": 100},
	{"id": "account_linked", "name": "Recoverable", "desc": "Link an Epic account for email recovery", "stat": "account_linked", "goal": 1, "credits": 200},
	{"id": "credits_5000", "name": "High Roller", "desc": "Hold 5,000 credits at once", "stat": "credits", "goal": 5000, "credits": 250},
	{"id": "time_10h", "name": "Frontier Regular", "desc": "Play for 10 hours total", "stat": "play_hours", "goal": 10, "credits": 500},
]

static func by_id(id: String) -> Dictionary:
	for a in ACHIEVEMENTS:
		if String(a["id"]) == id:
			return a
	return {}

static func display_name(id: String) -> String:
	var a := by_id(id)
	return String(a.get("name", id))
