-- Visibility only. The holder is the original glass item so aiming at a
-- query surface can still operate that item. No physics or pawn blocking.
local G={}
local function v(o)return o and o:IsValid() end
local function vec(x,y,z)return {X=x,Y=y,Z=z} end
local function onCar(item,c)
    for i=1,5 do
        if not v(item) then return false end
        if item:GetAddress()==c:GetAddress() then return true end
        item=item:GetAttachParentActor()
    end
    return false
end
local function adjust(o,b,down)
    -- Trim any section that slid below the sill instead of masking the door.
    local cut=math.max(0,down-b[16])/(2*b[15])
    if cut>=b[5]-.25 then o:SetCollisionEnabled(0);return end
    o:K2_SetRelativeLocation(vec(b[1]+cut*b[13],b[2]+cut*b[14],b[3]+cut*b[15]),false,{},true)
    o:SetBoxExtent(vec(b[4],b[5]-cut,b[6]),false)
    o:SetCollisionEnabled(1)
end
function G.attach(root,rig)
    local defs=assert(loadfile(root.."Platforms/Glass.lua","t",{}))()[rig.model]
    local cls=StaticFindObject("/Script/Engine.BoxComponent")
    local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
    local tm={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local panes={}
    local count=0
    for name,bands in pairs(defs) do
        local p=rig.parts[name]
        if p and v(p.mesh) and v(p.item) then
            local entry={p=p,slider=name:find("Door"),boxes={},bands=bands}
            panes[name]=entry
            for i,b in ipairs(bands) do
                local o=p.item:AddComponentByClass(cls,true,tm,false)
                assert(v(o))
                o:SetCollisionEnabled(0)
                o:SetGenerateOverlapEvents(false)
                assert(o:K2_AttachToComponent(p.mesh,FName("None"),0,0,0,false))
                local r=kl:MakeRotFromZX(vec(b[7],b[8],b[9]),vec(b[10],b[11],b[12]))
                o:K2_SetRelativeRotation(r,false,{},true)
                o:SetCollisionObjectType(1)
                o:SetCollisionResponseToAllChannels(0)
                o:SetCollisionResponseToChannel(3,2)
                entry.boxes[i]=o
                count=count+1
            end
        end
    end
    local function update()
        if not v(rig.car) then return end
        for _,e in pairs(panes) do
            local p=e.p
            local live=v(p.mesh) and onCar(p.item,rig.car) and p.mesh:IsVisible() and not p.mesh.bHiddenInGame
            local down=0
            if live and e.slider and not rig.tracks and v(p.item.RootMeshComponent) then
                down=math.min(40,math.max(0,-p.item.RootMeshComponent.RelativeLocation.Z))
            end
            if live~=e.live or down~=e.down then
                for i,o in ipairs(e.boxes) do
                    if v(o) then
                        if live then adjust(o,e.bands[i],down)
                        else o:SetCollisionEnabled(0) end
                    end
                end
                e.live,e.down=live,down
            end
        end
    end
    rig.glassData=panes
    update()
    print(("[DBH-glass] %s boxes=%d\n"):format(rig.model,count))
    return update
end
return G
