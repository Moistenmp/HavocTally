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
local peer = receive(values)
assert(peer.h == 88 and peer.t == 431)

mod.share_tally = false
local cleared = publish()
assert(cleared.havoc_tally == "" and cleared.havoc_tally_w == "")
assert(receive(cleared) == nil)
print("Presence smoke test passed")
