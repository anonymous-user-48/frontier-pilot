class_name EosConfig
extends RefCounted
## Epic Online Services credentials for Frontier Pilot (test copy).
##
## HOW TO FILL THESE IN: create the product in the Epic Developer
## Portal (see eos-test/EOS_NOTES.md for the walkthrough), then paste
## the five values below, replacing the PASTE_... placeholders.
## Also paste CLIENT_ID into the Android export preset option
## "epic_online_services/client_id" in export_presets.cfg.
##
## Until then is_configured() is false: the online buttons show
## "not set up yet" and no EOS login is attempted. LAN/IP play is
## unaffected.
##
## Note: like every EOS game, these client credentials ship inside
## the APK and can be read out of it. That is expected; the client
## policy in the portal must only allow what the game needs
## (Connect anonymous login + Lobby + P2P). Never put a dedicated
## server / trusted-server client here.

const PRODUCT_NAME := "Frontier Pilot"
const PRODUCT_VERSION := "0.1.23"

const PRODUCT_ID := "168ab2253e4c422cb10ff13d46f3db0e"
const SANDBOX_ID := "774ea595a69140dc91ede658b2ab2e9f"
const DEPLOYMENT_ID := "adb360bef66f48afa198fb747e2dba5a"
const CLIENT_ID := "xyza7891vfEQqiVTMdpI68uQr8azBsAg"
const CLIENT_SECRET := "PASTE_CLIENT_SECRET_HERE"

# We pick this ourselves (64 hex chars). EOS encrypts cloud saves
# with it; keep it the same for every release. Generated for this
# project 2026-12-18; do not regenerate once players have saves.
const ENCRYPTION_KEY := "a72d10ca5b068e8272ba3722d06ab03c567a25bce0d075bd7a62ecac3869832a"

# Lobby identity. GAME_VERSION is the version gate: players whose
# build has a different value cannot join each other's lobbies.
# Bump it whenever the multiplayer protocol (RPCs) changes.
const GAME_ID := "frontier-pilot"
const GAME_VERSION := "fp-eos-12"
const BUCKET_ID := "frontier-pilot"
const SOCKET_NAME := "FrontierPilot"

# Gauntlet global leaderboard (Epic Developer Portal definitions,
# see eos-test/EOS_NOTES.md "Gauntlet leaderboard setup"):
# stat GAUNTLET_TIME_MS (aggregation MIN, integer milliseconds) +
# leaderboard GAUNTLET_BEST_TIME on that stat (aggregation MIN,
# sort ascending, never expire). Until those exist in the portal
# the game shows the local personal best and a "not set up yet"
# message instead of failing.
const GAUNTLET_LEADERBOARD_ID := "GAUNTLET_BEST_TIME"
const GAUNTLET_STAT_NAME := "GAUNTLET_TIME_MS"
# Gauntlet RAW time (clock only, no +2s target penalties): stat
# GAUNTLET_RAW_TIME_MS (aggregation MIN) + leaderboard
# GAUNTLET_RAW_BEST_TIME (MIN, ascending, never expire). Create in
# portal like the final-time pair (EOS_NOTES.md); until then the
# raw section shows local raw PB + these names.
const GAUNTLET_RAW_LEADERBOARD_ID := "GAUNTLET_RAW_BEST_TIME"
const GAUNTLET_RAW_STAT_NAME := "GAUNTLET_RAW_TIME_MS"

# Pilot XP global leaderboard (Epic Developer Portal definitions,
# see eos-test/EOS_NOTES.md "Pilot XP leaderboard setup"):
# stat PLAYER_XP (aggregation MAX, integer lifetime XP, so EOS
# itself keeps each player's highest total) + leaderboard
# PLAYER_XP_LEADERBOARD on that stat (aggregation MAX, sort
# descending, never expire). Until those exist in the portal the
# game shows local level/XP and a "not set up yet" message.
const PLAYER_XP_STAT := "PLAYER_XP"
const PLAYER_LEADERBOARD_ID := "PLAYER_XP_LEADERBOARD"


static func is_configured() -> bool:
	for value in [PRODUCT_ID, SANDBOX_ID, DEPLOYMENT_ID, CLIENT_ID, CLIENT_SECRET]:
		if value.strip_edges() == "" or value.begins_with("PASTE_"):
			return false
	return true


static func make_credentials() -> HCredentials:
	var creds := HCredentials.new()
	creds.product_name = PRODUCT_NAME
	creds.product_version = PRODUCT_VERSION
	creds.product_id = PRODUCT_ID
	creds.sandbox_id = SANDBOX_ID
	creds.deployment_id = DEPLOYMENT_ID
	creds.client_id = CLIENT_ID
	creds.client_secret = CLIENT_SECRET
	creds.encryption_key = ENCRYPTION_KEY
	return creds
