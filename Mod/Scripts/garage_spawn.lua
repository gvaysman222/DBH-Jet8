-- Called only by the local command handler, on the game thread.
-- Stock worlds, legacy tests and non-authoritative clients never spawn cars.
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
    local name=gi.SaveName:ToString()
    local lib=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local solo=lib:IsStandalone(pc)
    assert((solo and s.role=="solo" and name:match("^Jet8Solo%d*$")) or
        (not solo and s.role=="host" and name:match("^Jet8Coop%d*$")),"wrong save")
    local pawn=pc.Pawn
    assert(valid(pawn) and pawn:IsA(StaticFindObject("/Script/Engine.Character")),"stand outside vehicle")
    assert(not valid(pc.ItemBaseInHand) and valid(pc.PlayerCameraManager),"empty hands required")
    return lib,pc,pawn
end
local function terrain(lib,pc,x,y,z)
    local h={}
    if not lib:LineTraceSingle(pc,vec(x,y,z+125),vec(x,y,z-210),0,false,{},0,h,true,transparent,transparent,0)then return end
    if h.bStartPenetrating or not h.ImpactNormal or h.ImpactNormal.Z<.98 or not h.ImpactPoint then return end
    local component=h.Component and h.Component:get()
    if not valid(component) or component:GetCollisionObjectType()~=0 then return end
    local ground=h.ImpactPoint.Z
    if math.abs(ground-z)>100 then return end
    return ground
end
local function occupied(lib,pc,pos,yaw,extent)
    local endPos=vec(pos.X,pos.Y,pos.Z+1)
    local rot={Pitch=0,Yaw=yaw,Roll=0}
    -- Visibility plus object channels. Some carried props and pawns ignore one of them.
    local blocked=lib:BoxTraceSingle(pc,pos,endPos,extent,rot,0,false,{},0,{},false,transparent,transparent,0)
    if blocked~=false then return true end
    return lib:BoxTraceSingleForObjects(pc,pos,endPos,extent,rot,{0,1,2,3,4,5},false,{},0,{},false,transparent,transparent,0)~=false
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
        if r.model==model and valid(r.base)then
            local p=r.base:K2_GetActorLocation()
            if (p.X-a.X)^2+(p.Y-a.Y)^2+(p.Z-a.Z)^2<800^2 then
                return nil,"already nearby "..id
            end
        end
    end
    local pos,yaw=location(lib,pc,pawn,s,model)
    local r,err=s:spawn(model,pos,yaw)
    if r then
        print(("[Jet8-garage] %s %s x=%.1f y=%.1f z=%.1f yaw=%.1f\n"):format(model,r.id,pos.X,pos.Y,pos.Z,yaw))
    end
    return r,err
end
G.admit,G.terrain,G.occupied,G.location=admit,terrain,occupied,location
function G.spawn(s,model,runtime)
    local ok,r,err=pcall(spawn,s,model,runtime)
    if not ok then return nil,tostring(r) end
    return r,err
end
return G
