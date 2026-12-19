local mod = get_mod("havoc_tally")

mod._info = {
	title = "Havoc Tally",
	version = "0.5.0",
}

-- ############################################################
-- Constants
-- ############################################################

local SHARE_KEY = "havoc_tally" -- presence key shared between Havoc Tally users
-- Payload lesson (2026-11-12, mutual invisibility test): the presence transport
-- dropped the 3-part "h|t|f" payload. Only short digit-only values are proven;
-- True Level self-limits its share to 8 bytes. So: two keys, pure digits, <=6.
local SHARE_KEY_WINS = "havoc_tally_w"
local STAT_NAME = "havoc_missions" -- penance-tracked Havoc completion count
local STAT_TOTAL = "missions" -- total missions WON (no played-total stat exists)
-- mission_failed exists but is session-only (no_sync/team): never persisted,
-- so a lifetime winrate is NOT computable and is not displayed. The receiver
-- still parses 3-part payloads, but only to read 0.5.0-beta.1/2 peers.
local MAX_DIGITS = 6
local MARKER = "\xC2\xB7" -- middle dot, separates our segment from True Level output
local POLL_INTERVAL = 2

-- Which settings group controls each True Level surface (reference name).
-- Surfaces absent here (future True Level elements) fall through: always shown.
local SURFACE_GROUP = {
	nameplate = "in_mission",
	team_panel = "in_mission",
	social_menu = "social",
	inspect_player = "social",
	lobby = "party_lists",
	group_finder = "party_lists",
	end_view = "party_lists",
	inventory = "character",
	main_menu = "character",
}

-- Player-tracker mods that render their own info next to names (native widgets).
-- When one is enabled and defer is on, we stay silent on the screens it covers
-- (redundant info) and on narrow name rows (our own overflow), keeping only
-- roomy screens: lobby, nameplates, character screens.
local PEER_TRACKER_MODS = {
	"state_your_name",
}

local DEFER_HIDDEN_SURFACES = {
	team_panel = true,
	social_menu = true,
	inspect_player = true,
	group_finder = true,
	end_view = true,
}

local function _peer_tracker_active()
	for i = 1, #PEER_TRACKER_MODS do
		local peer = get_mod(PEER_TRACKER_MODS[i])

		if peer and peer:is_enabled() then
			return true
		end
	end

	return false
end


-- ############################################################
-- Logging. DMF re-formats message bodies: escape every %.
-- Errors are latched per tag so a per-frame failure logs once, never floods.
-- ############################################################

local _err_seen = {}

local function _fmt(fmt, ...)
	local msg = select("#", ...) > 0 and string.format(fmt, ...) or fmt

	return (msg:gsub("%%", "%%%%"))
end

local function _info(fmt, ...)
	mod:info(_fmt("[havoc_tally] " .. fmt, ...))
end

local function _try(tag, fn, ...)
	local ok, r1, r2, r3 = pcall(fn, ...)

	if not ok and not _err_seen[tag] then
		_err_seen[tag] = true
		mod:error(_fmt("[havoc_tally] %s error (latched): %s", tag, tostring(r1)))
	end

	return ok, r1, r2, r3
end

-- ############################################################
-- State
-- ############################################################

mod._shared = mod:persistent_table("shared") -- account_id -> {h,t,f}, received via presence
mod._self_count = nil -- havoc wins
mod._self_total = nil -- total wins
mod._pub_h = nil -- last havoc value pushed to presence ("" clears)
mod._pub_w = nil -- last total-wins value pushed to presence ("" clears)
mod._squad = {} -- account_id -> true, current squad (self + party/mission humans)
mod._tl_missing_logged = false

-- ############################################################
-- Local account / stat access
-- ############################################################

local function _local_account_id()
	local player = Managers.player and Managers.player:local_player_safe(1)

	return player and player:account_id()
end

local function _read_self_stats()
	local stats = Managers and Managers.stats

	if not (stats and stats.read_user_stat and stats.user_state) then
		return nil
	end

	local ok_state, state = pcall(stats.user_state, stats, 1)

	if not ok_state or state == nil or state == "pulling" or state == "pushing" then
		return nil
	end

	local function read(name)
		local ok_value, value = pcall(stats.read_user_stat, stats, 1, name)

		return ok_value and type(value) == "number" and value or nil
	end

	local havoc = read(STAT_NAME)

	if havoc == nil then
		return nil, nil, nil
	end

	return havoc, read(STAT_TOTAL)
end

local function _now()
	local time_manager = Managers.time

	return time_manager and time_manager:has_timer("main") and time_manager:time("main") or 0
end

-- ############################################################
-- Presence publish (same partial-update technique True Level uses)
-- ############################################################

local function _push_presence()
	local presence_manager = Managers.presence

	if presence_manager and type(presence_manager._update_my_presence) == "function" then
		pcall(presence_manager._update_my_presence, presence_manager, {
			[SHARE_KEY] = true,
			[SHARE_KEY_WINS] = true,
		})
	end
end

local function _publish(force_clear)
	local havoc = ""
	local wins = ""

	if not force_clear and mod:get("share_tally") and mod._self_count then
		if mod._self_count > 0 then
			havoc = tostring(mod._self_count)
		end

		if mod._self_total and mod._self_total > 0 then
			wins = tostring(math.min(mod._self_total, 999999))
		end
	end

	if havoc == "" and wins == "" and mod._pub_h == nil then
		return -- nothing published yet, nothing to clear
	end

	if havoc ~= mod._pub_h or wins ~= mod._pub_w then
		mod._pub_h = havoc
		mod._pub_w = wins

		_push_presence()
	end
end

mod:hook(CLASS.PresenceEntryMyself, "create_key_values", function(func, self, white_list)
	local key_values = func(self, white_list)

	if mod._pub_h ~= nil then
		if not white_list or white_list[SHARE_KEY] then
			key_values[SHARE_KEY] = mod._pub_h
		end

		if not white_list or white_list[SHARE_KEY_WINS] then
			key_values[SHARE_KEY_WINS] = mod._pub_w
		end
	end

	return key_values
end)

-- ############################################################
-- Presence receive
-- ############################################################

local _desync_true_level
_desync_true_level = function()
	local tl = get_mod("true_level")

	if tl and tl.desync_all then
		pcall(tl.desync_all)
	end
end

local _sample_h_logged = false
local _sample_w_logged = false

mod:hook_safe(CLASS.PresenceEntryImmaterium, "update_with", function(self, new_entry)
	local account_id = new_entry and new_entry.account_id

	if not account_id then
		return
	end

	local ok_h, raw_h = pcall(self._key_value_string, self, SHARE_KEY)
	local ok_w, raw_w = pcall(self._key_value_string, self, SHARE_KEY_WINS)

	if not (ok_h or ok_w) then
		return
	end

	-- one-shot diagnostics: capture the first raw sample of each key
	if ok_h and type(raw_h) == "string" and raw_h ~= "" and not _sample_h_logged then
		_sample_h_logged = true
		_info("presence sample havoc: len=%s raw=%s", tostring(#raw_h), raw_h)
	end

	if ok_w and type(raw_w) == "string" and raw_w ~= "" and not _sample_w_logged then
		_sample_w_logged = true
		_info("presence sample wins: len=%s raw=%s", tostring(#raw_w), raw_w)
	end

	local h, legacy_t

	if type(raw_h) == "string" and #raw_h <= 20 and raw_h:match("^[%d|]+$") then
		local h3, t3 = raw_h:match("^(%d+)|(%d+)|%d+$") -- 0.5.0-beta.1/2 peers

		if h3 then
			h, legacy_t = tonumber(h3), tonumber(t3)
		elseif #raw_h <= MAX_DIGITS and raw_h:match("^%d+$") then
			h = tonumber(raw_h) -- 0.3.x/0.4.x peers
		end
	end

	local w

	if type(raw_w) == "string" and #raw_w <= MAX_DIGITS and raw_w:match("^%d+$") then
		w = tonumber(raw_w)
	end

	if h == nil and w == nil then
		local cleared = type(raw_h) == "string" and raw_h == "" and (type(raw_w) ~= "string" or raw_w == "")

		if cleared and mod._shared[account_id] ~= nil then
			mod._shared[account_id] = nil

			_desync_true_level()
		end

		return
	end

	local entry = {
		h = h,
		t = w or legacy_t,
	}
	local prev = mod._shared[account_id]
	local changed = not prev or prev.h ~= entry.h or prev.t ~= entry.t

	if changed then
		mod._shared[account_id] = entry

		_desync_true_level()
	end
end)

mod._stats_for = function(account_id)
	if not account_id then
		return nil
	end

	if account_id == _local_account_id() then
		if mod._self_count == nil then
			return nil
		end

		return {
			h = mod._self_count,
			t = mod._self_total,
		}
	end

	return mod._shared[account_id]
end

-- ############################################################
-- Display segment
-- ############################################################

local function _segment(stats, in_squad)
	local symbol = mod:get("tally_symbol")
	local hide_zero = mod:get("hide_zero")
	local parts = {}

	if mod:get("show_havoc_wins") and stats.h and (stats.h > 0 or not hide_zero) then
		parts[#parts + 1] = tostring(stats.h) .. (symbol and symbol ~= "" and (" " .. symbol) or "")
	end

	if in_squad then
		if mod:get("show_total_wins") and stats.t and stats.t > 0 then
			parts[#parts + 1] = tostring(stats.t)
		end

	end

	if #parts == 0 then
		return nil
	end

	local body = table.concat(parts, " ")
	local color_id = mod:get("tally_color")

	if color_id and color_id ~= "default" and Color[color_id] then
		local ok, c = pcall(Color[color_id], 255, true)

		if ok and c then
			body = string.format("\x7B#color(%s,%s,%s)\x7D%s\x7B#reset()\x7D", c[2], c[3], c[4], body)
		end
	end

	return body
end

-- Strip our previously appended segment from the tail of the first line,
-- so repeated renders never stack duplicates.
local _strip_tail
_strip_tail = function(text)
	local newline = string.find(text, "\n", 1, true)
	local line = newline and string.sub(text, 1, newline - 1) or text
	local rest = newline and string.sub(text, newline) or ""

	for _ = 1, 2 do
		local stripped = line:gsub("%s*" .. MARKER .. "%s*\x7B#color%(%d+,%d+,%d+%)\x7D%d+ ?[^%s\x7B]*\x7B#reset%(%)\x7D$", "")

		if stripped == line then
			stripped = line:gsub("%s*" .. MARKER .. "%s*%d+ ?[^%s\x7B]*$", "")
		end

		if stripped == line then
			break
		end

		line = stripped
	end

	return line .. rest
end

local _append_segment
_append_segment = function(text, body)
	local newline = string.find(text, "\n", 1, true)

	if newline then
		return string.sub(text, 1, newline - 1) .. " " .. MARKER .. " " .. body .. string.sub(text, newline)
	end

	return text .. " " .. MARKER .. " " .. body
end

mod._decorate = function(text, true_levels, reference)
	if type(text) ~= "string" or type(true_levels) ~= "table" then
		return text
	end

	local stats = mod._stats_for(true_levels.account_id)
	local clean = _strip_tail(text)
	local group = SURFACE_GROUP[reference]

	if group and not mod:get("show_" .. group) then
		return clean
	end

	if DEFER_HIDDEN_SURFACES[reference] and mod:get("defer_peers") and _peer_tracker_active() then
		return clean
	end

	if not stats then
		return clean
	end

	local account_id = true_levels.account_id
	local in_squad = account_id ~= nil and mod._squad[account_id] == true
	local body = _segment(stats, in_squad)

	if not body then
		return clean
	end

	return _append_segment(clean, body)
end

-- ############################################################
-- True Level integration
-- ############################################################

local function _install_true_level_hook()
	local tl = get_mod("true_level")

	if not tl then
		if not mod._tl_missing_logged then
			mod._tl_missing_logged = true
			_info("True Level not found; display disabled")
		end

		return
	end

	mod:hook(tl, "replace_level", function(func, text, true_levels, reference, need_adding)
		local result = func(text, true_levels, reference, need_adding)
		local ok, decorated = _try("decorate", mod._decorate, result, true_levels, reference)

		return ok and decorated or result
	end)

	_info("True Level detected; tally attached")
end

mod.on_all_mods_loaded = function()
	_install_true_level_hook()
	_publish(false)
end

-- ############################################################
-- Lifecycle
-- ############################################################

local _poll_countdown = 0

-- Squad = self + current party (hub) + human mission squad. Hub bystanders
-- are deliberately excluded: extra numbers are for teammates only.
local _refresh_squad
_refresh_squad = function()
	table.clear(mod._squad)

	local self_id = _local_account_id()

	if self_id then
		mod._squad[self_id] = true
	end

	local ok_mode, in_hub = pcall(function()
		local gmm = Managers.state and Managers.state.game_mode

		return gmm and gmm.game_mode_name and gmm:game_mode_name() == "hub"
	end)

	if not (ok_mode and in_hub) then
		local ok, players = pcall(function()
			local pm = Managers.player

			return pm and pm:players()
		end)

		if ok and type(players) == "table" then
			for _, player in pairs(players) do
				local ok_id, id = pcall(player.account_id, player)

				if ok_id and id and math.is_uuid(id) then
					mod._squad[id] = true
				end
			end
		end
	end

	local ok_party, members = pcall(function()
		local pi = Managers.party_immaterium

		return pi and pi:all_members()
	end)

	if ok_party and type(members) == "table" then
		for i = 1, #members do
			local ok_id, id = pcall(function()
				local m = members[i]

				return m and m.account_id and m:account_id()
			end)

			if ok_id and id and math.is_uuid(id) then
				mod._squad[id] = true
			end
		end
	end
end

mod.update = function(dt)
	_poll_countdown = _poll_countdown - dt

	if _poll_countdown > 0 then
		return
	end

	_poll_countdown = POLL_INTERVAL

	local ok, havoc, total = _try("poll", _read_self_stats)

	if ok and havoc ~= nil then
		local changed = havoc ~= mod._self_count or total ~= mod._self_total

		if changed then
			mod._self_count = havoc
			mod._self_total = total

			_publish(false)
		end
	end

	_try("squad", _refresh_squad)
end

mod.on_game_state_changed = function(status, state_name)
	if state_name == "StateGameplay" then
		_poll_countdown = 0
	end
end

mod.on_enabled = function()
	_publish(false)
end

mod.on_disabled = function()
	_publish(true)
end

mod.on_setting_changed = function(id)
	if id == "share_tally" then
		_publish(not mod:get("share_tally"))
	end

	-- True Level surfaces only re-render when desynced; without this poke,
	-- our display settings appear to do nothing until the screen rebuilds.
	_desync_true_level()
end

mod:info("Havoc Tally " .. mod._info.version .. " loaded")
