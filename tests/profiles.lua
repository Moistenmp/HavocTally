-- Only artificial profiles. A profile field must never become a shared/displayed count.
dofile("tests/presence.lua")
local m=get_mod("havoc_tally")
local cmds,logs,decoded={}, {}, 0
function m:is_enabled() return true end
function m:command(k,_,fn) cmds[k]=fn end
function m:command_remove(k) cmds[k]=nil end
function m:info(s) logs[#logs+1]=s end
function m:echo() end
function math.is_uuid(s) return type(s)=="string" end
function table.clear(t) for k in pairs(t) do t[k]=nil end end
local blocked=true
Managers.account={user_has_restriction=function() return blocked end,user_generated_content_restricted=function() return false end}
local function entry(id,key,share)
    return {_immaterium_entry={account_id=id,key_values={character_profile={value=key}}},
            _key_value_string=function(_,k) if k=="havoc_tally" then return share end end}
end
local items={self=entry("self","bad"),privateAccount=entry("privateAccount","social")}
Managers.presence={_presences_by_account_id=items}
local profile={}
local remote={remote=true,is_human_controlled=function()return true end,
    account_id=function()return "privateAccount" end,profile=function()return profile end,
    peer_id=function()return "testPeer" end,local_player_id=function()return 1 end}
Managers.player.human_players=function()return {remote} end
Managers.state={game_mode={game_mode_name=function()return "hub" end}}
local client={player_profile_json=function(_,peer,id) assert(peer=="testPeer" and id==1);return "sync" end}
Managers.profile_synchronization={synchronizer_client=function()return client end}
local data={social={_embedded={stats={{stat="havoc_missions",value=0}}},nickname="privateName"},
            sync={privateKey={nested={havoc_missions=98765}},highestRank=40},
            rank={currentOrder={rank=40},havoc_rank_all_time_high=40},
            alias={other={havocWins=98765}}}
cjson={decode=function(raw) decoded=decoded+1;return assert(data[raw]) end}
local function check(a,b)
    cmds.htrprofiles()
    assert(logs[#logs-1]:find(a,1,true),logs[#logs-1])
    assert(logs[#logs]:find(b,1,true),logs[#logs])
end
local function switch(on)
    m.experimental_tools=on
    m.on_setting_changed("experimental_tools")
end
m.on_enabled();m.update(1);assert(cmds.htrprofiles and decoded==0)
switch(true);m.update(1);assert(decoded==0)
blocked=false;m.update(1);m.update(1);assert(decoded==2)
check("social samples=1 noHT=1 unknown=0 exact=1","sync samples=1 noHT=1 unknown=0 exact=1")
assert(not m._stats_for("privateAccount"))
items.privateAccount=entry("privateAccount","rank","98765");profile={};m.update(1)
check("exact=1 candidates=0","agree=1 disagree=0")
items.privateAccount=entry("privateAccount","alias");client=nil;m.update(1)
check("exact=1 candidates=1","samples=2")
items.privateAccount=entry("privateAccount","bad");m.update(1)
check("failed=1","samples=2")
-- A partial JSON read must not blacklist the profile while it is still arriving.
local raw="incomplete"
client={player_profile_json=function() return raw end}
profile={}
m.update(1)
check("failed=1","failed=1")
raw="sync"
for i=1,6 do m.update(1) end
check("failed=1","sync samples=3")
local done=decoded
m.update(1)
assert(decoded==done)
-- Permanently corrupt input must not consume the entire sampling budget.
profile={};raw="broken"
for i=1,12 do m.update(1) end
assert(decoded-done>0 and decoded-done<=3)
profile={};raw="sync";m.update(1)
check("failed=1","sync samples=4")
for _,s in ipairs(logs) do assert(not s:find("private") and not s:find("98765")) end
switch(false);local n=decoded;m.update(1);assert(cmds.htrprofiles and decoded==n)
switch(true);check("samples=0","samples=0")
print("Profile probes passed")
