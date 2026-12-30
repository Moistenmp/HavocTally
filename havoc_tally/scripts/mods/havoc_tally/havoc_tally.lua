local mod = get_mod("havoc_tally")

mod._info = {
	title = "Havoc Tally",
	version = "0.5.7",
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
local MARKER = string.char(194, 183) -- UTF-8 middle dot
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

mod._shared = {} -- account_id -> {h,t}, received via presence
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

-- True Account Level publishes "level:wins" and a separate mission count.
-- Neither half is required. Never cache the level or treat a blank as zero.
local function _tal_havoc(raw)
	if type(raw) ~= "string" or #raw > MAX_DIGITS * 2 + 1 then
		return nil
	end

	local level, wins = raw:match("^(%d*):(%d*)$")
	if level and #level <= MAX_DIGITS and #wins <= MAX_DIGITS then
		return tonumber(wins), wins == ""
	end
end

local function _count(raw)
	if type(raw) == "string" and #raw <= MAX_DIGITS and raw:match("^%d+$") then
		return tonumber(raw)
	end
end

local function _presence_string(entry, key)
	local ok, value = pcall(entry._key_value_string, entry, key)
	if ok and type(value) == "string" then
		return value
	end
end

-- An account may have more than one presence object during a transition.
-- Track only its latest owner, without retaining the game object.
local owners = setmetatable({}, { __mode = "v" })
local function _forget_peer(id)
	owners[id] = nil
	if mod._shared[id] then
		mod._shared[id] = nil
		_desync_true_level()
	end
end

mod:hook_safe(CLASS.PresenceEntryImmaterium, "destroy", function(self)
	local current = self._immaterium_entry
	local id = current and current.account_id
	if id and owners[id] == self then _forget_peer(id) end
end)

mod:hook_safe(CLASS.PresenceEntryImmaterium, "update_with", function(self, new_entry)
	local account_id = new_entry and new_entry.account_id

	if not account_id or account_id == "" then
		return
	end

	-- update_with ignores older packets. Only the installed snapshot is authoritative.
	local current = self._immaterium_entry
	if current and (current ~= new_entry or type(current.key_values) ~= "table") then return end
	if current and current.status == "OFFLINE" then
		_forget_peer(account_id)
		return
	end
	owners[account_id] = self
	local raw_h = _presence_string(self, SHARE_KEY)
	local raw_w = _presence_string(self, SHARE_KEY_WINS)

	-- one-shot diagnostics: capture the first raw sample of each key
	if raw_h and raw_h ~= "" and not _sample_h_logged then
		_sample_h_logged = true
		_info("presence sample havoc: len=%s raw=%s", tostring(#raw_h), raw_h)
	end

	if raw_w and raw_w ~= "" and not _sample_w_logged then
		_sample_w_logged = true
		_info("presence sample wins: len=%s raw=%s", tostring(#raw_w), raw_w)
	end

	-- Match True Level PR #133's precedence. This key is read-only here.
	local raw_tl = _presence_string(self, "true_level_havoc_win_count")
	local tl_count = _count(raw_tl) or _count(raw_h)
	local h, w = tl_count, _count(raw_w)
	if raw_h and #raw_h <= 20 then
		local h3, t3 = raw_h:match("^(%d+)|(%d+)|%d+$") -- 0.5.0-beta.1/2 peers
		if h3 then
			h, w = h or tonumber(h3), w or tonumber(t3)
		end
	end

	-- Prefer native counts independently. TAL uses "none" to withdraw a key.
	local cleared = current ~= nil or raw_h == "" or raw_w == "" or raw_tl == "none"
	if not h then
		local raw = _presence_string(self, "true_account_level")
		local wins, hidden = _tal_havoc(raw)
		h = wins
		cleared = cleared or hidden or raw == "none"
	end
	if not w then
		local raw = _presence_string(self, "true_account_level_missions")
		w = _count(raw)
		cleared = cleared or raw == "none"
	end

	if h == nil and w == nil then
		if cleared then _forget_peer(account_id) end

		return
	end

	local entry = {
		h = h,
		t = w,
		tl_readable = tl_count ~= nil,
	}
	local prev = mod._shared[account_id]
	local changed = not prev or prev.h ~= entry.h or prev.t ~= entry.t or prev.tl_readable ~= entry.tl_readable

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
			tl_readable = true,
			t = mod._self_total,
		}
	end

	return mod._shared[account_id]
end

-- ############################################################
-- Display segment
-- ############################################################

local function _tl_shows_wins(reference, account_id)
	local tl = get_mod("true_level")
	if not (tl and tl.get and type(reference) == "string") then return false end
	-- Old TL releases may reject unknown setting IDs.
	local ok, global = pcall(tl.get, tl, "enable_havoc_missions")
	if not ok or type(global) ~= "boolean" then return false end
	local resolved, mode = pcall(tl.get, tl, "enable_havoc_missions_" .. reference)
	if not resolved then return false end
	-- A TL display toggle alone does not guarantee a number has arrived.
	if type(tl._shared_numbers) == "table" then
		for _, number in ipairs(tl._shared_numbers) do
			if number.share_key == "true_level_havoc_win_count" then
				local value
				if number.account_id == account_id then
					value = number.local_value
				elseif number.shared then
					value = number.shared[account_id]
				end
				if type(value) ~= "number" or value <= 0 then return false end
				break
			end
		end
	end
	return mode == "on" or (mode == "use_global" and global)
end

local function _segment(stats, in_squad, reference, account_id)
	local symbol = mod:get("tally_symbol")
	local hide_zero = mod:get("hide_zero")
	local parts = {}

	local delegated = stats.tl_readable and stats.h and stats.h > 0 and _tl_shows_wins(reference, account_id)
	if not delegated and mod:get("show_havoc_wins") and stats.h and (stats.h > 0 or not hide_zero) then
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

-- True Level can use the same separator. Undo only exact first lines
-- previously produced by HT for this account, keeping a bounded history.
local rendered, history, cursor = {}, {}, 0
local function _append_segment(line, body, account_id)
	local output = line .. " " .. MARKER .. " " .. body
	local key = account_id .. "\0" .. output
	local previous = rendered[key]
	if not previous or previous.account ~= account_id or previous.line ~= line then
		cursor = cursor % 512 + 1
		local old = history[cursor]
		if old and rendered[old.key] == old then rendered[old.key] = nil end
		local entry = { key = key, line = line, account = account_id }
		history[cursor], rendered[key] = entry, entry
	end
	return output
end

mod._decorate = function(text, true_levels, reference)
	if type(text) ~= "string" or type(true_levels) ~= "table" then
		return text
	end

	local stats = mod._stats_for(true_levels.account_id)
	local newline = string.find(text, "\n", 1, true)
	local line = newline and text:sub(1, newline - 1) or text
	local rest = newline and text:sub(newline) or ""
	local previous = true_levels.account_id and rendered[true_levels.account_id .. "\0" .. line]
	if previous and previous.account == true_levels.account_id then line = previous.line end
	local clean = line .. rest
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
	local body = _segment(stats, in_squad, reference, account_id)

	if not body then
		return clean
	end

	return _append_segment(line, body, account_id) .. rest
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

-- Research tools live in HT. Keep probe state separate from presence and display.
local experiments
local commands_registered = false
local function create_experiments()
local active, epoch = false, 0
local commands = {}
local function command(name, description, run)
    commands[name] = {description=description, run=function(...)
        if active then return run(...) end
    end}
end
	-- No background polling, raw response dumps, other-player queries or presence writes.
	local pending, cooldown, sequence = nil, 0, 0
	local snapshots, slots, next_slot = {}, {}, 0
	local classes = { veteran=true, zealot=true, psyker=true, ogryn=true,
	    adamant=true, broker=true, cryptic=true, dauntless=true }

	local function report(msg)
	    mod:info("[HTR] " .. msg)
	    mod:echo("[HTR " .. mod._info.version .. "] " .. msg)
	end

	local function current()
	    if Managers.state.game_mode:game_mode_name() ~= "hub" then return end
	    local player = Managers.player:local_player_safe(1)
	    if not player then return end
	    local account, character, class = player:account_id(), player:character_id(), player:archetype_name()
	    if not math.is_uuid(account) or not math.is_uuid(character) or not classes[class] then return end
	    local stats = Managers.stats
	    local state = stats:user_state(1)
	    if state ~= "idle" and state ~= "tracking" then return end
	    -- User data can inherit team values; do not turn defaults into measured zeroes.
	    local user = stats._users and stats._users[1]
	    local data = user and user.data
	    local function read(key)
	        if type(data) ~= "table" or type(rawget) ~= "function" then return nil end
	        local value = rawget(data,key)
	        if type(value)=="number" and value >= 0 and value < 100000000 and value==math.floor(value) then
	            return value
	        end
	    end
	    return {account=account, character=character, class=class, h=read("havoc_missions"),
	        m=read("missions"), classWins=read("missions_"..class.."_2")}
	end

	local function display(value)
	    if value==nil then return "未知" end
	    return tostring(value)
	end

	local function delta(x,y)
	    if x == nil or y == nil then return "?" end
	    return string.format("%+d",x-y)
	end

	-- Unknown keys receive opaque, session-local labels. Never print arbitrary paths.
	local aliases, count = {}, 0
	local function label(key)
	    if key == "havoc_missions" or key == "missions" or key == "havoc_win_assisted" then return key end
	    if not aliases[key] then
	        count = count + 1
	        aliases[key] = "k" .. count
	    end
	    return aliases[key]
	end

	local function local_summary(req)
	    local stats = Managers.stats
	    mod:info("[HTR] "..req.class.." classAllWins="..display(req.classWins).." accountH="..display(req.h).." accountWins="..display(req.m))
	    mod:echo("[HTR "..mod._info.version.."] "..req.class.." 职业全模式胜场 "..display(req.classWins)
	        .." | 账号浩劫胜场 "..display(req.h).." | 账号总胜场 "..display(req.m))
	    -- These counters are distinct. Look for named intersections in the game's own cache only.
	    local user = stats._users and stats._users[1]
	    local function scan(data)
	        if type(data)~="table" or next(data)==nil then return "无数据" end
	        local hits=0
	        for k in pairs(data) do
	            if type(k)=="string" then
	                local path="_"..k:lower():gsub("[^%w]","_").."_"
	                if path:find("_havoc_",1,true) and path:find("_"..req.class.."_",1,true) then
	                    hits=hits+1
	                end
	            end
	        end
	        return hits==0 and "未匹配" or tostring(hits)
	    end
	    mod:info("[HTR] classHavoc=unverified namedKeys definitions=" .. scan(stats._definitions)
	        .. " cached=" .. scan(user and user.data))
	    mod:echo("[HTR] 当前职业浩劫胜场 未确认（不能从总数推算）")
	end

	-- Summarize only structural information. Never log paths or raw values.
	local function summarize(data)
	    local seen, roots = {}, {}
	    local nodes, depth, tables, numbers, strings, others = 0,0,0,0,0,0
	    local havoc, win, class, both, limited = 0,0,0,0,false
	    local function visit(v, level, h, w, c)
	        if nodes>=4096 or level>7 then limited=true return end
	        nodes=nodes+1
	        depth=math.max(depth,level)
	        local kind=type(v)
	        if kind=="table" then
	            if seen[v] then limited=true return end
	            seen[v]=true
	            tables=tables+1
	            for key,item in pairs(v) do
	                if nodes>=4096 then limited=true break end
	                local k=type(key)=="string" and key:sub(1,512):lower() or ""
	                if type(key)=="string" and #key>512 then limited=true end
	                if level==0 then roots[#roots+1]=type(item) end
	                local hasClass=c or k:find("archetype",1,true)~=nil
	                if not hasClass then
	                    for name in pairs(classes) do
	                        if k:find(name,1,true) then hasClass=true break end
	                    end
	                end
	                visit(item,level+1,h or k:find("havoc",1,true),w or k:find("win",1,true),hasClass)
	            end
	            return
	        end
	        if kind=="number" or (kind=="string" and #v<24 and tonumber(v)) then
	            numbers=numbers+1
	        elseif kind=="string" then strings=strings+1
	        else others=others+1 end
	        if h then havoc=havoc+1 end
	        if w then win=win+1 end
	        if c then class=class+1 end
	        if h and w then both=both+1 end
	    end
	    visit(data,0,false,false,false)
	    table.sort(roots)
	    mod:info("[HTR] shape roots="..table.concat(roots,",",1,math.min(#roots,8)).." depth="..depth
	        .." tables="..tables.." numericLeaves="..numbers.." textLeaves="..strings.." other="..others
	        .." limited="..tostring(limited))
	    mod:info("[HTR] pathHints havoc="..havoc.." win="..win.." class="..class.." havocAndWin="..both)
	    mod:echo("[HTR] 返回 "..#roots.." 个顶层字段，"..(tables>1 and "包含嵌套数据" or "已检查字段类型")
	        ..(limited and "（部分扫描）" or "").."。职业浩劫胜场仍待确认。")
	end

	local function inspect(req, data)
	    local now = current()
	    if not now or now.character ~= req.character or now.account ~= req.account or now.class ~= req.class
	        or now.h ~= req.h or now.m ~= req.m then
	        report("DISCARDED: character or stats changed. Run /htr again in hub.")
	        return
	    end
	    if type(data) ~= "table" then report("UNEXPECTED_RESPONSE") return end
	    if next(data)==nil then report("角色任务查询返回空表，胜场未知。") return end
	    summarize(data)
	    local key = req.account .. ":" .. req.character .. ":" .. req.class
	    if not slots[key] then next_slot = next_slot + 1 slots[key] = next_slot end
	    local old = snapshots[key]
	    local values, rows = {}, {}
	    local total, hits, changed, removed, numeric = 0,0,0,0,0
	    for path, value in pairs(data) do
	        total = total + 1
	        if type(path) == "string" then
	            local lower = path:lower()
	            local havoc = lower:find("havoc",1,true) ~= nil
	            local mission = lower:find("mission",1,true) ~= nil
	            if havoc then hits = hits + 1 end
	            if type(value) == "string" and value:match("^%d+$") then value=tonumber(value) end
	            if type(value) == "number" and value >= 0 and value < 100000000 and value == math.floor(value) then
	                numeric = numeric + 1
	                values[path] = value
	                local prev = old and old.values[path]
	                local diff = old and value ~= prev
	                if diff then changed = changed + 1 end
	                if havoc or diff or path == "missions" then
	                    local id = label(path)
	                    local kind = havoc and "havoc" or (mission and "mission" or "other")
	                    local rank = havoc and 1 or (mission and 2 or 3)
	                    local detail = (havoc or mission) and ("=" .. value .. " delta=" .. delta(value,prev))
	                        or (" delta=" .. (prev and (value == prev + 1 and "+1" or "other") or "new"))
	                    rows[#rows+1] = rank .. " " .. kind .. " " .. id .. detail
	                end
	            end
	        end
	    end
	    if old then
	        for path in pairs(old.values) do
	            if values[path] == nil then removed = removed + 1 end
	        end
	    end
	    table.sort(rows)
	    local prefix = "sample=" .. req.seq .. " C" .. slots[key] .. " " .. req.class
	    mod:info("[HTR] "..prefix .. " accountH=" .. display(req.h) .. " dH=" .. delta(req.h,old and old.h)
	        .. " accountWins=" .. display(req.m) .. " dW=" .. delta(req.m,old and old.m))
	    mod:info("[HTR] fields=" .. total .. " integers=" .. numeric .. " havocKeys=" .. hits
	        .. " changed=" .. changed .. " missing=" .. removed .. " details=" .. math.min(#rows,30))

	    for i=1,math.min(#rows,30) do
	        mod:info("[HTR] " .. prefix .. " " .. rows[i]:sub(3))
	    end
	    if numeric > 0 then
	        snapshots[key] = {h=req.h,m=req.m,values=values}
	    else
	        mod:info("[HTR] NO_TOP_LEVEL_COUNTERS")
	    end
	end

	local function reject(req, err)
	    if pending ~= req then return end
	    pending = nil
	    local status = type(err) == "table" and tonumber(err.status or err.status_code or err.code)
	    local message = type(err)=="table" and (err.message or err.body) or err
	    local hint = type(message)=="string" and message:find("Cannot GET",1,true) and " route_unavailable" or ""
	    local code = type(status) == "number" and status or "unknown"
	    if code == 429 then cooldown = 120 end
	    report("MISSION_READ_FAILED status=" .. code .. hint .. " (no automatic retry)")
	end

	command("htr", "Hub only: show local counters. No network request.", function()
	    local ok,req = pcall(current)
	    if not ok or not req then report("NOT_READY: wait in the hub.") return end
	    if not pcall(local_summary,req) then report("LOCAL_CACHE_UNAVAILABLE") end
	end)

	-- mission is the end-of-round typePath. Its availability for character stats is unconfirmed.
	command("htrmission", "Hub only: one read of your own character's mission statistics.", function(...)
	    if select("#",...) > 0 and select(1,...) ~= nil and select(1,...) ~= "" then
	        report("Usage: /htrmission") return
	    end
	    if pending then report("BUSY") return end
	    if cooldown > 0 then report("Wait " .. math.ceil(cooldown) .. "s") return end
	    local ok,req = pcall(current)
	    if not ok or not req then report("NOT_READY: wait in the hub.") return end
	    sequence = sequence + 1
	    req.seq, req.timeout = sequence, 30
	    pending, cooldown = req, 15
	    local started = pcall(function()
	        local api = Managers.backend.interfaces.characters
	        api:get_character_stats(req.account,req.character,"mission"):next(function(data)
	            if pending ~= req then return end
	            pending = nil
	            if not pcall(inspect,req,data) then report("INVALID_SAMPLE") end
	        end):catch(function(err) reject(req,err) end)
	    end)
	    if not started and pending == req then pending=nil report("REQUEST_START_FAILED") end
	end)

	-- Observe only data already delivered to this client. No account lookups,
	-- raw JSON retention, presence writes, or unverified numbers on the HUD.
	local profiles = {}
	do
		local channels, timer, warned
		local function reset()
			channels = {}
			for _, name in ipairs({"social", "sync"}) do
				channels[name] = {samples=0, absent=0, unknown=0, exact=0, candidates=0,
					limited=0, depth=0, nodes=0, size=0, failed=0, matches=0, conflicts=0, printed={},
					attempts=setmetatable({}, {__mode="k"}),
					seen=setmetatable({}, {__mode="k"})}
			end
			timer, warned = 0, {}
		end
		reset()
		profiles.reset = reset

		local function norm(k)
			if type(k) ~= "string" or #k > 64 then return "" end
			return (k:lower():gsub("[_%-]", ""))
		end
		local function integer(v)
			if type(v)=="string" and v:match("^%d+$") then v=tonumber(v) end
			if type(v)=="number" and v>=0 and v<100000000 and math.floor(v)==v then return v end
		end
		local contexts = {havoc=true, havocstats=true, havocstatistics=true, havocsummary=true}
		local counters = {wins=true, won=true, totalwins=true, missions=true, missionswon=true,
			completions=true, completed=true, victories=true, completedmissions=true}
		local labels = {character=true, progression=true, stats=true, statistics=true,
			commendations=true, achievements=true, account=true, profile=true, embedded=true,
			havoc=true, havocstats=true, havocstatistics=true, havocsummary=true, data=true}
		-- Unknown labels are masked only for display. Visit their children and
		-- compare integers even when neither the key nor the parent is known.
		local function scan(body, observer)
			local budget, hits, visited = 16384, {}, {}
			local limits = {depth=false, nodes=false}
			local function hit(path, kind, value)
				local n=integer(value)
				local signature=path.."/"..kind..":"..(n and "integer" or type(value))
				local prior=hits[signature]
				if prior and prior~=n then hits[signature]=true else hits[signature]=n or true end
			end
			local function visit(node, path, depth, havoc)
				if visited[node] then return end
				visited[node]=true
				local stat=node.stat or node.statName or node.stat_name or node.name or node.key or node.id
				local tagged=node.stat=="havoc_missions" or node.statName=="havoc_missions" or node.stat_name=="havoc_missions"
				if tagged then hit(path,"stat.havoc_missions",node.value)
				elseif norm(stat)=="havocmissions" then hit(path,"candidate",node.value) end
				for key,value in next,node do
					if budget<=0 then limits.nodes=true; return end
					budget=budget-1
					local k=norm(key)
					local exact=key=="havoc_missions" or (tagged and key=="value")
					local candidate=(havoc and counters[k]) or (k:find("havoc",1,true) and
						(k:find("win",1,true) or k:find("won",1,true) or k:find("complet",1,true)
						or k:find("victor",1,true) or k:find("mission",1,true) or k:find("clear",1,true)))
						or (norm(stat)=="havocmissions" and (k=="value" or k=="count" or k=="progress"))
					if key=="havoc_missions" then hit(path,"havoc_missions",value)
					elseif not exact and candidate then hit(path,"candidate",value) end
					local child
					if observer then
						child=observer(path,key,value,integer(value),exact,candidate)
					elseif type(value)=="table" then
						child=path.."/"..(labels[k] and k or (type(key)=="number" and "[]" or "*"))
					end
					if type(value)=="table" then
						if depth>=20 then limits.depth=true
						else visit(value,child,depth+1,havoc or contexts[k] or k:find("havoc",1,true)) end
					end
				end
			end
			visit(body,observer and "" or "root",1,false)
			return hits,limits
		end
		profiles.scan=scan
		local function status(name)
			local c=channels[name]
			return name.." samples="..c.samples.." noHT="..c.absent.." unknown="..c.unknown
				.." exact="..c.exact.." candidates="..c.candidates.." limited="..c.limited
				.." failed="..c.failed.." agree="..c.matches.." disagree="..c.conflicts..' depth='..c.depth..' nodes='..c.nodes..' size='..c.size
		end
		local function sample(name, source, raw, entry)
			local c=channels[name]
			if c.samples+c.failed+c.size>=128 or c.seen[source] or type(raw)~="string" or raw=="" then return end
			if #raw>524288 then
				c.seen[source]=true
				c.size=c.size+1
				c.limited=c.limited+1
				return
			end
			local ok,body=pcall(function() return cjson.decode(raw) end)
			if not ok or type(body)~="table" then
				c.failed=c.failed+1
				-- Sync JSON may still be arriving in chunks. Retry on later
				-- polling ticks only, never retain the raw data or request it.
				local tries=(c.attempts[source] or 0)+1
				c.attempts[source]=tries
				if name~="sync" or tries>=3 then c.seen[source]=true end
				if c.failed==1 then mod:info("[HTR] profile "..name.." decode failed") end
				return
			end
			c.attempts[source]=nil
			c.seen[source]=true
			if entry and not entry._immaterium_entry then entry=nil end
			local ht=entry and _presence_string(entry,SHARE_KEY)
			local reference=ht and _count(ht:match("^(%d+)|") or ht)
			local tal=entry and _tal_havoc(_presence_string(entry,"true_account_level"))
			local group=not entry and "unknown" or (reference and "ht" or (tal and "tal_only" or "no_share"))
			c.samples=c.samples+1
			if not entry then c.unknown=c.unknown+1 elseif not reference then c.absent=c.absent+1 end
			local hits,limits=scan(body)
			if limits.depth then c.depth=c.depth+1 end
			if limits.nodes then c.nodes=c.nodes+1 end
			if limits.depth or limits.nodes then c.limited=c.limited+1 end
			local exact, candidate = false,false
			for key,n in pairs(hits) do
				local strict=key:find("havoc_missions:integer",1,true) and type(n)=="number"
				if strict then
					exact=true
					local shared=reference or tal
					if shared then
						if n==shared then c.matches=c.matches+1 else c.conflicts=c.conflicts+1 end
					end
				else candidate=true end
				local signature=group.." "..key
				if not c.printed[signature] then
					c.printed[signature]=true
					mod:info("[HTR] profile field "..name.." "..signature)
				end
			end
			if exact then c.exact=c.exact+1 end
			if candidate then c.candidates=c.candidates+1 end
			if exact or candidate or c.samples==1 or c.samples%16==0 then mod:info("[HTR] profile "..status(name)) end
		end

		local function peers(name)
			local me=_local_account_id()
			if not me or not math.is_uuid(me) then return end
			local account=Managers.account
			if not account or account:user_has_restriction() or account:user_generated_content_restricted() then return end
			local cache=Managers.presence and Managers.presence._presences_by_account_id or {}
			local sync=Managers.profile_synchronization
			local client=name=="sync" and sync and sync:synchronizer_client()
			if client and channels.sync.samples+channels.sync.failed<128 then
				for _,player in pairs(Managers.player:human_players()) do
					if player.remote and player:is_human_controlled() then
						local id=player:account_id()
						local profile=player:profile()
						if id~=me and math.is_uuid(id) and profile and not channels.sync.seen[profile] then
							local ok,raw=pcall(client.player_profile_json,client,player:peer_id(),player:local_player_id())
							if ok and raw then
								sample("sync",profile,raw,cache[id])
								break
							end
						end
					end
				end
			end
			if name=="social" and channels.social.samples+channels.social.failed<128 then
				for id,entry in pairs(cache) do
					local payload=entry._immaterium_entry
					local field=payload and payload.key_values and payload.key_values.character_profile
					if id~=me and math.is_uuid(id) and payload and payload.account_id==id
						and type(field)=="table" and not channels.social.seen[field]
						and type(field.value)=="string" and field.value~="" then
						sample("social",field,field.value,entry)
						break
					end
				end
			end
		end
		profiles.tick=function(dt)
			timer=timer-dt
			if timer>0 then return end
			timer=0.5
			for name in pairs(channels) do
				if not pcall(peers,name) and not warned[name] then
					warned[name]=true
					mod:info("[HTR] profile source unavailable "..name)
				end
			end
		end
		command("htrprofiles","Show local profile probe coverage. No network requests.",function()
			report(status("social"))
			report(status("sync"))
		end)
	end

	local function tick(dt)
	    if not active then return end
	    profiles.tick(dt)
	    cooldown = math.max(0,cooldown-dt)
	    if pending then
	        pending.timeout = pending.timeout - dt
	        if pending.timeout <= 0 then
	            pending = nil
	            report("TIMEOUT: late results discarded.")
	        end
	    end
	end

	local function clear()
	    pending, snapshots, slots, aliases = nil, {}, {}, {}
	    count, next_slot = 0, 0
	end


	local classify=(function()
	-- Offline evidence checker. Input profile must be captured for this session.
	-- Returns only a classification and class. Never persists or contacts a service.
	local function valid(x) return type(x)=="string" and x~="" end
	return function(eor, profile)
	    if type(eor)~="table" or type(profile)~="table" or not valid(eor.sessionId)
	        or eor.sessionId=="NO_SESSION_ID" or eor.sessionId~=profile.session
	        or not valid(profile.account) or not valid(profile.character) or not valid(profile.class)
	        then return "unknown" end
	    local m=eor.mission
	    if type(m)~="table" or type(m.gameModeDetails)~="table" or m.gameModeDetails.type~="havoc" then
	        return "unknown"
	    end
	    local players=type(eor.team)=="table" and eor.team.participants
	    if type(players)~="table" then return "unknown" end
	    local me
	    for _,p in pairs(players) do
	        if type(p)=="table" and p.accountId==profile.account then
	            if me or p.characterId~=profile.character then return "unknown" end
	            me=p
	        end
	    end
	    if not me or type(me.sessionStatistics)~="table" then return "unknown" end
	    local win
	    for _,stat in pairs(me.sessionStatistics) do
	        if type(stat)=="table" and stat.typePath=="mission" then
	            if type(stat.sessionValue)~="table" or win~=nil then return "unknown" end
	            local key,value=next(stat.sessionValue)
	            if type(key)~="string" or value~=1 or next(stat.sessionValue,key) then return "unknown" end
	            for part in key:gmatch("[^|]+") do
	                if part:match("^win:") then
	                    if win~=nil or (part~="win:true" and part~="win:false") then return "unknown" end
	                    win=part=="win:true"
	                end
	            end
	            if win==nil then return "unknown" end
	        end
	    end
	    if win==nil or (m.win~=nil and m.win~=win) then return "unknown" end
	    return win and "won" or "lost",profile.class
	end

	end)()

	local probe=(function()
	-- Read-only diagnostic. Pass the native HavocService and one known status.
	-- Optional callbacks see rows in memory only. Never treat rows as wins.
	return function(service, status, limit, opts)
	    opts=opts or {}
	    assert(type(status)=="string" and status~="")
	    assert(type(limit)=="number" and limit>=1 and limit<=100 and limit%1==0)
	    local seen, pages={},{}
	    local report={pages=0,rows=0,orders=0,duplicates=0,fields={}}
	    local function finish(reason)
	        report.stop=reason
	        return report
	    end
	    local function visit(page)
	        if opts.valid and not opts.valid() then return finish("cancelled") end
	        if type(page)~="table" or type(page.items)~="table" or type(page.has_next)~="boolean" then
	            return finish("invalid")
	        end
	        if pages[page] then return finish("cycle") end
	        pages[page]=true
	        report.pages=report.pages+1
	        if opts.page then opts.page(page,report.pages) end
	        for _,row in ipairs(page.items) do
	            if type(row)~="table" then return finish("invalid") end
	            report.rows=report.rows+1
	            for _,key in ipairs({"orderId","rank","sessionId","gameplaySessionId","characterId","ownerId","win","result","participants","missionId","gameModeDetails"}) do
	                if row[key]~=nil then report.fields[key]=(report.fields[key] or 0)+1 end
	            end
	            if opts.row then opts.row(row) end
	            local id=row.orderId
	            if type(id)=="string" and id~="" then
	                if seen[id] then report.duplicates=report.duplicates+1
	                else seen[id]=true; report.orders=report.orders+1 end
	            end
	        end
	        if not page.has_next then return finish("end_of_status") end
	        if report.pages>=limit then return finish("page_limit") end
	        if type(page.next_page)~="function" or #page.items==0 then return finish("invalid") end
	        if opts.defer then return opts.defer(page.next_page,visit) end
	        return page.next_page():next(visit)
	    end
	    return service:history(status,opts.size or 2):next(visit):catch(function(e)
	        if opts.failed then opts.failed(e) end
	        return finish("error")
	    end)
	end

	end)()

	-- Bounded read-only history diagnostics. Never print identifiers or responses.
	local baseline, observation
	local function first(page)
	    local row=page and page.items and page.items[1]
	    if row and type(row.orderId)=="string" and tonumber(row.rank) then
	        return {id=row.orderId,rank=tonumber(row.rank)}
	    end
	end

	local function result(eor,account,sid)
	    if type(eor)~="table" or not eor.team or not eor.mission then return end
	    local me
	    for _,p in pairs(eor.team.participants or {}) do
	        if p.accountId==account then
	            if me then return end
	            me=p
	        end
	    end
	    if not me or not math.is_uuid(me.characterId) then return end
	    local state=classify(eor,{account=account,session=sid,character=me.characterId,class="unknown"})
	    if state~="won" and state~="lost" then return end
	    local owner=eor.mission.gameModeDetails.ownerId
	    local kind="unknown"
	    if type(owner)=="string" and math.is_uuid(owner) then kind=owner==account and "own" or "assist" end
	    return state,kind,me.characterId
	end

	local function observe(pm,account,history,orders,settings,own,played)
	    if pm._session_report_is_dummy or not baseline or baseline.account~=account.accountId then return end
	    local eor=pm._session_report.eor
	    local prev=baseline
	    baseline=nil
	    local head=first(history)
	    if not head or not eor or not eor.sessionId then return end
	    local state,kind,char=result(eor,account.accountId,eor.sessionId)
	    if not state or kind=="unknown" or (kind=="own")~=own then return end
	    local lower=tonumber(played) and tonumber(played)<prev.rank
	    local player=Managers.player:local_player_safe(1)
	    local role="unknown"
	    if player and player:character_id()==char and classes[player:archetype_name()] then role=player:archetype_name() end
	    observation={sid=eor.sessionId,account=account.accountId}
	    baseline={id=head.id,rank=head.rank,account=prev.account}
	    mod:info("[HTR] EOR "..state.." "..kind.." role="..role.." lower="..tostring(lower)
	        .." sameOrder="..tostring(head.id==prev.id).." sameRank="..tostring(head.rank==prev.rank))
	end
	local observes_rewards = CLASS and CLASS.ProgressionManager and CLASS.ProgressionManager._get_havoc_order_rewards
	if observes_rewards then
	    mod:hook_safe(CLASS.ProgressionManager,"_get_havoc_order_rewards",function(...) if active then pcall(observe,...) end end)
	end

	local function history_command(week)
	    if pending then report("BUSY") return end
	    if cooldown>0 then report("Wait "..math.ceil(cooldown).."s") return end
	    if week=="" then week=nil end
	    if week and (type(week)~="string" or not week:match("^%d%d%d%dW%d%d$") or
	        tonumber(week:sub(-2))<1 or tonumber(week:sub(-2))>53) then report("Usage: /htrhistory [YYYYWww]") return end
	    local ok,req=pcall(current)
	    if not ok or not req then report("NOT_READY: wait in the hub.") return end
	    local function valid()
	        if pending~=req then return false end
	        local good,r=pcall(current)
	        if good and r and r.account==req.account and r.character==req.character then return true end
	        pending=nil
	        report("HISTORY discarded: hub or character changed")
	        return false
	    end
	    local stage="latest"
	    local function fail(e)
	        if pending~=req then return end
	        pending=nil
	        local code=type(e)=="table" and tonumber(e.status or e.status_code or e.code)
	        cooldown=code==429 and 120 or 15
	        report("HISTORY stopped stage="..stage.." status="..tostring(code or "unknown"))
	    end
	    local function start()
	        local Promise=require("scripts/foundation/utilities/promise")
	        local service=Managers.data_service.havoc
	        local function later(fn)
	            return Promise.delay(0.65):next(function()
	                if not valid() then return end
	                req.timeout=40
	                return fn()
	            end)
	        end
	        local ids,orders,seen,queued={},{},{},{}
	        local matched,won,help,chars,details=0,0,0,{},0
	        local head,latest,live,found=nil,nil,observation,false
	        local function collect(row)
	            local sid=row.sessionId or row.gameplaySessionId
	            if type(sid)=="string" and math.is_uuid(sid) then
	                if not seen[sid] then
	                    seen[sid]=true
	                    ids[#ids+1]=sid
	                    if live and live.account==req.account and live.sid==sid then found=true end
	                end
	            elseif type(row.orderId)=="string" and math.is_uuid(row.orderId) and not queued[row.orderId] then
	                orders[#orders+1]=row.orderId
	                queued[row.orderId]=true
	            end
	        end
	        local function finish()
	            if not valid() then return end
	            pending=nil
	            local count=0
	            for _ in pairs(chars) do count=count+1 end
	            report("LINK details="..details.." sessionIds="..#ids.." matched="..matched.." wins="..won
	                .." assistsWon="..help.." characters="..count.." observedEor="..(live and (found and "found" or "not_seen") or "none"))
	        end
	        local function check_session(i)
	            if not valid() then return end
	            if not ids[i] or i>10 then return finish() end
	            stage="session"
	            local sid=ids[i]
	            local api=Managers.progression._backend_interface.gameplay_session
	            return later(function() return api:fetch(sid) end):next(function(data)
	                if not valid() then return end
	                local session=data and data.session
	                local allowed=false
	                for key in pairs(session and session.participants or {}) do
	                    if type(key)=="string" and key:sub(1,#req.account+1)==req.account.."|" then allowed=true end
	                end
	                local link=data and data._links and data._links.eor
	                if not allowed or not session.state or not session.state.completed or not link
	                    or link.href~="/gameplay/sessions/"..sid.."/eor" then return check_session(i+1) end
	                stage="eor"
	                return later(function() return Managers.backend:title_request(link.href) end):next(function(response)
	                    if not valid() then return end
	                    local state,kind,char=result(response.body.eor,req.account,sid)
	                    if state then
	                        matched=matched+1
	                        chars[char]=true
	                        if state=="won" then
	                            won=won+1
	                            if kind=="assist" then help=help+1 end
	                        end
	                    end
	                    return check_session(i+1)
	                end)
	            end)
	        end
	        local function detail(i)
	            if not valid() then return end
	            if not orders[i] or i>3 then return check_session(1) end
	            stage="order"
	            return later(function() return Managers.backend.interfaces.orders:order_by_id(orders[i]) end):next(function(data)
	                if not valid() then return end
	                local order=data and data.body and data.body.order
	                if type(order)=="table" and (not order.id or order.id==orders[i]) then
	                    details=details+1
	                    collect(order)
	                end
	                return detail(i+1)
	            end)
	        end
	        return service:latest():next(function(data)
	            if not valid() then return end
	            latest=data.id
	            local status=week or latest
	            if type(status)~="string" or not status:match("^%d%d%d%dW%d%d$") then return fail() end
	            stage="pages"
	            return probe(service,status,50,{size=20,valid=valid,row=collect,failed=fail,
	                page=function(p,n) if n==1 then head=first(p) end end,
	                defer=function(next_page,visit)
	                    return later(next_page):next(visit)
	                end}):next(function(r)
	                    if not valid() then return end
	                    if status==latest and head then head.account=req.account; baseline=head end
	                    local fields={}
	                    for k,v in pairs(r.fields) do fields[#fields+1]=k.."="..v end
	                    table.sort(fields)
	                    report("HISTORY "..status.." "..r.stop.." pages="..r.pages.." rows="..r.rows.." orders="..r.orders.." duplicates="..r.duplicates)
	                    mod:info("[HTR] fields "..table.concat(fields," ").." sessionIds="..#ids)
	                    if r.stop=="end_of_status" or r.stop=="page_limit" then return detail(1) end
	                    return finish()
	                end)
	        end):catch(fail)
	    end
	    pending,cooldown,req.timeout=req,15,40
	    report("HISTORY starting")
	    local started=pcall(start)
	    if not started then fail() end
	end
	command("htrhistory","Hub: inspect your own Havoc history. Optional YYYYWww.",history_command)
	-- Observe existing summary GETs only. No response values or account keys in logs.
	local hooked = false
	local function summary_observer()
	    -- Field names are filtered only for logging.
	    local vocabulary = {}
	    for word in ("highest rank current order id state blueprint map challenge resistance flags cadence status active start end date next local " ..
	        "havoc missions mission won win wins victory victories success successful successes completed completions completion complete " ..
	        "all time total lifetime count number num played cleared clears finished finished matches games history progress counter counters " ..
	        "statistics stats summary orders season weekly week max best level charges remaining attempts rewards data result results " ..
	        "account player personal team career class archetype deployment deployments runs record records lifetime overall by per " ..
	        "veteran zealot psyker ogryn adamant broker cryptic dauntless"):gmatch("%a+") do vocabulary[word]=true end

	    -- Only controlled schema words may become a path. Mask arbitrary map keys.
	    local function field(k)
	        if type(k)=="number" then return "[]" end
	        if type(k)~="string" or #k>48 or not k:match("^%a[%a_]*$") then return end
	        local split=k:gsub("(%l)(%u)","%1_%2"):lower()
	        for token in split:gmatch("%a+") do
	            if not vocabulary[token] then return end
	        end
	        return k
	    end

	    local counts, schemas, results
	    local function reset()
	        counts={own=0,other=0,unknown=0,failed=0,limited=0,cap=0,unmatched=0}
	        schemas,results={},{}
	        for _,scope in ipairs({"own","other","unknown"}) do
	            schemas[scope]={}
	            results[scope]={exact=0,candidate=0,depth=0,nodes=0,masked=0,printed=0,omitted=0}
	        end
	    end
	    reset()
	    local function reference()
	        local ok,req=pcall(current)
	        if ok and req then return req.h,req.account end
	    end
	    local function inspect(scope,response,account)
	        if type(response)~="table" or response.status~=200 or type(response.body)~="table" then
	            counts.failed=counts.failed+1
	            return
	        end
	        local ref,me
	        if scope=="own" then
	            ref,me=reference()
	            if me~=account then ref=nil end
	        end
	        local r,seen=results[scope],schemas[scope]
	        local added,masked,numeric,equal,agree,disagree={},0,0,0,0,0
	        local exact,candidate=false,false
	        local _,limits=profiles.scan(response.body,function(path,k,v,n,strict,possible)
	            local name=field(k)
	            if not name then name="*"; masked=masked+1 end
	            local child=path=="" and name or path.."."..name
	            local signature=child..":"..type(v)
	            if not seen[signature] then
	                if r.printed<256 then
	                    seen[signature]=true
	                    r.printed=r.printed+1
	                    added[#added+1]=signature
	                else r.omitted=r.omitted+1 end
	            end
	            local same=n~=nil and n==ref
	            if n~=nil then numeric=numeric+1 end
	            if same then equal=equal+1 end
	            if strict and n~=nil then
	                exact=true
	                if ref~=nil then
	                    if same then agree=agree+1 else disagree=disagree+1 end
	                end
	            elseif strict or possible then candidate=true end
	            if (strict or possible or same) then
	                local kind=(strict and n~=nil) and "exact" or ((strict or possible) and "candidate" or "numeric")
	                if r.details==nil then r.details=0 end
	                if r.details<64 then
	                    r.details=r.details+1
	                    mod:info("[HTR] field "..scope.." "..kind.." "..signature.." equal="..
	                        ((ref==nil or n==nil) and "unknown" or tostring(same)))
	                else r.omitted=r.omitted+1 end
	            end
	            return child
	        end)
	        counts[scope]=counts[scope]+1
	        if exact then r.exact=r.exact+1 end
	        if candidate then r.candidate=r.candidate+1 end
	        if limits.depth then r.depth=r.depth+1 end
	        if limits.nodes then r.nodes=r.nodes+1 end
	        if limits.depth or limits.nodes then counts.limited=counts.limited+1 end
	        r.masked=r.masked+masked
	        mod:info("[HTR] summary "..scope.." samples="..counts[scope].." masked="..masked..
	            " integers="..numeric.." exact="..tostring(exact).." candidate="..tostring(candidate)..
	            " depth="..tostring(limits.depth).." nodes="..tostring(limits.nodes))
	        if scope=="own" then
	            r.control="control ready="..tostring(ref~=nil).." equal="..equal.." agree="..agree.." disagree="..disagree
	            mod:info("[HTR] "..r.control)
	        end
	        table.sort(added)
	        for i=1,#added,5 do
	            mod:info("[HTR] schema "..scope.." "..table.concat(added," ",i,math.min(i+4,#added)))
	        end
	    end
	    local function attach(promise,path,options)
	        if not active or not promise or type(path)~="string" then return end
	        if options and options.method and options.method~="GET" then return end
	        local account=path:gsub("%?.*$",""):match("^/data/([^/?]+)/havoc/summary/?$")
	        if not account or not math.is_uuid(account) then counts.unmatched=counts.unmatched+1; return end
	        local player=Managers.player and Managers.player:local_player_safe(1)
	        local mine=player and player:account_id()
	        local scope=not (mine and math.is_uuid(mine)) and "unknown" or (account==mine and "own" or "other")
	        if counts[scope]>=64 then counts.cap=counts.cap+1; return end
	        local stamp=epoch
	        promise:next(function(response)
	            if active and stamp==epoch then
	                if counts[scope]>=64 then counts.cap=counts.cap+1; return end
	                if not pcall(inspect,scope,response,account) then counts.failed=counts.failed+1 end
	            end
	        end,function()
	            if active and stamp==epoch then counts.failed=counts.failed+1 end
	        end)
	    end

	    if CLASS and CLASS.BackendManager and CLASS.BackendManager.title_request and mod.hook then
	        mod:hook(CLASS.BackendManager,"title_request",function(func,self,path,options,...)
	            local promise=func(self,path,options,...)
	            if active and type(path)=="string" and path:find("/havoc/summary",1,true) then
	                if not pcall(attach,promise,path,options) then counts.failed=counts.failed+1 end
	            end
	            return promise
	        end)
	        hooked=true
	        mod:info("[HTR] passive summary observer registered")
	    end
	    local function status()
	        local common,ownOnly,otherOnly=0,0,0
	        for key in pairs(schemas.own) do
	            if schemas.other[key] then common=common+1 else ownOnly=ownOnly+1 end
	        end
	        for key in pairs(schemas.other) do if not schemas.own[key] then otherOnly=otherOnly+1 end end
	        if counts.own>0 and counts.other>0 then
	            mod:info("[HTR] masked schema shared="..common.." ownOnly="..ownOnly.." otherOnly="..otherOnly)
	        end
	        for _,scope in ipairs({"own","other","unknown"}) do
	            local r=results[scope]
	            if counts[scope]>0 then
	                mod:info("[HTR] coverage "..scope.." masked="..r.masked.." depth="..r.depth..
	                    " nodes="..r.nodes.." logOmitted="..r.omitted.." exact="..r.exact.." candidates="..r.candidate)
	            end
	        end
	        if results.own.control then report(results.own.control) end
	        report("summary hook="..tostring(hooked).." own="..counts.own.." other="..counts.other..
	            " unknown="..counts.unknown.." failed="..counts.failed.." limited="..counts.limited..
	            " cap="..counts.cap.." unmatched="..counts.unmatched..
	            " otherExact="..results.other.exact.." otherCandidates="..results.other.candidate)
	    end
	    command("htrsummary","Status, or self for one native hub read.",function(action,...)
	        if select("#",...)>0 then report("Usage: /htrsummary [self]") return end
	        if not action or action=="" then status() return end
	        if action~="self" then report("Usage: /htrsummary [self]") return end
	        if not hooked or counts.own>=64 then report("Summary hook unavailable or full") return end
	        if pending then report("BUSY") return end
	        if cooldown>0 then report("Wait "..math.ceil(cooldown).."s") return end
	        local h=reference()
	        if h==nil then report("NOT_READY: wait for havoc_missions in the hub.") return end
	        local req={timeout=30}
	        local before=counts.own
	        pending,cooldown=req,15
	        mod:echo("[HT] 本人苦修 havoc_missions = "..h)
	        local function failed(err)
	            if pending~=req then return end
	            pending=nil
	            if type(err)=="table" and tonumber(err.status or err.code)==429 then cooldown=120 end
	            report("Self summary failed. No retry.")
	        end
	        local started=pcall(function()
	            Managers.backend.interfaces.havoc:summary():next(function()
	                if pending~=req then return end
	                pending=nil
	                if counts.own==before then report("No raw own summary observed. Check /htrsummary") end
	                status()
	            end,failed)
	        end)
	        if not started then failed() end
	    end)
	    return reset
	end
	local reset_summary = summary_observer()

	return {
	    tick = tick,
	    commands = commands,
	    enabled = function() return active end,
	    enable = function(enabled)
	        if active ~= enabled then
	            active = enabled
	            epoch = epoch + 1
	            if not enabled then
	                clear()
	                baseline, observation = nil, nil
	                reset_summary()
	                profiles.reset()
	            end
	        end
	        -- DMF re-enables every hook when the whole mod is toggled.
	        local toggle = enabled and mod.hook_enable or mod.hook_disable
	        if hooked then toggle(mod, CLASS.BackendManager, "title_request") end
	        if observes_rewards then toggle(mod, CLASS.ProgressionManager, "_get_havoc_order_rewards") end
	    end,
	}
end

local function set_experiments(enabled)
    if enabled and not experiments then experiments = create_experiments() end
    if experiments then experiments.enable(enabled) end
end

local function probe_status()
    local enabled = experiments and experiments.enabled()
    local message = enabled and "ON  /htrsummary self  /htrsummary  /htrprofiles  /htprobe off"
        or "OFF  输入 /htprobe on 开启实验性功能"
    mod:info("[HTR] probe "..(enabled and "ON" or "OFF"))
    mod:echo("[HT] "..message)
end

-- Register stable DMF entry points even when the observers are disabled.
local function register_commands()
    if commands_registered then return end
    local function register(name, description)
        mod:command(name, description, function(...)
            if not experiments or not experiments.enabled() then
                probe_status()
                return
            end
            return experiments.commands[name].run(...)
        end)
    end
    register("htr", "Local counters in the hub.")
    register("htrmission", "Read your own mission statistics in the hub.")
    register("htrhistory", "Inspect your own order history [YYYYWww].")
    register("htrsummary", "Status or self for a native summary check.")
    register("htrprofiles", "Show social and synchronized profile coverage.")
    mod:command("htprobe", "Experimental diagnostics: on, off, or status.", function(arg)
        arg = type(arg)=="string" and arg:lower() or ""
        if arg=="on" or arg=="off" then
            mod:set("experimental_tools", arg=="on", true)
        elseif arg~="" and arg~="status" then
            mod:echo("/htprobe on | off | status")
            return
        end
        probe_status()
    end)
    commands_registered = true
end

mod.update = function(dt)
	if experiments then experiments.tick(dt) end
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

local function _reset_session()
	mod._shared, mod._squad = {}, {}
	owners = setmetatable({}, { __mode = "v" })
	rendered, history, cursor = {}, {}, 0
	mod._self_count, mod._self_total = nil, nil
	_poll_countdown = 0
	_desync_true_level()
end

mod.on_game_state_changed = function(status, state_name)
	if state_name == "StateTitle" and status == "enter" then
		_publish(true)
		_reset_session()
	end
	if state_name == "StateGameplay" then
		_poll_countdown = 0
	end
end

mod.on_enabled = function()
	register_commands()
	_publish(false)
	set_experiments(mod:get("experimental_tools") == true)
end

mod.on_unload = function()
	set_experiments(false)
end

mod.on_disabled = function()
	_publish(true)
	_reset_session()
	set_experiments(false)
end

mod.on_settings_reset = function()
	set_experiments(mod:is_enabled() and mod:get("experimental_tools") == true)
end

mod.on_setting_changed = function(id)
	if id == "experimental_tools" then
		set_experiments(mod:is_enabled() and mod:get(id) == true)
		return
	end
	if id == "share_tally" then
		_publish(not mod:get("share_tally"))
	end

	-- True Level surfaces only re-render when desynced; without this poke,
	-- our display settings appear to do nothing until the screen rebuilds.
	_desync_true_level()
end

mod:info("Havoc Tally " .. mod._info.version .. " loaded")
