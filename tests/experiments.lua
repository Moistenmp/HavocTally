-- Run from the repository root with Lua 5.1 or LuaJIT.
dofile("tests/presence.lua")
local mod=get_mod("havoc_tally")
local root="havoc_tally/scripts/mods/havoc_tally/havoc_tally"
local strings=dofile(root.."_localization.lua")
function mod:localize(k) return strings[k].en end
local widgets=dofile(root.."_data.lua").options.widgets
local setting=widgets[#widgets]
assert(setting.setting_id=="experimental_tools" and setting.default_value==false)
assert(strings[setting.title]["zh-cn"] and strings[setting.tooltip].en)
CLASS.BackendManager={title_request=true}
CLASS.ProgressionManager={_get_havoc_order_rewards=true}
local commands,enabled,lines={}, {}, {}
local count=0
function mod:command(k,_,fn) assert(not commands[k]); commands[k]=fn end
function mod:command_remove(k) commands[k]=nil end
function mod:hook_enable(_,k) enabled[k]=true end
function mod:hook_disable(_,k) enabled[k]=false end
function mod:is_enabled() return true end
function mod:info(s) lines[#lines+1]=s end
function mod:echo() end
function math.is_uuid(k) return type(k)=="string" end
local function switch(value)
    mod.experimental_tools=value
    mod.on_setting_changed("experimental_tools")
end
mod.on_enabled()
assert(commands.htprobe and commands.htrprofiles and not mod.title_request and not mod._get_havoc_order_rewards)
function mod:set(k,v,notify) self[k]=v; if notify then self.on_setting_changed(k) end end
for _,cmd in pairs(commands) do cmd(); assert(lines[#lines]=="[HTR] probe OFF") end
commands.htprobe("on")
assert(lines[#lines]=="[HTR] probe ON")
commands.htprobe("off")
assert(lines[#lines]=="[HTR] probe OFF")
local before=mod._pub_h
switch(true)
local original=mod.title_request
assert(enabled.title_request and enabled._get_havoc_order_rewards)
assert(commands.htr and commands.htrhistory and commands.htrmission and commands.htrsummary)
local function request()
    local promise={next=function(self,fn) self.done=fn end}
    assert(mod.title_request(function() count=count+1;return promise end,{},"/data/other/havoc/summary",{method="GET"})==promise)
    return promise.done
end
local late=request()
assert(late and count==1)
request()({status=200,body={stats={havocWins=98765}}})
assert(lines[#lines]:find("stats.havocWins:number") and not lines[#lines]:find("98765"))
mod.update_with({_key_value_string=function(_,key) if key=="true_account_level" then return "400:42" end end},{account_id="other"})
assert(mod._stats_for("other").h==42)
local stale=commands.htrsummary
switch(false)
assert(commands.htrsummary and not enabled.title_request and not enabled._get_havoc_order_rewards)
assert(not request() and mod._pub_h==before)
switch(true)
assert(mod.title_request==original)
local n=#lines
late({status=200,body={wins=77}})
assert(n==#lines)
commands.htrsummary()
assert(lines[#lines]:find("other=0"))
mod.on_disabled()
assert(commands.htr and mod._pub_h=="")
mod.on_enabled()
assert(commands.htrsummary and mod.title_request==original)
mod.on_unload()
assert(commands.htrsummary)
stale()
print("Experimental lifecycle passed")
