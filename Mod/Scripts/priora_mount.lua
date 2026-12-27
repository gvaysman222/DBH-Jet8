-- Priora installation queries. Only change receiver shapes, never item roots,
-- physics bodies or pivots. Model axes are +X forward, +Y right and +Z up.
local M={}
local function v(o)return (type(o)=="userdata" or type(o)=="table") and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function delta(a,b)return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)end
local function dot(a,b)return a.X*b.X+a.Y*b.Y+a.Z*b.Z end
local function at(p,x,y,z,i,j,k)
    return vec(p.X+x.X*i+y.X*j+z.X*k,p.Y+x.Y*i+y.Y*j+z.Y*k,p.Z+x.Z*i+y.Z*j+z.Z*k)
end
local function angleError(m,x,z)
    return math.deg(math.acos(math.max(-1,math.min(1,dot(x,m:GetForwardVector()),dot(z,m:GetUpVector())))))
end
local function log(s)print("[Pri-slots] "..s.."\n")end
function M.attach(root,r)
    if r.model~="Priora_game" then return function()end end
    if r.priMarkers then return r.priMarkers end
    local cfg=assert(loadfile(root.."Platforms/Priora_game.lua","t",{}))()
    local defs=assert(loadfile(root.."Platforms/PrioraSlots.lua","t",{}))()
    local c,org=r.car,r.origin
    local box=StaticFindObject("/Script/Engine.BoxComponent")
    local sphere=StaticFindObject("/Script/Engine.SphereComponent")
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local points,keys,turn={}, {},0
    local function socket(k)return r.sockets and r.sockets[k] or c[k]end
    local clock=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local zero=vec(0,0,0)
    local axis={Pitch=0,Yaw=-90,Roll=0}
    local function tm()return {Translation=zero,Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}end
    local function fix(m,parent,t,angle)
        if not v(m) or not v(parent) then return end
        if not same(m:GetAttachParent(),parent) then
            if not m:K2_AttachToComponent(parent,FName("None"),0,0,0,false) then return end
        end
        m:K2_SetRelativeLocationAndRotation(t,angle,false,{},true)
        m:SetWorldScale3D(vec(1,1,1))
    end
    local function suffix(tag)return (tag:sub(1,1)=="F" and "Front_" or "Rear_")..tag:sub(2)end
    local lids={}
    -- Preserve the native movable, including yaw sign and door-close logic.
    -- The stock Lada hinge pin height differs by 22.53 cm. Its centre may
    -- shift along the pin, but XY must map to the supplied model exactly.
    local function bind(key,name,role)
        local d=r.parts[name]
        local s=socket(key)
        if not d or not v(d.mesh) or not v(d.item) or not v(s) then return end
        local state={d=d,s=s,role=role,name=name,boxes={}}
        lids[#lids+1]=state
        local function panel(x,y,z,a,b,h)
            local target=d.item:AddComponentByClass(box,true,tm(),false)
            if not v(target) then return end
            target:SetCollisionEnabled(0)
            target:SetGenerateOverlapEvents(false)
            if not target:K2_AttachToComponent(d.mesh,FName("None"),0,0,0,false)then return end
            local n=d.node
            target:K2_SetRelativeLocation(vec(n.y-y-org.Y,x+org.X-n.x,z+org.Z-n.z),false,{},true)
            target:SetBoxExtent(vec(b,a,h),false)
            target:SetCollisionObjectType(16)
            target:SetCollisionResponseToAllChannels(0)
            target:SetCollisionResponseToChannel(3,2)
            state.boxes[#state.boxes+1]=target
        end
        if role=="door" then
            local side=name:sub(-1)=="L" and -1 or 1
            local front=name:find("Front")
            local x,a=front and 34 or -49.5,front and 48 or 30
            panel(x,side*76.6,58,a,6.6,25)
            panel(x,side*75.2,87,a,4.2,4.3)
            if not front then panel(-91,side*77,78,11,5.3,14)end
        elseif role=="trunk" then
            panel(-198,0,77,6,47,15.4)
            panel(-175,0,93,22,47,3.8)
        else
            panel(116,0,90,18,61,3.6)
            panel(148,0,86,14,60,3.7)
            panel(175,0,79.8,13,48,3.7)
            panel(194,0,71.5,5,39,4.8)
        end
    end
    for _,tag in ipairs({"FL","FR","RL","RR"})do bind("CarDoor"..tag,"Door_"..suffix(tag),"door")end
    bind("CarMovableBoot","Trunk","trunk")
    bind("CarMovableHood","Hood","hood")
    local last,angle
    local function trunk(q,now)
        local pitch=math.min(89,math.abs(q.s.RelativeRotation.Pitch))
        if pitch<1 then pitch=0 end
        if angle and last then
            local amount=math.min(.065,math.max(0,now-last))*174
            pitch=angle+math.max(-amount,math.min(amount,pitch-angle))
        end
        last=now
        if angle and math.abs(pitch-angle)<.001 and same(q.d.mesh:GetAttachParent(),c.VehicleMesh)then return end
        local n=q.d.node
        fix(q.d.mesh,c.VehicleMesh,vec(n.x,n.y,n.z),kl:ComposeRotators(axis,{Pitch=-pitch,Yaw=0,Roll=0}))
        angle=pitch;r.prioraBootAngle=pitch
    end
    local function motion()
        if not v(c)then return end
        for _,q in ipairs(lids)do
            if q.role=="trunk" and v(q.s) and v(q.d.mesh) and same(q.s.AttachedCarEquipableActor,q.d.item) then
                trunk(q,clock:GetTimeSeconds(r.base or c))
            end
        end
    end
    r.prioraMotion=motion
    local function alignPanels()
        for _,q in ipairs(lids)do
            local d,s=q.d,q.s
            if v(d.item) and v(s) and v(d.mesh) and v(d.item.RootMeshComponent) then
                local installed=same(d.item,s.AttachedCarEquipableActor)
                local original=d.item.RootMeshComponent
                if installed~=q.live then
                    for _,b in ipairs(q.boxes)do if v(b) then b:SetCollisionEnabled(installed and 1 or 0)end end
                    if installed and #q.boxes>0 then
                        q.old=original:GetCollisionResponseToChannel(3)
                        original:SetCollisionResponseToChannel(3,0)
                        if q.role=="trunk" then q.prev=d.mesh:GetCollisionResponseToChannel(3);d.mesh:SetCollisionResponseToChannel(3,0)end
                    elseif not installed and q.live then
                        if q.old then original:SetCollisionResponseToChannel(3,q.old)end
                        if q.prev then d.mesh:SetCollisionResponseToChannel(3,q.prev)end
                        if q.role~="hood" then fix(d.mesh,original,zero,axis)end
                        if q.role=="trunk" then angle,last=nil,nil end
                    end
                end
                if installed then
                    if q.role=="door" then
                        local n,p=d.node,s.RelativeLocation
                        local pin=p.Z
                        local shift=math.abs(p.X-n.x)+math.abs(p.Y-n.y)>.05
                        if shift and same(s:GetAttachParent(),c.VehicleMesh) then
                            local aim=vec(n.x,n.y,pin)
                            s:K2_SetRelativeLocation(aim,false,{},true)
                            s.BaseRelativeTransform.Translation=aim
                        end
                        if not q.live or shift or not same(d.mesh:GetAttachParent(),s) or math.abs(d.mesh.RelativeLocation.Z-n.z+pin)>.05 then
                            fix(d.mesh,s,vec(0,0,n.z-pin),axis)
                        end
                    elseif q.role=="trunk" and not q.live then trunk(q,clock:GetTimeSeconds(r.base or c)) end
                end
                q.live=installed
            end
        end
    end
    local function pipe()
        local s=socket("CarExhaustPipeV2")
        if not v(s)then return end
        local x,y,z=c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
        local p=at(c:K2_GetActorLocation(),x,y,z,org.X-205.05,org.Y-38.38,org.Z+25.73)
        local back=vec(-x.X,-x.Y,-x.Z)
        if delta(p,s:K2_GetComponentLocation())>.08 or dot(back,s:GetForwardVector())<.99999 then
            s:K2_SetWorldLocationAndRotation(p,kl:MakeRotFromXZ(back,z),false,{},true)
            local a=s.RelativeLocation
            s.BaseRelativeTransform.Translation=vec(a.X,a.Y,a.Z)
        end
    end
    -- Three broad supports follow the stamped roof curvature. Native upper
    -- interaction traces remain available until the brush picker is installed.
    local function deck()
        if not r.roofData then return end
        if not r.prioraDeck then
            local plates={}
            for _,b in ipairs({{-41.7,0,129.55,39,49,1.3,0},{-95.5,0,127.6,15,48,1.45,7},{11.4,0,127.25,15,48,1.45,-8}})do
                local m=(r.base or c):AddComponentByClass(box,true,tm(),false)
                if v(m)then
                    m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
                    if m:K2_AttachToComponent(c.VehicleMesh,FName("None"),0,0,0,false)then
                        m:K2_SetRelativeLocationAndRotation(vec(b[1],b[2],b[3]),{Pitch=b[7],Yaw=0,Roll=0},false,{},true)
                        m:SetBoxExtent(vec(b[4],b[5],b[6]),false)
                        m:SetCollisionObjectType(1);m:SetCollisionResponseToAllChannels(0)
                        m:SetCollisionResponseToChannel(2,2);m:SetCollisionEnabled(1)
                        plates[#plates+1]=m
                    end
                end
            end
            if #plates==3 then
                for _,b in ipairs(r.roofData.layers)do if v(b)then b:SetCollisionResponseToChannel(2,0)end end
                r.deck=plates[1]
            end
            r.prioraDeck=plates
        end
        local active=v(r.surfaceMesh)
        if active~=r.prioraPicker then
            for _,b in ipairs(r.roofData.layers)do if v(b)then b:SetCollisionResponseToChannel(3,active and 0 or 2)end end
            r.prioraPicker=active
        end
    end
    local function collect()
        local result,seen,owners={}, {},{}
        local function register(s,name,base,owns,hub)
            if not v(s) or not defs[name] then return end
            local function add(m)
                if not v(m) or same(m,s) or seen[m:GetAddress()] then return end
                local ball=hub and v(sphere) and m:IsA(sphere)
                if not ball and not m:IsA(box) then return end
                seen[m:GetAddress()]=true
                result[#result+1]={m=m,s=s,name=name,b=defs[name],base=base,own=owns,
                    hub=hub,ball=ball,service=name=="Engine" or name=="Battery" or name=="Radiator"}
            end
            add(s.ShapeComponent);add(s.Shape)
        end
        for _,q in ipairs(cfg.mounts) do
            -- Fuel flap and booster slot are owned by fuelcaps and roofguard.
            if q.part>=0 and q.key~="CarStarterV2" and q.node~="JET" and q.node~="FuelDoor" then
                local n=q.node
                local s=socket(q.key)
                local base,owns,hub
                if n=="Hood" or n=="Trunk" or n:find("^Door_") then
                    base=r.parts[n];owns=true
                elseif n:find("^Wheel_") then
                    hub=s
                end
                register(s,n,base,owns,hub)
            end
        end
        register(socket("CarExhaustPipeV2"),"Exhaust")
        for _,tag in ipairs({"FL","FR","RL","RR"}) do
            local d=r.parts["Door_"..suffix(tag)]
            local holder=socket("CarDoor"..tag)
            local hub=socket("CarWheel"..tag:gsub("^R","B"))
            local door=v(holder) and holder.AttachedCarEquipableActor
            local rim=v(hub) and hub.AttachedCarEquipableActor
            owners[#owners+1]={slot=holder,id=v(door) and door:GetAddress() or false}
            owners[#owners+1]={slot=hub,id=v(rim) and rim:GetAddress() or false}
            if v(door) and d and same(door,d.item) then
                register(door.CarEquipableV2,"DoorGlass_"..suffix(tag),d)
                if tag:sub(1,1)=="F" then register(door.CarEquipableV3,"Mirror_"..tag:sub(2),d) end
            end
            if v(rim) then register(rim.CarWheelyV2,"Wheel_"..suffix(tag),nil,false,hub) end
        end
        points,keys=result,owners
        r.mountTargets=points
    end
    local function changed()
        for _,a in ipairs(keys) do
            local current=v(a.slot) and a.slot.AttachedCarEquipableActor
            if a.id~=(v(current) and current:GetAddress() or false) then return true end
        end
        return false
    end
    local function fit(audit)
        if not v(c) then return end
        turn=turn+1
        alignPanels()
        if turn%10==1 or audit then pipe();deck()end
        if not r.hood then motion()end
        if turn==1 or changed() or audit or turn==12 then collect() end
        if not audit and not r.inHand and not r.newItem and not r.wake and not r.prioraBattery and not r.priLive and turn>2 and turn%7~=0 then return end
        local all=audit or turn==1 or turn%24==0
        local p,x,y,z=c:K2_GetActorLocation(),c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
        local rot=c:K2_GetActorRotation()
        local count,worst,extent,angular=0,0,0,0
        local frames={}
        for _,q in ipairs(points) do
            local b,m,s,d=q.b,q.m,q.s,q.base
            if v(m) and v(s) and (all or not q.ready or d or q.service or q.hub or not v(s.AttachedCarEquipableActor)) then
                local i,j,k=b[1]+org.X,b[2]+org.Y,b[3]+org.Z
                local target,angle,front,up=nil,rot,x,z
                if q.name=="Battery" then
                    -- The game can reset the receiver after removing a battery.
                    -- Restore its native channels once the battery is present.
                    if not v(s.AttachedCarEquipableActor) then
                        s.CanBeAttached=true
                        if not r.prioraBattery then
                            r.prioraBattery={m=m,enabled=m:GetCollisionEnabled(),vis=m:GetCollisionResponseToChannel(3),pawn=m:GetCollisionResponseToChannel(2)}
                        end
                        if m:GetCollisionResponseToChannel(2)~=0 then m:SetCollisionResponseToChannel(2,0) end
                        if m:GetCollisionResponseToChannel(3)~=2 then m:SetCollisionResponseToChannel(3,2) end
                        if m:GetCollisionEnabled()==0 then m:SetCollisionEnabled(1) end
                    elseif r.prioraBattery then
                        local o=r.prioraBattery
                        if v(o.m)then
                            o.m:SetCollisionResponseToChannel(3,o.vis);o.m:SetCollisionResponseToChannel(2,o.pawn)
                            if o.enabled==0 then o.m:SetCollisionEnabled(0)end
                        end
                        r.prioraBattery=nil
                    end
                end
                local moving=d and v(d.mesh) and v(d.item)
                if moving then
                    local owner=q.own and s or socket(d.slot)
                    moving=v(owner) and same(owner.AttachedCarEquipableActor,d.item)
                end
                if moving then
                    -- With mesh yaw -90, forward is mesh +Y, right is mesh -X.
                    local frame=frames[d]
                    if not frame then
                        local h=d.mesh
                        frame={p=h:K2_GetComponentLocation(),u=h:GetRightVector(),f=h:GetForwardVector(),w=h:GetUpVector()}
                        frames[d]=frame
                    end
                    local n=d.node
                    target=at(frame.p,frame.u,frame.f,frame.w,i-n.x,n.y-j,k-n.z)
                    front,up=frame.u,frame.w
                elseif v(q.hub) then
                    -- The suspension moves; keep both rim and tyre on the same centre.
                    target=q.hub:K2_GetComponentLocation()
                else target=at(p,x,y,z,i,j,k) end
                local shift=delta(m:K2_GetComponentLocation(),target)
                if not q.ready or shift>.08 or q.moving~=moving or (not q.ball and angleError(m,front,up)>.2) then
                    if moving then angle=kl:MakeRotFromXZ(front,up) end
                    m:K2_SetWorldLocationAndRotation(target,angle,false,{},true)
                end
                local size=vec(b[4],b[5],b[6])
                if q.ball then
                    local radius=math.min(size.X,size.Y,size.Z)
                    local gap=math.abs(m:GetScaledSphereRadius()-radius)
                    if gap>.05 then
                        local t=m:K2_GetComponentScale()
                        local scale=math.min(math.abs(t.X),math.abs(t.Y),math.abs(t.Z))
                        if scale>.001 then m:SetSphereRadius(radius/scale,false) end
                    end
                    if audit then extent=math.max(extent,math.abs(m:GetScaledSphereRadius()-radius)) end
                else
                    if not q.ready or delta(size,m:GetScaledBoxExtent())>.05 then
                        local t=m:K2_GetComponentScale()
                        if math.min(math.abs(t.X),math.abs(t.Y),math.abs(t.Z))>.001 then
                            m:SetBoxExtent(vec(size.X/math.abs(t.X),size.Y/math.abs(t.Y),size.Z/math.abs(t.Z)),false)
                        end
                    end
                    if audit then
                        extent=math.max(extent,delta(size,m:GetScaledBoxExtent()))
                        angular=math.max(angular,angleError(m,front,up))
                    end
                end
                q.ready,q.moving=true,moving
                if audit then
                    count=count+1
                    local e=delta(m:K2_GetComponentLocation(),target)
                    worst=math.max(worst,e)
                    if e>.15 or q.name=="Door_Front_L" or q.name=="Trunk" or q.name=="Battery" then
                        log(("%s offset %.2f -> %.3f cm"):format(q.name,shift,e))
                    end
                end
            end
        end
        if audit then
            log(("checked=%d maxDelta=%.3f sizeError=%.3f cm axes=%.3f deg"):format(count,worst,extent,angular))
            return count,worst,extent,angular
        end
    end
    r.priMarkers,r.markers=fit,fit
    return fit
end
function M.test(root,pc,r)
    if r.model~="Priora_game" then return end
    local update=M.attach(root,r)
    if r.updates then r.updates.priora_mount=update end
    return update(true)
end
return M

