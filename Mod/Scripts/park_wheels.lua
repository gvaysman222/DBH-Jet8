-- Solo mod cars only. Change the per-frame component interval while the
-- chassis is already asleep. Never stop a tick or change the physics step.
local M={enabled=true}
local keys={"Vehicle_Wheel_DriverFront","Vehicle_Wheel_PassengerFront","Vehicle_Wheel_DriverBack","Vehicle_Wheel_PassengerBack"}
local seats={"CarSeatDriver","CarSeatPassenger","CarSeatPassenger1","CarSeatPassenger2"}
local function v(o)return o and o:IsValid()end
local function log(s)print("[ParkWheels] "..s.."\n")end
local function empty(c)
    for _,k in ipairs(seats)do
        local s=c[k]
        local a=v(s)and s.AttachedCarEquipableActor
        if v(a)and v(a.PlayerOnSeat)then return false end
    end
    return true
end
function M.attach(root,r)
    if r.network or (r.base and not r.standalone) or not r.parkIdle or not ({LC200_game=true,Priora_game=true,Matiz_game=true})[r.model]then return end
    local c=r.car
    local q={saved={},active=false,blocked=false}
    local function release()
        for _,a in ipairs(q.saved)do
            if v(a.w)then
                local now=a.w:GetComponentTickInterval()
                if math.abs(now-a.applied)<.0001 then a.w:SetComponentTickInterval(a.before)end
            end
        end
        if q.active then log(r.model.." restored")end
        q.active=false;q.saved={}
    end
    local function update()
        local idle=M.enabled and r.parkIdle.sleeping and v(c)and not r.inHand and not c.InPontElevateur and not c:IsPlayerControlled()
        if not idle then if q.active then release()end;return end
        if not empty(c)then if q.active then release()end;return end
        if q.active then return end
        local candidates={}
        for _,key in ipairs(keys)do
            local w=c[key]
            if not v(w)then return end
            local dt=w:GetComponentTickInterval()
            if type(dt)~="number"or dt<0 then return end
            if dt<.12 then candidates[#candidates+1]={w=w,before=dt,applied=.12}end
        end
        if #candidates==0 then return end
        q.saved=candidates
        for _,a in ipairs(candidates)do
            a.w:SetComponentTickInterval(a.applied)
            assert(math.abs(a.w:GetComponentTickInterval()-a.applied)<.001,"interval rejected")
        end
        q.active=true
        log(("%s %d wheels %.4f -> 0.120 s"):format(r.model,#candidates,candidates[1].before))
    end
    r.wheelIdle=q
    q.reset=release
    return function()
        if q.blocked then return end
        local ok,err=pcall(update)
        if not ok then
            q.blocked=true
            pcall(release)
            log(r.model.." original cadence: "..tostring(err))
        end
    end
end
return M
