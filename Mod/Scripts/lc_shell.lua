local M={}
local function v(o)return o and o:IsValid()end
local function same(a,b)return v(a)and v(b)and a:GetAddress()==b:GetAddress()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function snap(m,s,p,yaw)
    if not same(m:GetAttachParent(),s)then assert(m:K2_AttachToComponent(s,FName("None"),0,0,0,false))end
    m:K2_SetRelativeLocationAndRotation(p,{Pitch=0,Yaw=yaw,Roll=0},false,{},true)
    m:SetWorldScale3D(vec(1,1,1))
end
function M.attach(root,r)
    if r.model~="LC200_game"then return function()end end
    if r.lcShell then return r.lcShell end
    local c,p=r.car,r.parts
    local boxes,doors,original={}, {},{}
    local cls=StaticFindObject("/Script/Engine.BoxComponent")
    local function support(owner,parent,xyz,ext,channels,item)
        local t={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
        local m=owner:AddComponentByClass(cls,true,t,false)
        m:SetCollisionEnabled(0);m:SetGenerateOverlapEvents(false)
        snap(m,parent,xyz,0)
        m:SetBoxExtent(ext,false);m:SetCollisionObjectType(item and 16 or 1)
        m:SetCollisionResponseToAllChannels(0)
        for _,k in ipairs(channels)do m:SetCollisionResponseToChannel(k,2)end
        m:SetCollisionEnabled(1);boxes[#boxes+1]=m
        return m
    end
    local function filter(item)
        if not v(item)then return end
        local cls=StaticFindObject("/Script/Engine.PrimitiveComponent")
        for _,raw in ipairs(item:K2_GetComponentsByClass(cls))do
            local o=raw:get()
            if v(o) and o:GetCollisionResponseToChannel(2)==2 then
                original[#original+1]={m=o,item=item}
                o:SetCollisionResponseToChannel(2,0)
            end
        end
    end
    local surface=r.roofData
    if surface then
        for _,o in ipairs(surface.layers)do
            if v(o)then o:SetCollisionResponseToChannel(18,2);o:SetCollisionResponseToChannel(2,0)end
        end
        r.deck=support(c,c.VehicleMesh,vec(-79,0,180.2),vec(96,65,1.3),{2,18})
        support(c,c.VehicleMesh,vec(-184,0,177.7),vec(8.5,72,2.1),{18})
        support(c,c.VehicleMesh,vec(66,0,168.2),vec(6,73,2.2),{18})
        support(c,c.VehicleMesh,vec(38,0,172),vec(22,65,2.1),{2,18})
    end
    local jet=c.FlightReactor
    if v(jet) and v(jet.ShapeComponent)then jet.ShapeComponent:SetCollisionResponseToChannel(2,0)end
    for _,k in ipairs({"Bumper_R","Bumper_F","Windshield","HatchGlass","Hatch","Plate_R","TailLamp_L","TailLamp_R","Hood"})do
        local q=p[k]
        if q and not same(q.item,c)then filter(q.item)end
    end
    for _,k in ipairs({"FL","FR","RL","RR"})do
        local d=p["Door_"..k]
        local s=c["CarDoor"..k]
        if d and v(d.item) and v(s)then
            local n=d.node
            local side=k:sub(2)=="L"and 1 or -1
            local front=k:sub(1,1)=="F"
            local mirror=front and p["Mirror_"..k:sub(2)]
            local q=s.RelativeLocation
            local hinge=vec(n.x,n.y,q.Z)
            local shadow=s.BaseRelativeTransform
            s:K2_SetRelativeLocation(hinge,false,{},true)
            shadow.Translation=hinge
            doors[#doors+1]={s=s,d=d,m=mirror,z=n.z-hinge.Z,at=hinge}
            support(d.item,d.mesh,vec(-side*1.6,front and -54 or -39,-23),vec(4,front and 48 or 34,29),{3,18},true)
        end
    end
    local q=p.Bumper_R
    if q and v(q.item)then
        support(q.item,q.mesh,vec(0,-16,-4),vec(78,4,16),{3,16},true)
        local m=q.item.RootMeshComponent
        if v(m)then m:SetCollisionResponseToChannel(3,0)end
    end
    local count=0
    local function update()
        count=count+1
        for _,t in ipairs(doors)do
            local d,s,b=t.d,t.s,t.m
            if v(d.item)and v(d.mesh)and v(s)then
                local on=same(s.AttachedCarEquipableActor,d.item)
                if on then
                    if not t.on or not same(d.mesh:GetAttachParent(),s)then
                        s:K2_SetRelativeLocation(t.at,false,{},true)
                        snap(d.mesh,s,vec(0,0,t.z),-90)
                    end
                elseif t.on and v(d.item.RootMeshComponent)then snap(d.mesh,d.item.RootMeshComponent,vec(0,0,0),-90)end
                t.on=on
                if b and v(b.mesh) and v(b.item)then
                    if same(b.item:GetAttachParentActor(),d.item) then
                        if not same(b.mesh:GetAttachParent(),d.mesh)then snap(b.mesh,d.mesh,vec(d.node.y-b.node.y,b.node.x-d.node.x,b.node.z-d.node.z),0)end
                    elseif same(b.mesh:GetAttachParent(),d.mesh) and v(b.item.RootMeshComponent)then snap(b.mesh,b.item.RootMeshComponent,vec(0,0,0),-90)end
                end
            end
        end
        if count%10==1 then
            for _,q in ipairs(original)do
                if v(q.item) and v(q.m)then
                    local ch=v(q.item:GetAttachParentActor())and 0 or 2
                    if q.m:GetCollisionResponseToChannel(2)~=ch then q.m:SetCollisionResponseToChannel(2,ch)end
                end
            end
            if surface and v(r.surfaceMesh) and not r.lcRoofQuery then
                for _,m in ipairs(surface.layers)do if v(m)then m:SetCollisionResponseToChannel(3,0)end end
                r.lcRoofQuery=true
            end
        end
    end
    r.lcShell=update
    print(("[LC-shell] doors=%d boxes=%d filtered=%d\n"):format(#doors,#boxes,#original))
    return update
end
return M
