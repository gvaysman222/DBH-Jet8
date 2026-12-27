-- Build new cars directly on the common AVS vehicle class. Positions and
-- collision are derived from our GLB; no stock vehicle is spawned or scanned.
local I={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[DBH-new] "..s.."\n")end
local function tf(p,left)
    return {Translation=vec(p[1],p[2],p[3]),Scale3D=vec(1,1,1),Rotation={X=0,Y=0,Z=left and 1 or 0,W=left and 0 or 1}}
end
function I.construct(root,pc,model,position,yaw,opt)
    local def=assert(loadfile(root.."Platforms/"..model..".lua","t",{}))()
    assert(def.model==model)
    if opt then require('standalone_layout').prepare(root,def) end
    local origin=vec(table.unpack(def.origin))
    local mesh,axes=require("body").make(root,model,origin,nil)
    local car,tr=require("frame").begin(pc,position,yaw)
    local sockets={}
    local rig={car=car,model=model,origin=origin,sockets=sockets,transform=tr,parts={},axes=axes}
    local ok,err=pcall(function()
        local body=car.VehicleMesh
        assert(v(body) and body:SetStaticMesh(mesh),"static mesh unavailable")
        body:SetVisibility(false,false)
        car.SpawnWithOriginalPart=false
        car.GuidGarage=opt and opt.id and require("standalone_store").struct(opt.id) or StaticFindObject("/Script/Engine.Default__KismetGuidLibrary"):NewGuid()
        local count,wheels,unavailable=0,0,0
        for _,n in ipairs(def.mounts) do
            local cls=StaticFindObject(n.class)
            assert(v(cls),"missing interface "..n.class)
            local hub=n.key:find("^Vehicle_Wheel") or n.key:find("^CarWheel")
            local t=tf(n.pos,hub and n.pos[2]<0)
            local m=car:AddComponentByClass(cls,true,t,true)
            assert(v(m),n.key)
            assert(m:K2_AttachToComponent(body,FName("None"),0,0,0,false),n.key.." parent")
            if n.part>=0 then
                m.CarPart=n.part;m.CarType=n.kind
                m.CanBeAttached=true;m.CanBeRemoved=true
                if n.part==7 then m.IsDriverSeat=n.key=="CarSeatDriver" end
                m.SpawnProbability=0
                if n.item~="" then
                    local item=StaticFindObject(n.item)
                    if v(item) then m.CarEquipableActorClass=item;m.InitialCarEquipableActorClass=item
                    else unavailable=unavailable+1 end
                end
            else
                local l=n.key:find("Driver") and 1 or 0
                m.WheelEnum=(n.key:find("Back") and 2 or 0)+l
                wheels=wheels+1
            end
            car:FinishAddComponent(m,true,t)
            m:K2_SetRelativeLocation(t.Translation,false,{},true)
            if opt and opt.network then m:SetIsReplicated(true) end
            sockets[n.key]=m
            count=count+1
        end
        local worst=0
        for _,n in ipairs(def.mounts) do
            local p=sockets[n.key].RelativeLocation
            worst=math.max(worst,math.abs(p.X-n.pos[1])+math.abs(p.Y-n.pos[2])+math.abs(p.Z-n.pos[3]))
        end
        log(("%s class=%s mounts=%d wheels=%d unavailable=%d boxes=%d error=%.3f"):format(model,car:GetClass():GetFName():ToString(),count,wheels,unavailable,#mesh.BodySetup.AggGeom.BoxElems,worst))
        assert(worst<.1 and wheels==4,"layout mismatch")
    end)
    if not ok then car:K2_DestroyActor();error(err) end
    if opt then rig.layout=def;rig.standalone=true;rig.network=opt.network end
    return rig
end
return I
