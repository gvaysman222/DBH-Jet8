-- Factory RoderMotor pickup: reuse its filler, trigger, moving parts and condition.
local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function M.attach(root,r)
    if r.model~="LC200_game"then return function()end end
    if r.lcMotor then return r.lcMotor end
    local c=r.car
    local s=c.CarMotorV2
    local n,id=0,nil
    local function tick()
        n=n+1
        if n%4~=1 or not v(s)then return end
        local a=s.AttachedCarEquipableActor
        if not v(a) then id=nil;return end
        if a:GetClass():GetFName():ToString()~="RoderMotor_C" then id=nil;return end
        local m=a.RootMeshComponent
        if not v(m) or not v(m.StaticMesh) or m.StaticMesh:GetFName():ToString()~="SM_Roder_Engine" then return end
        local scale=m:K2_GetComponentScale()
        if id==a:GetAddress() and math.abs(scale.X-.985)<.004 then return end
        local p=c:K2_GetActorLocation()
        local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
        local function at(i,j,k)return vec(p.X+x.X*i+y.X*j+z.X*k,p.Y+x.Y*i+y.Y*j+z.Y*k,p.Z+x.Z*i+y.Z*j+z.Z*k)end
        local q=s.RelativeScale3D
        local factor=.985/math.max(.1,scale.X)
        s:SetRelativeScale3D(vec(q.X*factor,q.Y*factor,q.Z*factor))
        local t=at(177.5,-1.2,102.2)
        local b,h=s:K2_GetComponentLocation(),m:K2_GetComponentLocation()
        s:K2_SetWorldLocation(vec(b.X+t.X-h.X,b.Y+t.Y-h.Y,b.Z+t.Z-h.Z),false,{},true)
        local l=s.RelativeLocation
        s.BaseRelativeTransform.Translation=vec(l.X,l.Y,l.Z)
        if r.base then
            local prop=r.parts.Engine
            if prop and v(prop.mesh)then prop.mesh:SetHiddenInGame(true,false)end
            for _,raw in ipairs(a:K2_GetComponentsByClass(StaticFindObject("/Script/Engine.StaticMeshComponent")))do
                local o=raw:get()
                if v(o)and v(o.StaticMesh)and not o.StaticMesh:GetFullName():find("/Engine/Transient")then o:SetVisibility(true,false);o:SetHiddenInGame(false,false)end
            end
        end
        if id~=a:GetAddress()then print(("[LC-motor] scale %.3f -> %.3f top=105.35\n"):format(scale.X,m:K2_GetComponentScale().X))end
        id=a:GetAddress()
    end
    r.lcMotor=tick
    return tick
end
return M
