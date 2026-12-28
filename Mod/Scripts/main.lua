-- DBH 27519596. Convert only marked native instances, including in co-op.
local root=assert(debug.getinfo(1,"S").source:match("^@(.+[/\\])Scripts[/\\]main%.lua$"),"Jet8 path")
local helper=require("UEHelpers")
local jet
local function loot(event)
    return function(session,runtime,pc,world)
        return require("world_loot")[event](session,runtime,pc,world,jet,root)
    end
end
local runtime=require("mod_runtime").open(root,{vehicles=require("donor_session"),peer=require("donor_peer"),onReady=loot("onReady"),onTick=loot("onTick")})
jet=require("dbh").start(root,{up=24000,forward=36000},runtime)
runtime.jet=jet
require("donor_session").start(root,jet,runtime)
local function request(model)
    ExecuteInGameThread(function()
        local ok,why=pcall(function()
            local pc=helper.GetPlayerController()
            if not runtime:canSpawn(pc,helper.GetGameInstance()) then return end
            local rig,err=require("garage_spawn").spawn(runtime:host(),model,runtime)
            if not rig then error(err or "no clear spot")end
        end)
        if not ok then print("[Jet8-garage] "..model.." "..tostring(why).."\n")end
    end)
end
for key,model in pairs({M="Matiz_game",P="Priora_game",L="LC200_game"})do
    RegisterKeyBind(Key[key],{ModifierKey.CONTROL,ModifierKey.ALT},function()request(model)end)
end
print("[Jet8] DBH 27519596. Steam co-op adapter ready.\n")
