-- Offline only. Pass the reference scripts directory as the first argument.
local root=assert(...)
dofile("tests/presence.lua")
local m=get_mod("havoc_tally")
local cmds,logs,reads={}, {}, 0
function m:is_enabled() return true end
function m:command(k,_,fn) cmds[k]=fn end
function m:info(s) logs[#logs+1]=s end
function m:echo() end
function table.clear(t) for k in pairs(t) do t[k]=nil end end
function m:hook_enable() end
function m:hook_disable() end
function math.is_uuid(s) return s=="privateSelf" or s=="privatePeer" or s=="privateChar" end
CLASS.BackendManager={title_request=true}
Managers.state={game_mode={game_mode_name=function()return "hub" end}}
Managers.player.local_player_safe=function()
    return {account_id=function()return "privateSelf" end,character_id=function()return "privateChar" end,
        archetype_name=function()return "veteran" end}
end
local cache={}
Managers.stats={_users={{data=cache}},user_state=function()return "idle" end}
Managers.data_service={havoc={default_havoc_cadence_status=function()return {} end}}
Log={warning=function()end}
function class()return {} end
local function resolved(value)
    return {next=function(self,fn)
        local v=fn(value)
        if type(v)=="table" and v.next then return v end
        return resolved(v)
    end,catch=function(self) return self end}
end
function require()
    return {url_builder=function()
        return {s="",path=function(self,v)self.s=self.s..v;return self end,to_string=function(self)return self.s end}
    end}
end
local file=assert(io.open(root.."/backend/havoc.lua","rb"))
local src=file:read("*a"):gsub("^\239\187\191","")
file:close()
local native=assert(loadstring(src))()
local body={highestRank=40,privateBranch={privateMetric=98765,stats={{stat="havoc_missions",value="98765"}}}}
Managers.backend={interfaces={havoc=native},authenticate=function()return resolved({sub="privateSelf"})end,
    title_request=function(self,path,opts)
        assert(path=="/data/privateSelf/havoc/summary" and opts.method=="GET")
        reads=reads+1
        return m.title_request(function()return resolved({status=200,body=body})end,self,path,opts)
    end}
local function has(s)
    for _,v in ipairs(logs) do if v:find(s,1,true) then return true end end
end
m.on_enabled()
cmds.htrsummary("self")
assert(reads==0)
m.experimental_tools=true;m.on_setting_changed("experimental_tools")
cmds.htrsummary("privatePeer");cmds.htrsummary("self")
assert(reads==0 and has("NOT_READY"))
cache.havoc_missions=98765
cmds.htrsummary("self")
assert(reads==1 and has("control ready=true equal=2 agree=1 disagree=0"))
assert(has("field own numeric *.*:number equal=true"))
cmds.htrsummary("self");assert(reads==1)
local function peer(payload)
    m.title_request(function()return resolved({status=200,body=payload})end,{},"/data/privatePeer/havoc/summary?x=1")
end
local deep={havoc_missions=98765}
for i=1,14 do deep={privateBranch=deep} end
peer({privateBranch=deep,currentOrder={rank=40},privateOther={havocWins=81}})
cmds.htrsummary()
assert(has("limited=0") and has("otherExact=1 otherCandidates=1") and has("masked schema shared="))
for i=1,12 do deep={privateBranch=deep} end
peer(deep)
local big={}
for i=1,16385 do big[i]=i end
peer(big)
cmds.htrsummary()
assert(has("depth=1 nodes=1") and has("limited=2"))
assert(not has("private") and not has("98765") and not m._stats_for("privatePeer"))
m.update(16)
cache.havoc_missions=0
body={highestRank=0,havoc_missions=1}
cmds.htrsummary("self")
assert(has("control ready=true equal=1 agree=0 disagree=1"))
assert(reads==2)
print("Native summary control passed")
