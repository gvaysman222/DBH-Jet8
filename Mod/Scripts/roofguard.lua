-- The chassis remains the physical body. These fixed query surfaces handle
-- character movement and visibility without changing solver mass or inertia.
local R={}
local function vec(x,y,z) return {X=x,Y=y,Z=z} end
local function v(o) return (type(o)=="userdata" or type(o)=="table") and o:IsValid() end
local seats={"CarSeatDriver","CarSeatPassenger","CarSeatPassenger1","CarSeatPassenger2","CarBanquetteLadaRear"}
local interior={"CarDashboardV2","CarSteeringWheelV2","CarRadioV2","CarHandbrakeV2",
    "CarGearShifterV2","CarPedalBrake","CarPedalClutch","CarPedalSpeed"}
local function ceiling(car,boxes,layers)
    local cls=StaticFindObject("/Script/Engine.BoxComponent")
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    for i,b in ipairs(boxes) do
        local m=car:AddComponentByClass(cls,true,tm,false)
        assert(v(m),"roof box "..i)
        layers[i]=m
        m:SetCollisionEnabled(0)
        m:SetGenerateOverlapEvents(false)
        assert(m:K2_AttachToComponent(car.VehicleMesh,FName("None"),0,0,0,false))
        m:K2_SetRelativeLocationAndRotation(vec(b[1],b[2],b[3]),{Pitch=b[7],Yaw=0,Roll=b[8]},false,{},true)
        m:SetBoxExtent(vec(b[4],b[5],b[6]),false)
        m:SetCollisionObjectType(1)
        m:SetCollisionResponseToAllChannels(0)
        for _,ch in ipairs({2,3,5,9,10,11,12,13,14,15,16,19,21}) do m:SetCollisionResponseToChannel(ch,2) end
        m:SetCollisionEnabled(1)
    end
end
-- Project the stock reactor's lowest corner on the vehicle up-axis.
-- Measure relative to the slot so the correction never accumulates.
local function stockRise(car,mount,up)
    local actor=mount.AttachedCarEquipableActor
    if not v(actor) or actor:GetClass():GetFName():ToString()~="BP_FlightReactor_C"then return 0 end
    local parent=actor:GetAttachParentActor()
    if not v(parent) or parent:GetAddress()~=car:GetAddress()then return 0 end
    local m=actor.RootMeshComponent
    if not v(m)or not v(m.StaticMesh)then return 0 end
    local function dot(a)return a.X*up.X+a.Y*up.Y+a.Z*up.Z end
    local b=m.StaticMesh:GetBoundingBox()
    local q=m:K2_GetComponentScale()
    local function edge(axis,k)
        local t=dot(axis)*q[k]
        return math.min(t*b.Min[k],t*b.Max[k])
    end
    local bottom=dot(m:K2_GetComponentLocation())-dot(mount:K2_GetComponentLocation())
        +edge(m:GetForwardVector(),"X")+edge(m:GetRightVector(),"Y")+edge(m:GetUpVector(),"Z")
    -- The crown between the two Jet8 rails is about 1 cm higher.
    return math.min(35,math.max(0,1-bottom))
end
function R.mount(car,model,surface,peer)
    local saved={}
    local function remember(m)
        if not peer or saved[m:GetAddress()]then return end
        local p,a=m.RelativeLocation,m.RelativeRotation
        saved[m:GetAddress()]={m,vec(p.X,p.Y,p.Z),{Pitch=a.Pitch,Yaw=a.Yaw,Roll=a.Roll}}
    end
    local function restore()
        for _,e in pairs(saved)do
            if v(e[1])then e[1]:K2_SetRelativeLocationAndRotation(e[2],e[3],false,{},true)end
        end
        saved={}
    end
    local mount=car.FlightReactor
    local ready=false
    local function alignRoof()
        if not v(car)or not v(mount)then return end
        local p,f,u=car:K2_GetActorLocation(),car:GetActorForwardVector(),car:GetActorUpVector()
        local x,z=surface.jet[1],surface.jet[2]
        local function at(h)
            return vec(p.X+x*f.X+h*u.X,p.Y+x*f.Y+h*u.Y,p.Z+x*f.Z+h*u.Z)
        end
        local function align(m,h)
            local target=at(h)
            local w=m:K2_GetComponentLocation()
            local a=m:GetUpVector()
            if not ready or (w.X-target.X)^2+(w.Y-target.Y)^2+(w.Z-target.Z)^2>.04 or
                a.X*u.X+a.Y*u.Y+a.Z*u.Z<.99999 then
                remember(m)
                m:K2_SetWorldLocationAndRotation(target,car:K2_GetActorRotation(),false,{},true)
                return true
            end
        end
        local rise=model=="Priora_game" and stockRise(car,mount,u)or 0
        if align(mount,z+rise) and not peer then
            local q=mount.RelativeLocation
            mount.BaseRelativeTransform.Translation=vec(q.X,q.Y,q.Z)
        end
        local touched={}
        local function marker(m)
            if not v(m) or touched[m:GetAddress()] or m:GetAddress()==mount:GetAddress() then return end
            touched[m:GetAddress()]=true
            if m:IsA(StaticFindObject("/Script/Engine.BoxComponent")) then
                if align(m,z+15) and not peer then
                    local t=m:K2_GetComponentScale()
                    local function h(d,s)return d/math.max(.01,math.abs(s))end
                    m:SetBoxExtent(vec(h(76,t.X),h(42,t.Y),h(13,t.Z)),true)
                    if not ready then
                        local w=m:K2_GetComponentLocation()
                        print(("[DBH-roof] marker %s %s local Z=%.2f base=%.2f\n"):format(model,m:GetFName():ToString(),(w.X-p.X)*u.X+(w.Y-p.Y)*u.Y+(w.Z-p.Z)*u.Z,z))
                    end
                end
            end
        end
        marker(mount.ShapeComponent);marker(mount.Shape);if type(car)~="table" then marker(car.FlightReactorShape) end
        ready=true
    end
    return alignRoof,restore
end
function R.peer(root,rig)
    local surface=assert(loadfile(root.."Cars/roof_surface.lua","t",{}))()[rig.model]
    return R.mount(rig.car,rig.model,surface,true)
end
function R.attach(root,rig)
    if rig.roofData then return rig.roofData.update end
    local car=rig.car
    local surface=assert(loadfile(root.."Cars/roof_surface.lua","t",{}))()[rig.model]
    local boxes=surface.boxes
    local layers={}
    local ok,err=pcall(ceiling,car,boxes,layers)
    if not ok then
        for _,m in ipairs(layers) do
            if v(m) then m:SetCollisionEnabled(0);m:K2_DestroyComponent(m) end
        end
        error(err)
    end
    local Helpers=require("UEHelpers")
    local primitive=StaticFindObject("/Script/Engine.PrimitiveComponent")
    local character=StaticFindObject("/Script/Engine.Character")
    local blocked={}
    local function release()
        for _,e in pairs(blocked) do
            local m=e[1]
            if v(m) and m:GetCollisionEnabled()==e[3] then m:SetCollisionEnabled(e[2]) end
        end
        blocked={}
    end
    local function suppress(m)
        if not v(m) then return end
        local mode=m:GetCollisionEnabled()
        if mode~=1 and mode~=3 then return end
        local to=mode==1 and 0 or 2
        blocked[m:GetAddress()]={m,mode,to}
        m:SetCollisionEnabled(to)
    end
    local function conceal(slot)
        if not v(slot) then return end
        suppress(slot.ShapeComponent)
        local item=slot.AttachedCarEquipableActor
        if not v(item) then return end
        for _,x in ipairs(item:K2_GetComponentsByClass(primitive)) do suppress(x:get()) end
    end
    -- Some interactions use object queries, ignoring WorldDynamic blockers.
    -- Filter only cabin targets while the local character stands on this roof.
    -- Roof rack, boosters, doors and all other cars remain accessible.
    local function overhead()
        if not v(car) then return false end
        local pc=Helpers.GetPlayerController()
        if not v(pc) or not v(pc.Pawn) or not pc.Pawn:IsA(character) then return false end
        local p=pc.Pawn:K2_GetActorLocation()
        local a=car:K2_GetActorLocation()
        local dx,dy,dz=p.X-a.X,p.Y-a.Y,p.Z-a.Z
        if dx*dx+dy*dy+dz*dz>450*450 then return false end
        local function dot(q) return dx*q.X+dy*q.Y+dz*q.Z end
        local z=dot(car:GetActorUpVector())
        if z<surface.jet[2]+8 then return false end
        local x,y=dot(car:GetActorForwardVector()),dot(car:GetActorRightVector())
        for _,b in ipairs(boxes) do
            if math.abs(x-b[1])<=b[4]+9 and math.abs(y-b[2])<=b[5]+9 and z>b[3]+18 then return true end
        end
        return false
    end
    local alignRoof=R.mount(car,rig.model,surface,false)
    local lastErr
    local function logError(e)if e~=lastErr then print("[DBH-roof] "..tostring(e).."\n");lastErr=e end end
    local steps=0
    local active=false
    local function update()
        steps=steps+1
        if steps%6==1 then
            local ok,e=pcall(alignRoof)
            if not ok then logError(e) end
        end
        local above=overhead()
        if above and not active then
            local success,fault=pcall(function()
                for _,name in ipairs(seats) do conceal(car[name]) end
                for _,name in ipairs(interior) do conceal(car[name]) end
            end)
            if not success then release();error(fault) end
        elseif active and not above then release() end
        active=above
        return active
    end
    rig.roofData={layers=layers,boxes=boxes,update=update,release=release,jet=surface.jet}
    print(("[DBH-roof] %s layers=%d\n"):format(rig.model,#layers))
    return update
end
return R
