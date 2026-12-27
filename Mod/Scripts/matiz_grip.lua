local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function dist(p,q)return math.sqrt((p.X-q.X)^2+(p.Y-q.Y)^2+(p.Z-q.Z)^2)end
function M.attach(root,r)
    if r.model~="Matiz_game" then return function()end end
    local c=r.car
    local s=c.CarSteeringWheelV2
    local part=r.parts.Steering
    if not part then return function()end end
    local old=s.RelativeScale3D
    local base=vec(old.X,old.Y,old.Z)
    local center=FName("WheelPos")
    local left,right=FName("LeftHandWheel"),FName("RightHandWheel")
    local fitted=false
    local step=0
    return function()
        step=step+1
        if step%3~=1 or not v(s) then return end
        local a=s.AttachedCarEquipableActor
        if not same(a,part.item) or not v(part.mesh) then
            if fitted then s:SetRelativeScale3D(base);fitted=false end
            return
        end
        local src=a.RootMeshComponent
        if not v(src) or not src:DoesSocketExist(center) then return end
        local p=c:K2_GetActorLocation()
        local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
        local function at(a,b,d)
            return vec(p.X+x.X*a+y.X*b+z.X*d,p.Y+x.Y*a+y.Y*b+z.Y*d,p.Z+x.Z*a+y.Z*b+z.Z*d)
        end
        local target=at(42,-32.43,85.0)
        local visible=at(44.5,-32.43,84.6)
        local m=part.mesh
        if not fitted or dist(src:GetSocketLocation(center),target)>.55 or dist(m:K2_GetComponentLocation(),visible)>.55 then
            local span=dist(src:GetSocketLocation(left),src:GetSocketLocation(right))
            if span>20 and span<60 then
                local ratio=34.55/span
                local t=s.RelativeScale3D
                s:SetRelativeScale3D(vec(t.X*ratio,t.Y*ratio,t.Z*ratio))
            end
            local b=s:K2_GetComponentLocation()
            local loc=src:GetSocketLocation(center)
            s:K2_SetWorldLocation(vec(b.X+target.X-loc.X,b.Y+target.Y-loc.Y,b.Z+target.Z-loc.Z),false,{},true)
            m:SetWorldScale3D(vec(1,1,1))
            m:K2_SetWorldLocation(visible,false,{},true)
            local hub=r.steerBox
            if v(hub) then hub:K2_SetWorldLocation(visible,false,{},true) end
            if not fitted then
                print(("[M-grip] pivot error %.2f span %.2f\n"):format(dist(src:GetSocketLocation(center),target),dist(src:GetSocketLocation(left),src:GetSocketLocation(right))))
            end
            fitted=true
        end
    end
end
return M
