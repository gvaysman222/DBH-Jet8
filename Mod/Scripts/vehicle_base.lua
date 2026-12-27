local R={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[DBH-roadcar] "..s.."\n")end
function R.build(root,pc,model,p,yaw,opt)
    local rig=require("independent").construct(root,pc,model,p,yaw,opt)
    local c=rig.car
    local ok,e=pcall(function()
        local platform=c.VehicleMesh.StaticMesh
        c:SetActorHiddenInGame(true)
        c.NotSaveContainer=true
        local stat=StaticFindObject("/Script/Engine.Default__GameplayStatics")
        stat:FinishSpawningActor(c,rig.transform,1)
        assert(v(c),"shared vehicle invalidated")
        if opt then
            if opt.id then c.GuidGarage=require("standalone_store").struct(opt.id) end
            if opt.network then c:SetReplicates(true);c:SetReplicateMovement(true) end
        end
        local m=c.VehicleMesh
        if not v(m.StaticMesh) or m.StaticMesh:GetAddress()~=platform:GetAddress() then
            assert(m:SetStaticMesh(platform),"mesh lost")
        end
        m:SetVisibility(false,false)
        m:SetSimulatePhysics(false)
        rig.mass=({Fielder_game=1190,LC200_game=2585,Matiz_game=805,Priora_game=1088})[model]
        m:SetMassOverrideInKg(FName("None"),rig.mass,true)
        local slots,eq,ax=0,0,0
        for key,o in pairs(rig.sockets) do
            if v(o) then
                slots=slots+1
                if key:find("^Vehicle_Wheel") then ax=ax+1
                elseif v(o.AttachedCarEquipableActor) then eq=eq+1 end
            end
        end
        log(("%s ready sockets=%d wheels=%d parts=%d mass=%.1f sim=%s"):format(model,slots,ax,eq,m:GetMass(),tostring(m:IsSimulatingPhysics(FName("None")))))
    end)
    if not ok then if v(c) then c:K2_DestroyActor() end;error(e) end
    return rig
end
return R
