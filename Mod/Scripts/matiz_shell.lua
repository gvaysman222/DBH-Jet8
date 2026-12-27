local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function log(s)print("[M-shell] "..s.."\n")end
local function loc(m,x,y,z)m:K2_SetRelativeLocation(vec(x,y,z),false,{},true)end
local function parent(m,base,x,y,z,yaw)
    if not same(m:GetAttachParent(),base) then assert(m:K2_AttachToComponent(base,FName("None"),0,0,0,false)) end
    m:K2_SetRelativeLocationAndRotation(vec(x,y,z),{Pitch=0,Yaw=yaw,Roll=0},false,{},true)
    m:SetWorldScale3D(vec(1,1,1))
end
local function hit(item,m,pos,ext)
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local o=item:AddComponentByClass(StaticFindObject("/Script/Engine.BoxComponent"),true,tm,false)
    o:SetCollisionEnabled(0)
    assert(o:K2_AttachToComponent(m,FName("None"),0,0,0,false))
    loc(o,table.unpack(pos));o:SetBoxExtent(vec(table.unpack(ext)),false)
    o:SetCollisionObjectType(16);o:SetCollisionResponseToAllChannels(0)
    o:SetCollisionResponseToChannel(3,2);o:SetCollisionResponseToChannel(2,0)
    o:SetCollisionEnabled(1)
    return o
end
function M.attach(root,r,import)
    if r.model~="Matiz_game" then return function()end end
    if r.shellUpdate then return r.shellUpdate end
    local c,p=r.car,r.parts
    local prim=StaticFindObject("/Script/Engine.PrimitiveComponent")
    local items,doors={},{}
    local function filter(item,hideTrace)
        if not v(item) or items[item:GetAddress()] then return end
        local list={}
        for _,raw in ipairs(item:K2_GetComponentsByClass(prim))do
            local o=raw:get()
            if v(o) then
                local isHidden=v(o.StaticMesh) and not o.StaticMesh:GetFullName():find("/Engine/Transient")
                list[#list+1]={m=o,old=o:GetCollisionResponseToChannel(2),vis=o:GetCollisionResponseToChannel(3),mask=hideTrace and isHidden}
            end
        end
        items[item:GetAddress()]={item=item,list=list}
    end
    local updated
    if import==true then
        local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
        updated=lib:glTFLoadAssetFromFilename(root.."Cars/Matiz_game.glb",false,{SceneScale=100,bAllowExternalFiles=false})
    end
    for _,k in ipairs({"FL","FR","RL","RR"})do
        local q=p["Door_"..k]
        local slot=c["CarDoor"..k]
        if q and v(q.mesh) and v(slot) then
            local front=k:sub(1,1)=="F"
            if not front and v(updated) then
                local mesh=updated:LoadStaticMesh(q.node.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
                assert(v(mesh) and q.mesh:SetStaticMesh(mesh))
            end
            local side=k:sub(2)=="L" and 1 or -1
            local target=hit(q.item,q.mesh,front and {-side*1.6,-53,-18} or {-side*2,-39,-9},front and {4,45,21} or {4,34,19})
            filter(q.item,true)
            local w=p["Glass_Door_"..k]
            if w then filter(w.item,true) end
            local mirror=front and p["Mirror_"..k:sub(2)]
            doors[k]={p=q,slot=slot,mirror=mirror,target=target}
        end
    end
    for _,name in ipairs({"CarEquipableV23","CarLightsV3_RL_TS_Rev","CarLightsV3_RL_TS_Rev1","CarItemContainerBoot","CarLightsV3_Interior","CarLightsV3_Interior1","CarLightsV3_Interior2","CarEquipableV27","CarMovableBoot","CarGlassBack"}) do
        local s=c[name];if v(s) then filter(s.AttachedCarEquipableActor,name~="CarItemContainerBoot")end
    end
    local bumper=p.Bumper_R
    if bumper and v(bumper.mesh) and v(bumper.item) then
        local n=bumper.node
        hit(bumper.item,bumper.mesh,{0,-168-n.x,32-n.z},{59,4,11})
    end
    local h=p.Hatch
    if h and v(h.item) and v(h.mesh) then
        local box=h.item.Box
        if v(box) then
            parent(box,h.mesh,0,-43,-52,0)
            box:SetBoxExtent(vec(43,5,21),false)
            box:SetCollisionResponseToChannel(3,2);box:SetCollisionResponseToChannel(2,0)
            box:SetCollisionEnabled(1)
        end
        hit(h.item,h.mesh,{0,-46,-46},{26,4,7})
    end
    -- Position the rear interaction slot on the moving, rendered hatch.
    local pane=c.CarGlassBack
    if h and v(pane) and v(h.mesh) then
        parent(pane,h.mesh,0,-24,-25,0)
        if v(pane.ShapeComponent) then pane.ShapeComponent:SetCollisionResponseToChannel(2,0) end
    end
    local initial=true
    local function update()
        if not v(c) then return end
        for k,d in pairs(doors)do
            local s,q=d.slot,d.p
            if d.mirror and v(d.mirror.mesh) and v(d.mirror.item) and not same(d.mirror.item:GetAttachParentActor(),q.item) and same(d.mirror.mesh:GetAttachParent(),q.mesh) and v(d.mirror.item.RootMeshComponent) then
                parent(d.mirror.mesh,d.mirror.item.RootMeshComponent,0,0,0,-90)
            end
            if v(s) and v(q.mesh) and v(q.item) and same(s.AttachedCarEquipableActor,q.item) then
                local n=q.node
                local a=s.RelativeLocation
                if initial or math.abs(a.X-n.x)+math.abs(a.Y-n.y)+math.abs(a.Z-n.z)>.1 or not same(q.mesh:GetAttachParent(),s) then
                    loc(s,n.x,n.y,n.z)
                    s.BaseRelativeTransform.Translation=vec(n.x,n.y,n.z)
                    parent(q.mesh,s,0,0,0,-90)
                    if initial then log(k.." hinge "..n.x.." "..n.y.." "..n.z)end
                end
                local b=d.mirror
                if b and v(b.item) and v(b.mesh) and same(b.item:GetAttachParentActor(),q.item) and not same(b.mesh:GetAttachParent(),q.mesh) then
                    parent(b.mesh,q.mesh,n.y-b.node.y,b.node.x-n.x,b.node.z-n.z,0)
                end
                d.active=true
            elseif d.active and v(q.item) and v(q.mesh) then
                parent(q.mesh,q.item.RootMeshComponent,0,0,0,-90)
                d.active=false
            end
        end
        for _,it in pairs(items)do
            if v(it.item) then
                local on=v(it.item:GetAttachParentActor())
                for _,a in ipairs(it.list)do
                    local m=a.m
                    if v(m) then
                        if on then
                            if m:GetCollisionResponseToChannel(2)~=0 then m:SetCollisionResponseToChannel(2,0)end
                            if a.mask and m:GetCollisionResponseToChannel(3)~=0 then m:SetCollisionResponseToChannel(3,0)end
                        elseif it.on then
                            m:SetCollisionResponseToChannel(2,a.old)
                            if a.mask then m:SetCollisionResponseToChannel(3,a.vis)end
                        end
                    end
                end
                it.on=on
            end
        end
        initial=false
    end
    r.shellUpdate=update
    update()
    return update
end
function M.run(root,pc,r,live)
    live.updates.matizShell=M.attach(root,r,true)
    log("hinges and hatch installed")
end
return M
