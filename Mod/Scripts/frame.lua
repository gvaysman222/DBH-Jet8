local F={}
local path="/Game/AVS_Template/Template/AVS_Template_Vehicle.AVS_Template_Vehicle_C"
local function log(s)print("[DBH-frame] "..s.."\n")end
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
function F.begin(pc,p,yaw)
    local class=StaticFindObject(path)
    assert(v(class),"shared class unavailable")
    local stat=StaticFindObject("/Script/Engine.Default__GameplayStatics")
    local a=math.rad(yaw)/2
    local tr={Translation=p,Scale3D=vec(1,1,1),Rotation={X=0,Y=0,Z=math.sin(a),W=math.cos(a)}}
    local c=stat:BeginDeferredActorSpawnFromClass(pc,class,tr,1,nil,1)
    assert(v(c),"shared vehicle refused deferred spawn")
    assert(c:GetClass():GetAddress()==class:GetAddress(),"unexpected subclass")
    return c,tr
end
function F.validate(root,pc)
    local p=pc.Pawn:K2_GetActorLocation()
    for _,cls in ipairs({"RoderRim_C","RoderTire_C"}) do
        for _,w in ipairs(FindAllOf(cls) or {}) do
            if v(w) then
                local q=w:K2_GetActorLocation()
                if (q.X-p.X)^2+(q.Y-p.Y)^2<3500^2 then
                    local par=w:GetAttachParentActor()
                    log(("%s pos=%.0f %.0f %.0f attached=%s slot=%s"):format(w:GetFName():ToString(),q.X,q.Y,q.Z,v(par) and par:GetFName():ToString() or "-",v(w.ParentCarEquipableV2) and w.ParentCarEquipableV2:GetFName():ToString() or "-"))
                end
            end
        end
    end
    local c,tr=F.begin(pc,vec(p.X,p.Y,p.Z+1800),0)
    local ok,err=pcall(function()
        log("deferred "..c:GetClass():GetFullName().." mesh="..tostring(v(c.VehicleMesh)).." root="..tostring(v(c.RootComponent)))
        local k=StaticFindObject("/Script/Engine.ActorComponent")
        for _,x in ipairs(c:K2_GetComponentsByClass(k))do
            local o=x:get()
            if v(o) then log(o:GetFName():ToString().." "..o:GetClass():GetFName():ToString())end
        end
    end)
    c:K2_DestroyActor()
    if not ok then error(err) end
    log("preflight complete")
end
return F
