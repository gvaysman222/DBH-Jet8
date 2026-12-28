-- One pair of needles per physical dashboard, stepped by the fleet scheduler.
-- Use simulation seconds: pausing, slow motion and a frame hitch need no timers.
local M={}
local function valid(o) return o and o:IsValid() end
local function position(needle,reading,limit)
    if valid(needle) then
        needle:K2_SetRelativeRotation({Pitch=-125+250*reading/limit,Yaw=0,Roll=0},false,{},true)
    end
end
local function approach(value,target,elapsed,tau,limit)
    target=math.max(0,math.min(limit,target))
    if elapsed<=0 or value==target then return value end
    -- Exact first-order response. The residual cannot reverse its sign.
    local residual=(value-target)*math.exp(-elapsed/tau)
    if math.abs(residual)<limit*.00005 then return target end
    return target+residual
end
local function reset(entry)
    if not entry or entry.owner then return end
    position(entry.SpeedNeedle,0,240)
    position(entry.RPMNeedle,0,8000)
    entry.shownKph,entry.shownRpm=0,0
end
function M.read(car,motor,battery)
    if not (valid(motor) and motor.IsStart and valid(battery) and battery.CapacityLeft>0) then
        return 0,0,false
    end
    local speed=car:GetVelocity()
    local kph=math.sqrt(speed.X*speed.X+speed.Y*speed.Y)*.036
    local rpm=math.max(0,motor.RPM*math.max(1,motor.RPMMax))
    return kph,rpm,true
end
function M.new(car)
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local actor=type(car)=="table" and rawget(car,"actor") or car
    local current,stamp
    local function step(entry,force)
        if current~=entry then
            reset(current)
            current,stamp,force=entry,nil,true
        end
        if not current or not valid(car) or not valid(current.host) or not valid(current.Instrument) then return end
        if current.owner and current.owner~=car and current.owner:GetAddress()~=car:GetAddress() then return end
        local now=clock:GetTimeSeconds(actor)
        if not force and stamp==now then return current end
        local dt=stamp and math.max(0,now-stamp) or 0
        stamp=now
        local motor=car.CarMotorV2.AttachedCarEquipableActor
        local battery=car.CarBatteryV2.AttachedCarEquipableActor
        local speed,rpm=M.read(car,motor,battery)
        if current.telemetry then speed=current.telemetry[2]/10;rpm=current.telemetry[3] end
        local a,b=current.shownKph or 0,current.shownRpm or 0
        local x=approach(a,speed,dt,.090,240)
        local y=approach(b,rpm,dt,.070,8000)
        if force or x~=a then position(current.SpeedNeedle,x,240) end
        if force or y~=b then position(current.RPMNeedle,y,8000) end
        current.shownKph,current.shownRpm=x,y
        current.kph,current.rpm=speed,rpm
        return current
    end
    local function fast(...)
        -- Passing an entry restores the interpolated angles after a legacy
        -- writer changed them. A plain frame call never runs the slow path.
        if select("#",...)>0 then return step((...) or nil,true) end
        return step(current,false)
    end
    local function selectDashboard(entry)
        if entry~=current then step(entry,true) end
    end
    return fast,selectDashboard
end
function M.attach(root,rig)
    local tick=assert(rig.dials or (rig.updates and rig.updates.instruments),"install instruments first")
    local fast=M.new(rig.car)
    local entry=tick()
    -- Seed a live installation with the angles already shown by the old UI.
    if entry then
        entry.shownKph=math.min(240,math.max(0,entry.shownKph or entry.kph or 0))
        entry.shownRpm=math.min(8000,math.max(0,entry.shownRpm or entry.rpm or 0))
        fast(entry)
    end
    return fast
end
return M
