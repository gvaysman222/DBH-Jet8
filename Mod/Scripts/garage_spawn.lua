-- Called only by the local command handler, on the game thread.
-- Requests are authoritative and scoped to the active world.
local G={}
local Store=require("standalone_store")
local function valid(a)return (type(a)=="userdata" or type(a)=="table") and a:IsValid()end
local function same(a,b)return valid(a) and valid(b) and a:GetAddress()==b:GetAddress() end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local transparent={R=0,G=0,B=0,A=0}
-- VehicleMesh space (includes the GLB offsets): front, rear, half-width,
-- body height, spawn clearance, axle Xs, half-track.
local sizes={
    Matiz_game={183,-168,88,142,22,116.6,-117.4,65},
    Priora_game={208,-222,94,135,24,123.8,-125.4,71},
    LC200_game={271,-236,117,190,27,169,-116,81}
}
local choices={{610,0},{630,410},{630,-410},{0,515},{0,-515},{-640,0},
    {-620,420},{-620,-420},{1020,0},{980,-475},{980,475},{-1010,0}}
local function admit(s,runtime)
    assert(s and s.ready and not s.closed and not s.failed,"session not ready")
    local pc=s.pc
    assert(valid(pc) and pc:HasAuthority() and pc:GetFullName():find("L_MainLevel",1,true),"host in game required")
    assert(s.role=="host" or s.role=="solo","host required")
    if runtime then assert(runtime:canSpawn() and runtime:host()==s,"inactive session") end
    local gi=require("UEHelpers").GetGameInstance()
    assert(valid(gi) and Store.guid(gi.GUIDSaveActual)==s.world,"world mismatch")
    local lib=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local solo=lib:IsStandalone(pc)
    assert((solo and s.role=="solo")or(not solo and s.role=="host"),"wrong session mode")
    local pawn=pc.Pawn
    assert(valid(pawn) and pawn:IsA(StaticFindObject("/Script/Engine.Character")),"stand outside vehicle")
    assert(not valid(pc.ItemBaseInHand) and valid(pc.PlayerCameraManager),"empty hands required")
    return lib,pc,pawn
end
local function terrain(lib,pc,x,y,z,ignore)
    local h={}
    if not lib:LineTraceSingle(pc,vec(x,y,z+125),vec(x,y,z-210),0,false,ignore or {},0,h,not ignore,transparent,transparent,0)then return end
    -- UE4SS can read the packed penetration flag as true on a blocking
    -- floor hit. Reject an actual initial overlap using hit time and depth.
    if (h.Time and h.Time<=.0001) or (h.PenetrationDepth or 0)>.01
       or (h.bStartPenetrating and (h.Distance or 0)<.1) or not h.ImpactNormal or h.ImpactNormal.Z<.98 or not h.ImpactPoint then return end
    local component=h.Component and h.Component:get()
    if not valid(component) then return end
    local kind=component:GetCollisionObjectType()
    if kind~=0 and not (kind==1 and component:GetFullName():find("L_SpawnHouse",1,true)) then return end
    local ground=h.ImpactPoint.Z
    if math.abs(ground-z)>100 then return end
    return ground
end
local function occupied(lib,pc,pos,yaw,extent,ignore)
    local endPos=vec(pos.X,pos.Y,pos.Z+1)
    local rot={Pitch=0,Yaw=yaw,Roll=0}
    -- Visibility plus object channels. Some carried props and pawns ignore one of them.
    local blocked=lib:BoxTraceSingle(pc,pos,endPos,extent,rot,0,false,ignore or {},0,{},false,transparent,transparent,0)
    if blocked~=false then return true end
    -- Reverb zones overlap object queries throughout every starting garage.
    -- Never append them to the factory tree, which is consumed by the swap.
    local exclusions={}
    for _,o in ipairs(ignore or {}) do exclusions[#exclusions+1]=o end
    for _=1,6 do
        local hit={}
        if lib:BoxTraceSingleForObjects(pc,pos,endPos,extent,rot,{0,1,2,3,4,5},false,exclusions,0,hit,false,transparent,transparent,0)==false then return false end
        local m=hit.Component and hit.Component:get()
        if not valid(m) or m:GetCollisionEnabled()~=1 or m:GetCollisionResponseToChannel(4)~=0 or m:GetCollisionResponseToChannel(2)~=0 then return true end
        local o=m:GetOwner()
        if not valid(o)then return true end
        local class=o:GetClass():GetFullName()
        if class~="Class /Script/AkAudio.AkReverbZone"and class~="BlueprintGeneratedClass /Game/BP/ConvolutionBox/ConvolutionBox.ConvolutionBox_C"then return true end
        exclusions[#exclusions+1]=o
    end
    return true
end
local function location(lib,pc,pawn,s,model,anchor)
    local spec=assert(sizes[model],"unknown model")
    local a=pawn:K2_GetActorLocation()
    local yaw=pc.PlayerCameraManager:GetCameraRotation().Yaw
    if anchor then
        local p=anchor:K2_GetActorLocation()
        a=vec(p.X,p.Y,p.Z+76);yaw=anchor:K2_GetActorRotation().Yaw
    end
    local t=math.rad(yaw)
    local co,si=math.cos(t),math.sin(t)
    local function point(i,j,z)return vec(a.X+i*co-j*si,a.Y+i*si+j*co,z)end
    local nearby={}
    local w=pc:GetWorld()
    for _,cls in ipairs({"VehicleSystemBase","CarItemEquipableActor_C","Character"})do
        for _,o in ipairs(FindAllOf(cls) or {})do
            if valid(o) and same(w,o:GetWorld()) then
                local q=o:K2_GetActorLocation()
                if (a.X-q.X)^2+(a.Y-q.Y)^2<2000^2 and math.abs(a.Z-q.Z)<450 then
                    local pad=cls=="VehicleSystemBase" and 340 or 80
                    nearby[#nearby+1]={q.X,q.Y,q.Z,pad}
                end
            end
        end
    end
    local dx=(spec[1]+spec[2])*.5
    local hx,hy=(spec[1]-spec[2])*.5+27,spec[3]+30
    local function clear(x,y)
        local p=point(x+dx,y,a.Z)
        for _,b in ipairs(nearby)do
            local u,v=b[1]-p.X,b[2]-p.Y
            if math.abs(u*co+v*si)<hx+b[4] and math.abs(v*co-u*si)<hy+b[4]then return false end
        end
        return true
    end
    local corners={{0,0}}
    for _,sign in ipairs({-1,1})do
        corners[#corners+1]={spec[6],spec[8]*sign}
        corners[#corners+1]={spec[7],spec[8]*sign}
        corners[#corners+1]={spec[1],spec[3]*sign}
        corners[#corners+1]={spec[2],spec[3]*sign}
    end
    local places=anchor and {{0,485},{0,-485},{680,0},{-680,0},{540,485},{540,-485},{-540,485},{-540,-485}} or choices
    for _,o in ipairs(places)do
        local x,y=o[1],o[2]
        if clear(x,y) then
            local top,low=-math.huge,math.huge
            local good=true
            for _,d in ipairs(corners)do
                local p=point(x+d[1],y+d[2],a.Z)
                local z=terrain(lib,pc,p.X,p.Y,a.Z-94)
                if not z then good=false;break end
                top=math.max(top,z);low=math.min(low,z)
                if top-low>17 then good=false;break end
            end
            if good then
                local height=spec[4]+spec[5]+32
                if not occupied(lib,pc,point(x+dx,y,top+height*.5+4),yaw,vec(hx,hy,height*.5)) then
                    return point(x,y,top+spec[5]),yaw
                end
            end
        end
    end
    error("no clear, level parking bay")
end
local function spawn(s,model,runtime)
    local lib,pc,pawn=admit(s,runtime)
    assert(sizes[model],"unknown vehicle")
    local a=pawn:K2_GetActorLocation()
    for id,r in pairs(s.rigs)do
        if r.model==model and valid(r.base or r.car)then
            local p=(r.base or r.car):K2_GetActorLocation()
            if (p.X-a.X)^2+(p.Y-a.Y)^2+(p.Z-a.Z)^2<800^2 then
                return nil,"already nearby "..id
            end
        end
    end
    local pos,yaw=location(lib,pc,pawn,s,model)
    local r,err=s:spawn(model,pos,yaw)
    if r then
        print(("[Jet8-garage] %s %s x=%.1f y=%.1f z=%.1f yaw=%.1f\n"):format(model,r.id or Store.guid(r.car.GuidGarage)or "pending",pos.X,pos.Y,pos.Z,yaw))
    end
    return r,err
end
-- Strict replacement: no secondary parking locations. Only the inspected
-- factory tree is excluded; floor, wall, pawn and other props remain blocking.
function G.exact(lib,pc,model,dada,ignore)
    local a=dada:K2_GetActorLocation()
    local r=dada:K2_GetActorRotation()
    assert(math.abs(r.Pitch)<4 and math.abs(r.Roll)<4,"starter is tilted")
    local yaw=r.Yaw
    local t=math.rad(yaw)
    local co,si=math.cos(t),math.sin(t)
    local spec=assert(sizes[model],"unknown model")
    local function point(x,y,z)return vec(a.X+x*co-y*si,a.Y+x*si+y*co,z)end
    local top,low=-math.huge,math.huge
    local function support(x,y)
        local p=point(x,y,a.Z)
        local z=terrain(lib,pc,p.X,p.Y,a.Z,ignore)
        assert(z,("unsupported starter position %s %s"):format(x,y))
        top=math.max(top,z);low=math.min(low,z)
    end
    support(0,0)
    for _,sign in ipairs({-1,1}) do
        support(spec[6],spec[8]*sign);support(spec[7],spec[8]*sign)
        support(spec[1],spec[3]*sign);support(spec[2],spec[3]*sign)
    end
    local minZ=({Matiz_game=7.6,Priora_game=9.8,LC200_game=2.5})[model]
    assert(top-low<=9 and a.Z-top>=minZ-.5 and a.Z-low<=42,"unsafe factory height")
    local offset=(spec[1]+spec[2])*.5
    local hx,hy=(spec[1]-spec[2])*.5+6,spec[3]+6
    -- Also check actor centres against the footprint. A nonblocking pickup
    -- can evade both trace channels. The only exceptions are the verified tree.
    local excluded={}
    for _,o in ipairs(ignore)do excluded[o:GetAddress()]=true end
    for _,name in ipairs({"VehicleSystemBase","Character","CarItemEquipableActor_C"})do
        for _,o in ipairs(FindAllOf(name) or {})do
            if valid(o) and not excluded[o:GetAddress()] and same(pc:GetWorld(),o:GetWorld())then
                local p=o:K2_GetActorLocation()
                local x,y=p.X-a.X,p.Y-a.Y
                local pad=name=="VehicleSystemBase" and 235 or 32
                assert(math.abs(x*co+y*si-offset)>hx+pad or math.abs(y*co-x*si)>hy+pad or
                    p.Z<low-25 or p.Z>top+spec[4]+50,"unrelated actor near starter "..tostring(o.GetFName and o:GetFName():ToString() or "object"))
            end
        end
    end
    local half=(spec[4]+a.Z-top+9)*.5
    assert(not occupied(lib,pc,point(offset,0,top+half+2.5),yaw,vec(hx,hy,half),ignore),"occupied starter area")
    return vec(a.X,a.Y,a.Z),yaw
end
G.admit,G.terrain,G.occupied,G.location=admit,terrain,occupied,location
function G.spawn(s,model,runtime)
    local ok,r,err=pcall(spawn,s,model,runtime)
    if not ok then return nil,tostring(r) end
    return r,err
end
return G

