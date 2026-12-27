-- Single-player mod rigs only. This module is a read-only scheduling gate.
-- Chaos/AVS alone own sleep, impulses, attachment and lift simulation.
-- Call before the slow group: if park(pc, distanceCm, slowTick) then skip
-- background maintenance. Never gate controller input, safety, spawn or FX.
local M={}
local models={Matiz_game=true,Priora_game=true,LC200_game=true,Fielder_game=true}
local function v(o)return (type(o)=="userdata" or type(o)=="table") and o:IsValid()end
local function sq(a)return a.X*a.X+a.Y*a.Y+a.Z*a.Z end
local function dist2(a,b)return (a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2 end
local function moved(a,b)return math.abs((a-b+180)%360-180)>.16 end
local function awake(m)return m:IsAnyRigidBodyAwake()end
local function nativeSleep(s,m)
    if s.noAwake then return nil end
    local ok,result=pcall(awake,m)
    if ok and type(result)=="boolean" then return not result end
    -- Some builds don't expose the optional UPrimitiveComponent query.
    s.noAwake=true
    return nil
end
local function never()return false end
function M.attach(root,r)
    if not r or not models[r.model] or not r.parts then return never end
    if r.parkIdle then return r.parkIdle.update end
    local c=r.base or r.car
    if not v(c) then return never end
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local none=FName("None")
    local state={sleeping=false,skip=false,polls=0,skipped=0,checks=0,wakes=0,reason="start"}
    local since,reference,orientation,slotId,brake,hand,lastTime
    local function activate(why)
        if state.sleeping then
            state.wakes=state.wakes+1
            state.justWoke=true
            if not r.updates then r.wake=true end
        end
        state.sleeping=false
        state.skip=false
        state.reason=why
        state.nativeSleep=nil
        since=nil;reference=nil;orientation=nil
        return false
    end
    -- External attachment events may call r.parkIdle.notify("part") to
    -- immediately request a full maintenance pass. This does not wake physics.
    state.notify=function(why)
        if not r.updates then r.wake=true end
        return activate(why or "event")
    end
    local function poll(pc,d,tick)
        if not v(c) then return activate("gone") end
        if r.wake or r.newItem or r.testDraw or (r.updates and r.updates.settle) then return activate("interaction") end
        if d and d<650 then return activate("near") end
        if not v(pc) then pc=require("UEHelpers").GetPlayerController() end
        if not v(pc) or not v(pc.Pawn) then return activate("no player") end
        if not d then d=math.sqrt(dist2(pc.Pawn:K2_GetActorLocation(),c:K2_GetActorLocation())) end
        if not (d>=(state.sleeping and 650 or 800)) then return activate("near") end
        if c:IsPlayerControlled() then return activate("occupied") end
        if c.InPontElevateur then return activate("lift") end
        local m=c.VehicleMesh
        if not v(m) then return activate("no body") end
        local asleep=nativeSleep(state,m)
        if not asleep then
            return activate(state.nativeSleep and "body woke" or (asleep==nil and "no awake query" or "awake"))
        end
        state.nativeSleep=true
        if not m:IsSimulatingPhysics(none) then return activate("no simulation") end
        local slot=r.sockets and r.sockets.CarMotorV2 or r.car.CarMotorV2
        local engine=v(slot) and slot.AttachedCarEquipableActor
        if v(engine) and engine.IsStart then return activate("engine") end
        local id=v(engine) and engine:GetAddress() or false
        local current=r.currentItem
        if current==nil then
            local item=pc.ItemBaseInHand
            current=v(item) and item:GetAddress() or 0
        end
        local changed=slotId~=nil and (slotId~=id or brake~=c.HandbrakeApplied or hand~=current)
        slotId,brake,hand=id,c.HandbrakeApplied,current
        if changed then return activate("part or brake") end
        -- A positive awake report always restores full polling, even at zero speed.
        if sq(c:GetVelocity())>.25 then return activate("motion") end
        local p=c:K2_GetActorLocation()
        local a=c:K2_GetActorRotation()
        if reference and (dist2(p,reference)>.64 or moved(a.Yaw,orientation.Yaw)
            or moved(a.Pitch,orientation.Pitch) or moved(a.Roll,orientation.Roll)) then
            return activate("pose")
        end
        if not since or not state.sleeping or state.polls%9==1 then
            state.checks=state.checks+1
            if sq(m:GetPhysicsAngularVelocityInDegrees(none))>.04 then return activate("rotation") end
            local now=clock:GetTimeSeconds(c)
            if lastTime and now<lastTime then lastTime=now;return activate("world time") end
            lastTime=now
            if not since then
                since=now
                -- Copy UE structs; never keep references to temporary parameters.
                reference={X=p.X,Y=p.Y,Z=p.Z}
                orientation={Pitch=a.Pitch,Yaw=a.Yaw,Roll=a.Roll}
            end
            if now-since<3.0 then state.reason="settling";return false end
            state.sleeping=true
        end
        state.reason="native sleep"
        -- Keep a complete cycle of fleet.lua's nine staggered groups once per
        -- 36 slow passes. Near interactions always bypass this interval.
        state.skip=((tick or state.polls)+(r.phase or 0))%36>=9
        if state.skip then state.skipped=state.skipped+1 end
        return state.skip
    end
    local function update(pc,d,tick)
        if state.error then return false end
        state.justWoke=false
        state.polls=state.polls+1
        local ok,result=pcall(poll,pc,d,tick)
        if ok then return result end
        if not state.error then
            state.error=tostring(result)
            print("[DBH-park-idle] "..r.model.." full cadence: "..state.error.."\n")
        end
        return activate("probe unavailable")
    end
    state.update=update
    r.parkIdle=state
    return update
end
-- For native.lua's private 'known' map only. Never enumerate world items or
-- skip a mount transition. A free Jet8 needs no alignment while asleep.
local function probeJet(e)
    local a=e.actor
    if not v(a) or a.CarPart~=108 or v(a.ParentCarEquipableV2) or v(a:GetAttachParentActor()) then return false end
    local m=a.RootMeshComponent
    return v(m) and m:IsSimulatingPhysics(FName("None")) and m:IsAnyRigidBodyAwake()==false
end
function M.skipJet(e)
    if type(e)~="table" or type(e.id)~="string" or #e.id~=32 or not e.id:match("^%x+$")
        or e.mounted or e.fired or e.pieces or e.disposed then return false end
    local ok,idle=pcall(probeJet,e)
    return ok and idle==true
end
return M

