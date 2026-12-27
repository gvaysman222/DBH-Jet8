-- LC200 installation queries. Only change receiver shapes, never item roots,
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
local function log(s)print("[LC-slots] "..s.."\n")end
function M.attach(root,r)
    if r.model~="LC200_game" then return function()end end
    if r.lcMarkers then return r.lcMarkers end
    local cfg=assert(loadfile(root.."Platforms/LC200_game.lua","t",{}))()
    local defs=assert(loadfile(root.."Platforms/LC200Slots.lua","t",{}))()
    local c,org=r.car,r.origin
    defs.Steering[1],defs.Steering[2],defs.Steering[3]=76.1-org.X,-42.4-org.Y,120.65-org.Z
    local box=StaticFindObject("/Script/Engine.BoxComponent")
    local sphere=StaticFindObject("/Script/Engine.SphereComponent")
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local points,keys,turn={}, {},0
    local function socket(k)return r.sockets and r.sockets[k] or c[k]end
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
                if n=="Hood" or n=="Hatch" or n:find("^Door_") then
                    base=r.parts[n];owns=true
                elseif n=="HatchGlass" or n=="Plate_R" then
                    base=r.parts.Hatch
                elseif n:find("^Wheel_") then
                    hub=s
                end
                register(s,n,base,owns,hub)
            end
        end
        for _,tag in ipairs({"FL","FR","RL","RR"}) do
            local d=r.parts["Door_"..tag]
            local holder=socket("CarDoor"..tag)
            local hub=socket("CarWheel"..tag:gsub("^R","B"))
            local door=v(holder) and holder.AttachedCarEquipableActor
            local rim=v(hub) and hub.AttachedCarEquipableActor
            owners[#owners+1]={slot=holder,id=v(door) and door:GetAddress() or false}
            owners[#owners+1]={slot=hub,id=v(rim) and rim:GetAddress() or false}
            if v(door) and d and same(door,d.item) then
                register(door.CarEquipableV2,"Glass_Door_"..tag,d)
                if tag:sub(1,1)=="F" then register(door.CarEquipableV3,"Mirror_"..tag:sub(2),d) end
            end
            if v(rim) then register(rim.CarWheelyV2,"Wheel_"..tag,nil,false,hub) end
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
    local ok,accelerate=pcall(function()return require("native_perf").create(root,r)end)
    if not ok then accelerate=nil end
    r.cppMounts=accelerate~=nil
    local function fit(audit)
        if not v(c) then return end
        turn=turn+1
        if turn==1 or changed() or audit or turn==12 then collect() end
        local all=audit or turn==1 or turn%24==0
        if not audit and accelerate then
            local good,applied=pcall(accelerate,points,all,false)
            if good and applied then return end
            log("C++ unavailable, using Lua")
            accelerate=nil;r.cppMounts=false;all=true
        end
        local p,x,y,z=c:K2_GetActorLocation(),c:GetActorForwardVector(),c:GetActorRightVector(),c:GetActorUpVector()
        local rot=c:K2_GetActorRotation()
        local count,worst,extent,angular=0,0,0,0
        local frames={}
        for _,q in ipairs(points) do
            local b,m,s,d=q.b,q.m,q.s,q.base
            if v(m) and v(s) and (all or not q.ready or d or q.service or q.hub or not v(s.AttachedCarEquipableActor)) then
                local i,j,k=b[1]+org.X,b[2]+org.Y,b[3]+org.Z
                local target,angle,front,up=nil,rot,x,z
                local moving=d and v(d.mesh) and v(d.item)
                if moving then
                    local owner=q.own and s or socket(d.slot or "CarMovableBoot")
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
                    if e>.15 or q.name=="Door_FL" or q.name=="HatchGlass" then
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
    r.lcMarkers,r.markers=fit,fit
    return fit
end
function M.test(root,pc,r)
    if r.model~="LC200_game" then return end
    local update=M.attach(root,r)
    if r.updates then r.updates.lc_mount=update end
    return update(true)
end
return M

