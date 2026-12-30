-- Read-only discovery of replicated gameplay objects. Run on the game thread.
local N=require("network")
local U={}
local function v(o)return (type(o)=="userdata" or type(o)=="table") and o:IsValid()end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function str(q)return type(q)=="string" and q or q:ToString()end
local function cls(a)return str(a:GetClass():GetFName())end
function U.context(pc,gi)
    if not v(pc) or not v(gi) or not pc:GetFullName():find("L_MainLevel",1,true) then return end
    local w=pc:GetWorld()
    if not v(w) then return end
    local sys=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
    local solo=sys:IsStandalone(pc)
    local state={standalone=solo,level=true,token=w:GetAddress(),ready=v(pc.Pawn),pc=pc}
    if pc:HasAuthority() then
        state.role=solo and "solo" or "host"
        state.world=N.guid(gi.GUIDSaveActual)
    elseif not solo then state.role="client" end
    return state
end
function U.jet(a,authority)
    return v(a) and a:HasAuthority()==authority and cls(a)=="CarItemEquipableActor_C" and a.CarPart==108 and N.guid(a.GuidUnique) or nil
end
function U.car(a,world)
    return v(a) and not a:HasAuthority() and same(world,a:GetWorld()) and cls(a)==N.base and v(a.VehicleMesh)
end
function U.identify(a,defs)
    local classes=StaticFindObject("/Script/Engine.SceneComponent")
    local list={}
    for _,raw in ipairs(a:K2_GetComponentsByClass(classes)) do
        local m=raw:get()
        if v(m) and same(m:GetOwner(),a) and same(m:GetAttachParent(),a.VehicleMesh) then
            local p=m.RelativeLocation
            list[#list+1]={slot=m,class=cls(m),pos={X=p.X,Y=p.Y,Z=p.Z}}
        end
    end
    local guid=N.guid(a.GuidGarage)
    local match=N.recognize(defs,guid,list)
    if match then match.base=a;match.id=guid end
    return match
end
function U.discover(pc,defs)
    local world=pc:GetWorld()
    local cars={}
    for _,a in ipairs(FindAllOf("AVS_Template_Vehicle_C") or {}) do
        if U.car(a,world) then
            local ok,match=pcall(U.identify,a,defs)
            if ok and match then cars[a:GetAddress()]=match end
        end
    end
    return cars
end
-- Require a physically attached actor from the same world, not just a
-- transient property pointer. Never borrow a loose item or another car's part.
local function linked(s,owner)
    if not v(s) or not same(s:GetOwner(),owner) then return end
    local a=s.AttachedCarEquipableActor
    if not v(a) or a:HasAuthority() or not same(owner:GetWorld(),a:GetWorld()) or
        not same(a:GetAttachParentActor(),owner) or not v(a.RootMeshComponent)then return end
    if v(a.ParentCarEquipableV2) and not same(a.ParentCarEquipableV2,s) then return end
    if a.CarPart and s.CarPart and s.CarPart~=0 and a.CarPart~=s.CarPart then return end
    return a
end
function U.slots(match)
    local slots={}
    local function add(k,s,owner)
        local item=linked(s,owner)
        if item then slots[k]=s end
        return item
    end
    for k,s in pairs(match.slots)do
        if k:match("^Car") and k~="CarMovableGasHatch" then
            local item=add(k,s,match.base)
            if item and k:match("^CarDoor") then
                add(k..".CarEquipableV2",item.CarEquipableV2,item)
                if k:match("^CarDoorF")then add(k..".CarEquipableV3",item.CarEquipableV3,item) end
            elseif item and k:match("^CarWheel") then
                add(k..".CarWheelyV2",item.CarWheelyV2,item)
            end
        end
    end
    return slots
end
function U.jets(pc)
    local world=pc:GetWorld()
    local list={}
    for _,a in ipairs(FindAllOf("CarItemEquipableActor_C") or {})do
        if v(a) and a.CarPart==108 and same(world,a:GetWorld()) then
            local id=U.jet(a,false)
            if id and id:sub(1,8)==("%08x"):format(N.jetPrefix) then
                if list[id]~=nil then list[id]=false else list[id]=a end
            end
        end
    end
    return list
end
-- Local, query-only pickup mesh on the actual replicated Jet8 actor.
-- The host owns the simulating body, inventory, charge and attachment.
function U.showJet(root,a,car,model)
    if not v(a) or a:HasAuthority() or cls(a)~="CarItemEquipableActor_C" then return end
    local parent=car and car.VehicleMesh or a.RootComponent
    if not v(parent) then return end
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local asset=lib:glTFLoadAssetFromFilename(root.."Jet8.glb",false,{SceneScale=100,bAllowExternalFiles=false})
    if not v(asset)then return end
    local mesh=asset:LoadStaticMesh(0,{bBuildSimpleCollision=true,bBuildComplexCollision=false})
    if not v(mesh)then return end
    local function vec(x,y,z)return {X=x,Y=y,Z=z}end
    local pos=vec(0,0,0)
    if car then
        local data=assert(loadfile(root.."Cars/roof_surface.lua","t",{}))()[model]
        if data then pos=vec(data.jet[1],0,data.jet[2])
        else parent=a.RootComponent;pos=vec(51.9,0,-29.4)end
    end
    local o=a:AddComponentByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"),true,
        {Translation=pos,Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)},false)
    if not v(o) then return end
    local previous=a.RootMeshComponent
    local ok,err=pcall(function()
        o:SetCollisionEnabled(0);o:SetGenerateOverlapEvents(false);o:SetMobility(2)
        assert(o:SetStaticMesh(mesh) and o:K2_AttachToComponent(parent,FName("None"),0,0,0,false))
        o:K2_SetRelativeLocationAndRotation(pos,{Pitch=0,Yaw=-90,Roll=0},false,{},true)
        o:SetWorldScale3D(vec(1.5,1.5,1.5))
        require("native").paint(o)
        o:SetCollisionObjectType(16)
        o:SetCollisionResponseToAllChannels(0)
        for _,channel in ipairs({3,16})do o:SetCollisionResponseToChannel(channel,2)end
        o:SetCollisionEnabled(1)
        -- The host creates RootMeshComponent at runtime. Some clients receive
        -- only the pivot. Give native pickup a local target in this case.
        if not v(previous)then
            local ok=pcall(function()a.RootMeshComponent=o end)
            if not ok then print("[J8Sync] Jet8 local mesh reference unavailable\n")end
        end
        print("[J8Sync] Jet8 query enabled "..(car and "mounted" or "loose").."\n")
    end)
    local function release()
        if v(o) then
            o:SetCollisionEnabled(0)
            if v(a) and same(a.RootMeshComponent,o)then
                pcall(function()a.RootMeshComponent=previous end)
            end
            o:SetVisibility(false,false);o:K2_DestroyComponent(o)
        end
    end
    if not ok then release();print("[J8Sync] Jet8 mesh "..tostring(err).."\n");return end
    return release,o
end
U.valid=v;U.same=same
return U


