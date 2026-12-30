-- Offline smoke test for the standalone mod. Run from the repository root.
local mod = { share_tally = true }
CLASS = {}
Managers = {
    player = { local_player_safe = function()
        return { account_id = function() return "self" end }
    end },
}

function get_mod(name)
    if name == "havoc_tally" then return mod end
end

function mod:persistent_table() return {} end
function mod:get(key) return self[key] end
function mod:hook(_, name, callback) self[name] = callback end
mod.hook_safe = mod.hook
function mod:info() end
function mod:error(message) error(message) end

dofile("havoc_tally/scripts/mods/havoc_tally/havoc_tally.lua")

local function publish()
    mod.on_setting_changed("share_tally")
    return mod.create_key_values(function()
        return { true_level_havoc_assignment = "28:2" }
    end, {})
end

local function receive(values)
    mod.update_with({
        _key_value_string = function(_, key) return values[key] end,
    }, { account_id = "peer" })
    return mod._stats_for("peer")
end

assert(receive({}) == nil)
assert(receive({ havoc_tally = "87" }).h == 87)
assert(receive({ havoc_tally = "bad" }).h == 87)
assert(receive({ havoc_tally = "1234567" }).h == 87)
local legacy = receive({ havoc_tally = "10|205|7" })
assert(legacy.h == 10 and legacy.t == 205)

mod._self_count, mod._self_total = 88, 431
local values = publish()
assert(values.true_level_havoc_assignment == "28:2")
assert(values.havoc_tally == "88" and values.havoc_tally_w == "431")
assert(values.true_account_level == nil and values.true_account_level_missions == nil)
local peer = receive(values)
assert(peer.h == 88 and peer.t == 431)

mod.share_tally = false
local cleared = publish()
assert(cleared.havoc_tally == "" and cleared.havoc_tally_w == "")
assert(receive(cleared) == nil)
-- Presence snapshots from True Account Level 1.1. Receiving is independent
-- of our own share toggle. A hidden level is valid, a level alone is not a win.
local function tal(pair, missions, native, total)
    return receive({
        true_account_level = pair, true_account_level_missions = missions,
        havoc_tally = native, havoc_tally_w = total,
    })
end

assert(tal("2300:", nil) == nil)
assert(tal("2300:1234567", "1234567") == nil)
assert(tal("1234567:5", "bad") == nil)
assert(tal("1:2:3", "-1") == nil)
assert(tal("1:4{#reset()}", 9) == nil)
assert(tal(":0", "0").h == 0)
local both = tal("2300:456", "1820")
assert(both.h == 456 and both.t == 1820)
assert(tal("2300:456", "1820") == both)
assert(mod._stats_for("self").h == 88 and mod._stats_for("other") == nil)

mod.show_havoc_wins, mod.show_total_wins = true, true
local function render(text)
    return mod._decorate(text, { account_id = "peer" }, "test")
end
assert(render("Name"):match("456$"))
mod._squad.peer = true
local label = render("Name")
assert(label:match("456 1820$") and render(label) == label)
local missions = tal("2300:", "1820")
assert(missions.h == nil and missions.t == 1820)
assert(tal("none", "none") == nil and render(label) == "Name")
local wins = tal(":999999", "none")
assert(wins.h == 999999 and wins.t == nil)
assert(tal("2300:", nil) == nil)
local native = tal("1:7", "99", "2", "33")
assert(native.h == 2 and native.t == 33)
local mixed = tal("1:7", "99", "2")
assert(mixed.h == 2 and mixed.t == 99)
mixed = tal(":7", "99", "", "33")
assert(mixed.h == 7 and mixed.t == 33)
local beta = tal("1:7", "99", "10|205|7")
assert(beta.h == 10 and beta.t == 205)
assert(tal("none", "none", "8").h == 8)
assert(tal(":7", "99", "", "").h == 7)
assert(tal("none", "none", "", "") == nil)
print("Presence smoke test passed")

-- True Level PR #133. Preserve upstream fields even with the same separator.
local dot = string.char(194,183)
local upstream = "130" .. dot .. "L" .. dot .. "40" .. dot .. "R" .. dot .. "28" .. dot .. "A"
assert(render(upstream) == upstream)
local tl = {get = mod.get}
local original = get_mod
function get_mod(name)
    if name == "true_level" then return tl end
    return original(name)
end
local function snapshot(value)
    return receive({ true_level_havoc_win_count = value, havoc_tally_w = "1820" })
end
assert(snapshot("456").h == 456)
mod.tally_symbol = "H"
local full = upstream .. " " .. dot .. " 456 H 1820\nTitle"
assert(render(upstream .. "\nTitle") == full and render(full) == full)
tl.enable_havoc_missions, tl.enable_havoc_missions_test = true, "use_global"
local total = upstream .. " " .. dot .. " 1820\nTitle"
assert(render(full) == total and render(total) == total)
tl.enable_havoc_missions_test = "off"
assert(render(total) == full)
tl.enable_havoc_missions, tl.enable_havoc_missions_test = false, "on"
assert(render(full) == total)
assert(tal(":456", "1820").h == 456 and render(total) == full)
assert(tal(nil, "1820", "456").h == 456 and render(full) == total)
assert(snapshot("0").h == 0)
assert(snapshot("none").h == nil and render(full) == total)
assert(receive({true_level_havoc_win_count="none"}) == nil)
assert(render(total) == upstream .. "\nTitle")
assert(publish().true_level_havoc_win_count == nil)
print("True Level #133 compatibility checks passed")

-- Simulate the game's post-hook. Only strictly newer snapshots are installed.
local function source()
    return { _key_value_string = function(self, key)
        local value = self._immaterium_entry.key_values[key]
        return value and value.value
    end }
end
local function deliver(obj, id, tick, fields, status)
    local next_entry = { account_id=id, last_update=tick, key_values={}, status=status or "ONLINE" }
    for k,v in pairs(fields) do next_entry.key_values[k] = {value=v} end
    if not obj._immaterium_entry or tick > obj._immaterium_entry.last_update then
        obj._immaterium_entry = next_entry
    end
    mod.update_with(obj, next_entry)
    return mod._stats_for(id)
end
local a, b, other = source(), source(), source()
local n = 0
tl.desync_all = function() n = n + 1 end
local x = deliver(a,"peer",10,{true_level_havoc_win_count="88",havoc_tally_w="320"})
assert(x.h==88 and x.t==320)
assert(deliver(a,"peer",9,{})==x and deliver(a,"peer",10,{})==x)
assert(deliver(other,"second",1,{true_account_level="90:14"}).h==14)
local before = n
assert(deliver(a,"peer",11,{})==nil and n==before+1)
assert(deliver(a,"peer",12,{})==nil and n==before+1)
assert(mod._stats_for("second").h==14)
assert(deliver(a,"peer",13,{havoc_tally="74",true_level_havoc_win_count="0"}).h==0)
assert(deliver(a,"peer",14,{havoc_tally="74",true_level_havoc_win_count="none"}).h==74)
assert(deliver(a,"peer",15,{havoc_tally="",true_account_level="8:46"}).h==46)
local t = deliver(a,"peer",16,{true_account_level_missions="320"})
assert(t.h==nil and t.t==320)
assert(deliver(a,"peer",17,{true_level_havoc_win_count="72"}).t==nil)
assert(deliver(a,"peer",18,{havoc_tally="72"},"OFFLINE")==nil)
assert(deliver(a,"peer",19,{havoc_tally="39"}).h==39)
assert(deliver(b,"peer",20,{havoc_tally="39"}).h==39)
mod.destroy(a)
assert(mod._stats_for("peer").h==39)
tl._shared_numbers = {{share_key="true_level_havoc_win_count",shared={}}}
assert(render(upstream)==upstream .. " " .. dot .. " 39 H")
tl._shared_numbers[1].shared.peer = 39
assert(render(upstream)==upstream)
tl._shared_numbers = nil
local get = tl.get
tl.get = function() error("No setting on legacy True Level") end
assert(render(upstream)==upstream .. " " .. dot .. " 39 H")
tl.get = get
mod.destroy(b)
assert(mod._stats_for("peer")==nil)
local saved_h,saved_t = mod._self_count,mod._self_total
mod.on_game_state_changed("enter","StateTitle")
assert(mod._stats_for("second")==nil and mod._stats_for("self")==nil)
mod._self_count,mod._self_total = saved_h,saved_t
tl.desync_all = nil
get_mod = original
print("Native snapshot and session cleanup passed")
