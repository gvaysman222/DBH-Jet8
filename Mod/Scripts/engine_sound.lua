-- Keep the starter and shutdown sound. Only release this engine's own loops.
local M={}
local function v(o)return o and o:IsValid()end
local function playing(q)return v(q)and q:IsPlaying()end
function M.attach(root,r)
    if r.soundStop then return r.soundStop end
    local c=r.base or r.car
    local seat=r.car.CarMotorV2
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local id,offAt,stopped
    local function update()
        if not v(c) or not v(seat)then return end
        local a=seat.AttachedCarEquipableActor
        if not v(a) then id=nil;offAt=nil;return end
        if id~=a:GetAddress() then id=a:GetAddress();offAt=nil;stopped=false end
        if a.IsStart~=false or math.abs(a.RPM or 0)>60 or playing(a.StartMotorSound)then
            offAt=nil;stopped=false;return
        end
        if stopped then return end
        local now=clock:GetTimeSeconds(c)
        if not offAt or now<offAt then offAt=now;return end
        if now-offAt<1.8 then return end
        stopped=true
        if playing(a.MotorSound)then a.MotorSound:FadeOut(.15,0)end
        local ak=a.MotorWwise
        if v(ak)then ak:Stop()end
        print(("[Jet8-sound] %s shutdown rpm=%.2f motorWwise=%s\n"):format(r.model,a.RPM or 0,tostring(v(ak))))
    end
    r.soundStop=update
    return update
end
return M
