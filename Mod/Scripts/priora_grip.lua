-- Native gear changes own the right hand for the shift animation.
-- Restrict stale animation flags to the local occupied driver's mesh.
local M={}
local function valid(o)return (type(o)=="userdata"or type(o)=="table")and o:IsValid()end
function M.attach(r)
    local c=r.car
    local seat=c.CarSeatDriver
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local last,gear,untilTime,who
    return function()
        if not valid(c)or not valid(seat) or not c:IsPlayerControlled()or not c:IsLocallyControlled()then who=nil;return end
        local chair=seat.AttachedCarEquipableActor
        local a=valid(chair)and chair.PlayerOnSeat
        if not valid(a) or not valid(a.Mesh) then return end
        local anim=a.Mesh:GetAnimInstance()
        if not valid(anim)or not anim.IsDriver or not anim.InsideVehicle then return end
        local now=clock:GetTimeSeconds(c)
        if who~=anim:GetAddress() or now<(last or 0)or gear~=c.CurrentGear then
            gear=c.CurrentGear;untilTime=now+.8;who=anim:GetAddress()
        end
        last=now
        if now>=untilTime and anim.IsChangingGear==true then anim.IsChangingGear=false end
    end
end
return M
