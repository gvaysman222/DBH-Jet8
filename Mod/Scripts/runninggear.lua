local G={}
local function v(o) return o and o:IsValid() end
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function log(s) print("[DBH-rig] "..s.."\n") end
local function same(a,b) return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function point(c,x,y,z)
    local p=c:K2_GetActorLocation()
    local f,u,r=c:GetActorForwardVector(),c:GetActorUpVector(),c:GetActorRightVector()
    return vec(p.X+f.X*x+r.X*y+u.X*z,p.Y+f.Y*x+r.Y*y+u.Y*z,p.Z+f.Z*x+r.Z*y+u.Z*z)
end
local profiles={
    Priora_game={angle=10.74,center=vec(45.60,-37.27,82.05)},
    Matiz_game={angle=9.826,center=vec(46.019,-32.428,88.957)},
    LC200_game={angle=25.496,center=vec(49.404,-42.30,114.522)}
}
function G.axles(car,axes,offset,model)
    assert(v(car) and not car:IsPlayerControlled(),"park first")
    local steps={}
    for i,ax in ipairs(axes) do
        for sign=-1,1,2 do
            local w=car["Vehicle_Wheel_"..(sign<0 and "Driver" or "Passenger")..(i==1 and "Front" or "Back")]
            assert(v(w),"no wheel")
            local l=w.RelativeLocation
            steps[#steps+1]={w=w,pos=vec(l.X,l.Y,l.Z),new=vec(ax.x+offset.X,sign*(model=="LC200_game" and 81 or ax.track/2),l.Z)}
        end
    end
    local function apply(field)
        for _,k in ipairs(steps) do
            k.w:SetWheelPosition(k[field],k.w.RelativeRotation)
            k.w.NewTransform.Translation=k[field]
        end
    end
    local ok,err=pcall(apply,"new")
    if not ok then pcall(apply,"pos");error(err) end
    return function() apply("pos") end
end
function G.align(rigs)
    local models={}
    for _,r in pairs(rigs) do
        local p=r.parts.Steering
        if p and v(p.item) and v(p.mesh) then models[p.item:GetAddress()]={r.model,p} end
    end
    for _,r in pairs(rigs) do
        local c=r.car
        if v(c) then
            local slot=c.CarSteeringWheelV2
            local item=slot.AttachedCarEquipableActor
            if not v(item) then r.steeringId=nil
            elseif v(item.RootMeshComponent) then
                local id=item:GetAddress()
                local entry=models[id]
                local source=item.RootMeshComponent
                local origin=r.origin
                local p=profiles[r.model]
                local dest=point(c,p.center.X+origin.X,p.center.Y,p.center.Z+origin.Z)
                local m=entry and entry[2].mesh
                local a=source:K2_GetComponentLocation()
                local errorDist=(a.X-dest.X)^2+(a.Y-dest.Y)^2+(a.Z-dest.Z)^2
                if ((r.model=="Matiz_game" and r.matiz_grip) or (r.model=="LC200_game" and r.wheelTick) or (r.model=="Priora_game" and r.prioraWheel)) and entry and entry[2]==r.parts.Steering then
                    r.steeringId=id
                elseif r.steeringId~=id or (errorDist>64 and not c:IsPlayerControlled()) then
                    local angle=math.rad(entry and profiles[entry[1]].angle or p.angle)
                    local f,u,t=c:GetActorForwardVector(),c:GetActorUpVector(),c:GetActorRightVector()
                    local cos,sin=math.cos(angle),math.sin(angle)
                    local z=vec(-cos*f.X+sin*u.X,-cos*f.Y+sin*u.Y,-cos*f.Z+sin*u.Z)
                    local k=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
                    slot:K2_SetWorldRotation(k:MakeRotFromZX(z,t),false,{},true)
                    local b=source:K2_GetComponentLocation()
                    local a0=slot:K2_GetComponentLocation()
                    slot:K2_SetWorldLocation(vec(a0.X+dest.X-b.X,a0.Y+dest.Y-b.Y,a0.Z+dest.Z-b.Z),false,{},true)
                    if m and same(m:GetAttachParent(),source) then
                        m:K2_SetRelativeLocation(vec(0,0,0),false,{},true)
                        m:SetRelativeScale3D(vec(1,1,1))
                    end
                    r.steeringId=id
                    log(r.model.." column aligned with "..(entry and entry[1] or "replacement"))
                end
            end
        end
    end
end
return G
