-- Shared by the author and distribution builds. One scheduler, no per-car timers.
local M={}
function M.roof(car)
    local rig=require("factory").active[car:GetAddress()]
    return rig and rig.roofData and rig.roofData.jet
end
local function starter(root,session,menu,pc,gi)
    if not menu.pending then return end
    if not session.firstAccess or session.starterUsed or next(session.rigs)then menu:cancel();return end
    local start=require("starter_car")
    if not menu.newSignal then return end
    session.newWorld=menu.newSignal==session.world
    local fresh,reason=start.isNew(root,session,pc)
    if not fresh then
        session.startAttempts=(session.startAttempts or 0)+1
        if session.startAttempts>=30 or session.newWorld==false or tostring(reason):find("loaded",1,true) then
            print("[Jet8] starter declined "..tostring(reason).."\n")
            menu:cancel()
        end
        return
    end
    local choice=menu:take(pc,gi,session.world,true)
    if not choice then return end
    local r,err=start.start(root,session,pc,choice.model,choice.defect)
    if not r then print("[Jet8] starter failed "..tostring(err).."\n")end
end
function M.loop(root,jet,runtime)
    local H=require("UEHelpers")
    local factory=require("factory")
    local lod=require("distance_lod")
    local menu=require("starter_menu").open(root)
    local last,old,fast=nil,nil,0
    local function update()
        fast=fast+1
        if fast%30==1 then
            local pc,gi=H.GetPlayerController(),H.GetGameInstance()
            menu:tick(pc,gi)
            runtime:update(pc,gi)
            local session=runtime:host()
            if old and old~=session then
                for _,r in pairs(old.rigs)do
                    if r.eyeRelease then pcall(r.eyeRelease)end
                    if r.wheelIdle then pcall(r.wheelIdle.reset)end
                    if factory.active[r.schedulerId]==r then factory.active[r.schedulerId]=nil end
                end
                pcall(require("objective_rate").restore)
            end
            old=session
            if session then
                jet.refresh()
                if session.role=="solo" then pcall(require("objective_rate").start,pc) end
                starter(root,session,menu,pc,gi)
            end
        end
        if old and old.ready and not old.failed and not old.closed then
            lod.beginFrame()
            factory.fast()
            if fast%3==1 then factory.update()end
        end
    end
    return function()
        local ok,err=pcall(update)
        if not ok and last~=err then print("[Jet8] session "..tostring(err).."\n");last=err end
    end
end
function M.start(root,jet,runtime)
    LoopInGameThreadWithDelay(15,M.loop(root,jet,runtime))
end
return M
