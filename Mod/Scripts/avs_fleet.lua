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
    -- DBH may instantiate the pawn far from L_SpawnHouse and does not
    -- always call SaveGame(NewSave) before the first vehicle appears.
    if menu.newSignal and menu.newSignal~=session.world then menu:cancel();return end
    if not session.startDeadline then session.startDeadline=os.time()+120 end
    if os.time()>session.startDeadline then
        print("[Jet8] starter timed out "..tostring(session.startReason).."\n")
        menu:cancel();return
    end
    if session.nextCheck and session.nextCheck>os.time()then return end
    session.nextCheck=os.time()+1
    session.newWorld=menu.newSignal==session.world
    local fresh,reason=start.isNew(root,session,pc,true)
    if not fresh then
        if session.startReason~=reason then
            session.startReason=reason
            print("[Jet8] waiting for starting garage "..tostring(reason).."\n")
        end
        if tostring(reason):find("loaded or occupied",1,true)or tostring(reason):find("loaded starter",1,true)then
            menu:cancel()
        end
        return
    end
    session.newWorld=true
    -- A new, untouched factory tree at the spawn house, a first-time
    -- world ID and an explicit selection are required on both paths.
    menu.newSignal=session.world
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
