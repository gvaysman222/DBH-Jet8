local L=require("standalone_layout")
local V={}
local function v(a)return a and a:IsValid() end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress() end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function tm()return {Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}end
local axis={Pitch=0,Yaw=-90,Roll=0}
local function remove(p)
    if v(p.mesh) then
        p.mesh:SetVisibility(false,false)
        p.mesh:K2_DestroyComponent(p.mesh)
    end
    for _,t in ipairs(p.hidden or {})do
        if v(t[1])then t[1]:SetVisibility(t[2],false);t[1]:SetHiddenInGame(t[3],false)end
    end
end
function V.release(r)
    for _,p in pairs(r.parts)do pcall(remove,p) end
    r.parts={}
end
function V.start(root,r)
    local layout,car=r.layout,r.base
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local sc=StaticFindObject("/Script/Engine.StaticMeshComponent")
    local paint=require("paint_mesh")
    local map,source,order={},{},{}
    local function add(name)
        local cfg=assert(loadfile(root.."Cars/"..name..".lua","t",{}))()
        for _,n in ipairs(cfg.nodes)do
            n.x=n.x+r.origin.X;n.y=n.y+r.origin.Y;n.z=n.z+r.origin.Z
            if not map[n.name] then order[#order+1]=n.name end
            map[n.name]={file=cfg.file,n=n,palette=cfg.palette}
        end
    end
    add(r.model)
    add((r.model:gsub("_game","_trim")))
    local lc=r.model=="LC200_game"
    if lc then
        add("LC200_wheels");add("LC200LOD");add("LC200RimLOD");r.lcDirect=true
    elseif r.model=="Priora_game" then add("PrioraBay")
    else add("MatizBody");add("MatizBay");add("MatizMotor") end
    -- Reused components can still contain the inverse scale of their last
    -- parent. Rebuild the pose from the manifest, even if the actor is the
    -- same. Absolute scale affects only this locally drawn child mesh.
    local function pose(p,name,owner,key)
        local m,n=p.mesh,p.node
        local wheel=lc and (name:match("^Tire_") or name:match("^Rim_"))
        local scale=wheel and 35.8/40.0641 or 1
        local y=wheel and (n.y<0 and -81 or 81) or n.y
        local pos=vec(n.x,y,n.z)
        if r.loose then
            local zone=layout.zones[layout.byKey[key].node]
            pos=zone and vec(n.x-zone[1],y-zone[2],n.z-zone[3])or vec(0,0,0)
        end
        local parent=r.loose and owner.RootMeshComponent or car.VehicleMesh
        local lockScale=key and (r.donorPeer or (r.client and r.loose))
        if lockScale then
            p.displayScale=scale
            m:SetAbsolute(false,false,true)
        end
        assert(m:K2_AttachToComponent(parent,FName("None"),0,0,0,false))
        m:K2_SetRelativeLocationAndRotation(pos,axis,false,{},true)
        if key then
            assert(v(owner.RootMeshComponent),"missing root for "..key)
            if not lockScale and wheel then m:SetRelativeScale3D(vec(scale,scale,scale))end
            if not r.loose then
                assert(m:K2_AttachToComponent(owner.RootMeshComponent,FName("None"),1,1,lockScale and 0 or 1,false))
            end
            if lockScale then m:SetRelativeScale3D(vec(scale,scale,scale))end
        end
    end
    local function render(name,owner,key,replacement)
        local reused=key and r.pool and r.pool.take(owner,name,key)
        if reused then
            reused.slot=key;reused.node=map[name].n;reused.lastYaw=nil;reused.geometry=replacement;reused.finishSeq=nil
            r.parts[name]=reused
            pose(reused,name,owner,key)
            return
        end
        local src=map[name]
        local seat=name:find("^Seat_") and require("vehicle_classes").seat(root,owner)
        local geometry=replacement or seat or src
        local data=source[geometry.file]
        if not v(data) then
            data=lib:glTFLoadAssetFromFilename(root.."Cars/"..geometry.file,false,{SceneScale=100,bAllowExternalFiles=false})
            assert(v(data),geometry.file);source[geometry.file]=data
        end
        local n=src.n
        local geo=data:LoadStaticMesh(geometry.n.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
        assert(v(geo),name)
        local m=owner:AddComponentByClass(sc,true,tm(),false)
        assert(v(m),"component "..name)
        local p={mesh=m,node=n,item=owner,slot=key,hidden={},geometry=replacement}
        r.parts[name]=p
        m:SetMobility(2);m:SetGenerateOverlapEvents(false);m:SetCollisionEnabled(0)
        assert(m:SetStaticMesh(geo))
        paint(m,geometry.n,geometry.palette)
        pose(p,name,owner,key)
        if key then
            for _,raw in ipairs(owner:K2_GetComponentsByClass(sc))do
                local q=raw:get()
                if v(q) and not same(q,m) and v(q.StaticMesh) and not q.StaticMesh:GetFullName():find("/Engine/Transient")
                    and not same(q,owner.Caps) then
                    p.hidden[#p.hidden+1]={q,q:IsVisible(),q.bHiddenInGame}
                    q:SetVisibility(false,false);q:SetHiddenInGame(true,false)
                end
            end
        end
    end
    -- Two phases handle transfers in either scan order, including a seat
    -- removed from one vehicle and installed in another on the same tick.
    if r.pool then
        function r.withdraw()
            for name,p in pairs(r.parts)do
                if p.slot and not same(p.item,L.item(r,p.slot))then
                    if not r.pool.keep(p,name)then remove(p)end
                    r.parts[name]=nil
                end
            end
        end
    end
    local function redraw()
        local changed=false
        for _,name in ipairs(order)do
            -- Priora and LC200 use the actual DBH engine on the host. The
            -- source GLB engine includes non-removable underhood geometry.
            local nativeEngine=name=="Engine" and r.model~="Matiz_game" and (r.donorPeer or r.loose)
            if nativeEngine then
                if r.pool then
                    local item=L.item(r,"CarMotorV2")
                    local prior=item and r.pool.take(item,name,"CarMotorV2")
                    if prior then remove(prior)end
                end
            elseif name~="FuelDoor" and not name:match("^Brake_") and not (lc and name:match("^Wheel_")) then
                local key=layout.byNode[name]
                local owner=car
                if r.loose then owner=key==r.loose and car or nil
                elseif key then owner=L.item(r,key) end
                local p=r.parts[name]
                local replacement
                if key and r.net and v(owner)then
                    replacement=require("coop_geometry").source(root,r,owner,name,key)
                end
                if p and (not same(p.item,owner) or not v(p.mesh) or (replacement and p.geometry~=replacement))then
                    remove(p);r.parts[name]=nil;p=nil;changed=true
                end
                -- A vacant slot must not leave a permanent model on the chassis.
                if not p and v(owner) then
                    render(name,owner,key,replacement)
                    changed=true
                elseif p and r.donorPeer then
                    for _,t in ipairs(p.hidden)do
                        local m=t[1]
                        if v(m)and (m:IsVisible()or not m.bHiddenInGame)then
                            m:SetVisibility(false,false);m:SetHiddenInGame(true,false)
                        end
                    end
                end
            end
        end
        if changed then r.partsRevision=(r.partsRevision or 0)+1 end
        return changed
    end
    r.refresh=redraw
    return redraw()
end
return V
