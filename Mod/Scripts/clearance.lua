-- Match the rendered hood and hinge to the model, not to the donor's closed angle.
local H={}
local function v(o) return o and o:IsValid() end
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function dot(v,u) return v.X*u.X+v.Y*u.Y+v.Z*u.Z end
local function relative(c,pos)
    local p=c:K2_GetActorLocation()
    local d=vec(pos.X-p.X,pos.Y-p.Y,pos.Z-p.Z)
    return vec(dot(d,c:GetActorForwardVector()),dot(d,c:GetActorRightVector()),dot(d,c:GetActorUpVector()))
end
local function world(c,q)
    local p=c:K2_GetActorLocation()
    local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
    return vec(p.X+x.X*q.X+y.X*q.Y+z.X*q.Z,p.Y+x.Y*q.X+y.Y*q.Y+z.Y*q.Z,p.Z+x.Z*q.X+y.Z*q.Y+z.Z*q.Z)
end
local function bounds(c,m)
    local b=m.StaticMesh:GetBoundingBox()
    local o=m:K2_GetComponentLocation()
    local f,r,u=m:GetForwardVector(),m:GetRightVector(),m:GetUpVector()
    local s=m:K2_GetComponentScale()
    local lo,hi=vec(1e8,1e8,1e8),vec(-1e8,-1e8,-1e8)
    for _,x in ipairs({b.Min.X*s.X,b.Max.X*s.X}) do
        for _,y in ipairs({b.Min.Y*s.Y,b.Max.Y*s.Y}) do
            for _,z in ipairs({b.Min.Z*s.Z,b.Max.Z*s.Z}) do
                local a=relative(c,vec(o.X+x*f.X+y*r.X+z*u.X,o.Y+x*f.Y+y*r.Y+z*u.Y,o.Z+x*f.Z+y*r.Z+z*u.Z))
                for _,k in ipairs({"X","Y","Z"}) do lo[k]=math.min(lo[k],a[k]);hi[k]=math.max(hi[k],a[k]) end
            end
        end
    end
    return lo,hi
end
-- Vehicle-local (centimetres, relative to GLB ground), target centre and maximum envelope.
local spaces={
    Fielder_game={CarMotorV2={150,0,53,52,65,49},CarRadiatorV2={190,0,49,7,64,44},CarBatteryV2={155,-49,62,24,15,24}},
    Matiz_game={
        CarMotorV2={121,-4.7,45,49,60,49},
        CarRadiatorV2={152.3,0,38,10,59,30},
        CarBatteryV2={127,46,54,24,22,26}},
    Priora_game={
        CarMotorV2={139,-5,48.5,64,61,55},
        CarRadiatorV2={181,0,44,13,64,34},
        CarBatteryV2={153,49,55,29,25,25}},
    LC200_game={
        CarMotorV2={156,-1,76,84,81,55},
        CarRadiatorV2={206,0,77,13,107,48},
        CarBatteryV2={174,-55,90,25,21,24}}
}
local function fitPart(c,slot,item,area,org,customCap)
    local m=item.RootMeshComponent
    if not v(m) or not v(m.StaticMesh) then return end
    local lo,hi=bounds(c,m)
    if not customCap and slot:GetFName():ToString()~="CarBatteryV2" and v(item.Caps) and v(item.Caps.StaticMesh) then
        local bottom,top=bounds(c,item.Caps)
        lo.Z=math.min(lo.Z,bottom.Z)
        hi.Z=math.max(hi.Z,top.Z)
    end
    local cx,cy,cz=(lo.X+hi.X)/2,(lo.Y+hi.Y)/2,(lo.Z+hi.Z)/2
    -- Keep native parts and caps attached and scale their common socket uniformly.
    local engine=slot:GetAddress()==c.CarMotorV2:GetAddress()
    local limit=engine and (area[4]>80 and 1.10 or 1.02) or 1
    local maxScale=engine and limit/math.max(.001,math.abs(slot.RelativeScale3D.X)) or 1
    local factor=math.min(maxScale,area[4]/math.max(1,hi.X-lo.X),area[5]/math.max(1,hi.Y-lo.Y),area[6]/math.max(1,hi.Z-lo.Z))
    if factor<.35 then factor=.35 end
    local p=relative(c,slot:K2_GetComponentLocation())
    local t=slot.RelativeScale3D
    local desired=vec(org.X+area[1]+(p.X-cx)*factor,org.Y+area[2]+(p.Y-cy)*factor,org.Z+area[3]+(p.Z-cz)*factor)
    slot:SetRelativeScale3D(vec(t.X*factor,t.Y*factor,t.Z*factor))
    slot:K2_SetWorldLocation(world(c,desired),false,{},true)
    local a,b=bounds(c,m)
    print(("[DBH-fit] %s %s top=%.2f cm scale=%.3f\n"):format(c:GetFName():ToString(),slot:GetFName():ToString(),b.Z-org.Z,factor))
end
function H.attach(car,model,origin,hood,parts)
    local id={}
    local count=0
    local hinge=vec(hood.x,hood.y,hood.z)
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local previous,attached,lastTime
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local anchors={}
    local function receiver(key,slot,area,empty,force)
        local center=vec(area[1]+origin.X,area[2]+origin.Y,area[3]+origin.Z)
        local anchor=anchors[key] or center
        if empty then
            slot.CanBeAttached=true
            local q=relative(car,slot:K2_GetComponentLocation())
            if math.abs(q.X-anchor.X)+math.abs(q.Y-anchor.Y)+math.abs(q.Z-anchor.Z)>.05 then
                slot:K2_SetWorldLocation(world(car,anchor),false,{},true)
            end
        end
        if force then
            local l=slot.RelativeLocation
            slot.BaseRelativeTransform.Translation=vec(l.X,l.Y,l.Z)
            slot.BaseRelativeTransform.Scale3D=vec(slot.RelativeScale3D.X,slot.RelativeScale3D.Y,slot.RelativeScale3D.Z)
        end
        if model=="Matiz_game" or model=="LC200_game" or model=="Priora_game" then return end
        local shapes={}
        local function sync(sh)
            if not v(sh) or shapes[sh:GetAddress()] or sh:GetAddress()==slot:GetAddress() or not sh:IsA(StaticFindObject("/Script/Engine.SceneComponent")) then return end
            shapes[sh:GetAddress()]=true
            local q=relative(car,sh:K2_GetComponentLocation())
            local gap=math.abs(q.X-center.X)+math.abs(q.Y-center.Y)+math.abs(q.Z-center.Z)
            if force or gap>.15 then
                sh:K2_SetWorldLocationAndRotation(world(car,center),car:K2_GetActorRotation(),false,{},true)
                if sh:IsA(StaticFindObject("/Script/Engine.BoxComponent")) then
                    local t=sh:K2_GetComponentScale()
                    local function half(i,f) return (area[i]*.5+.65)/math.max(.02,math.abs(f)) end
                    sh:SetBoxExtent(vec(half(4,t.X),half(5,t.Y),half(6,t.Z)),true)
                end
                local actual=relative(car,sh:K2_GetComponentLocation())
                local delta=math.abs(actual.X-center.X)+math.abs(actual.Y-center.Y)+math.abs(actual.Z-center.Z)
                if force then print(("[DBH-slot] %s %s %s vacant=%s before=%.2f after=%.2f cm\n"):format(model,key,sh:GetFName():ToString(),tostring(empty),gap,delta)) end
            end
        end
        sync(slot.ShapeComponent)
        sync(slot.Shape)
    end
    local function seated(item) return v(item) and v(item:GetAttachParentActor()) and item:GetAttachParentActor():GetAddress()==car:GetAddress() end
    local function hoodPose()
        local slot=car.CarMovableHood
        local item=slot.AttachedCarEquipableActor
        local part=parts.Hood
        if not part or not v(part.mesh) or not v(part.item) then return end
        local m=part.mesh
        if not v(item) or item:GetAddress()~=part.item:GetAddress() then
            if attached and v(part.item.RootMeshComponent) then
                m:K2_AttachToComponent(part.item.RootMeshComponent,FName("None"),0,0,0,false)
                m:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Pitch=0,Yaw=-90,Roll=0},false,{},true)
                attached=false;previous=nil
            end
            return
        end
        if not attached or not v(m:GetAttachParent()) or m:GetAttachParent():GetAddress()~=car.VehicleMesh:GetAddress() then
            if not m:K2_AttachToComponent(car.VehicleMesh,FName("None"),1,1,1,false) then return end
            m:SetVisibility(true,false);m:SetHiddenInGame(false,false)
            attached=true
        end
        local p=relative(car,m:K2_GetComponentLocation())
        local angle=math.min(89,math.abs(slot.RelativeRotation.Pitch))
        if angle<2 then angle=0 end
        local now=clock:GetTimeSeconds(car)
        if previous and lastTime then
            local step=math.min(.045,math.max(0,now-lastTime))*155
            angle=previous+math.max(-step,math.min(step,angle-previous))
        end
        lastTime=now
        local f=m:GetRightVector()
        local actual=math.deg(math.atan(dot(f,car:GetActorUpVector()),dot(f,car:GetActorForwardVector())))
        local err=math.abs(p.X-hinge.X)+math.abs(p.Y-hinge.Y)+math.abs(p.Z-hinge.Z)
        if not previous or err>.15 or math.abs(actual-angle)>.2 or math.abs(angle-previous)>.2 then
            local q=kl:ComposeRotators({Pitch=0,Yaw=-90,Roll=0},{Pitch=angle,Yaw=0,Roll=0})
            m:K2_SetRelativeLocationAndRotation(hinge,q,false,{},true)
            m:SetRelativeScale3D(vec(1,1,1))
        end
        if previous==nil or (previous==0)~=(angle==0) then
            print(("[DBH-fit] %s hood %.1f visual %.1f hinge %.2f\n"):format(model,angle,actual,err))
        end
        previous=angle
    end
    local function update()
        if not v(car) then return end
        if count%3==0 or count==50 or count==140 then
            for key,area in pairs(spaces[model]) do
                local slot=car[key]
                if v(slot) then
                    local item=slot.AttachedCarEquipableActor
                    local empty=not v(item)
                    local nextId=not empty and item:GetAddress() or false
                    local change=id[key]~=nextId or count==50 or count==140
                    if not empty and seated(item) and change then
                        fitPart(car,slot,item,area,origin,model=="Matiz_game" and key=="CarMotorV2")
                        anchors[key]=relative(car,slot:K2_GetComponentLocation())
                    end
                    if empty or seated(item) then
                        id[key]=nextId
                        if empty or change then
                            local ok,e=pcall(receiver,key,slot,area,empty,change)
                            if not ok and change then print("[DBH-slot] "..tostring(e).."\n") end
                        end
                    end
                end
            end
        end
        if count%4==0 then
            for _,name in ipairs({"Headlamp_L","Headlamp_R","TailLamp_L","TailLamp_R","Taillight_L","Taillight_R"}) do
                local p=parts[name]
                if p and v(p.mesh) and v(p.item) and p.node then
                    local s=car[p.slot]
                    local a=s.AttachedCarEquipableActor
                    if v(a) and a:GetAddress()==p.item:GetAddress() and seated(a) then
                        local n=p.node
                        local z=relative(car,p.mesh:K2_GetComponentLocation())
                        if math.abs(z.X-n.x)+math.abs(z.Y-n.y)+math.abs(z.Z-n.z)>.25 then
                            local aim=kl:ComposeRotators({Pitch=0,Yaw=-90,Roll=0},car:K2_GetActorRotation())
                            p.mesh:K2_SetWorldLocationAndRotation(world(car,vec(n.x,n.y,n.z)),aim,false,{},true)
                            print(("[DBH-fit] %s aligned %s\n"):format(model,name))
                        end
                    end
                end
            end
        end
        count=count+1
    end
    return update,hoodPose
end
return H

