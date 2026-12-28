-- Two non-rendering replicated scene components on a known donor carry
-- calibrated roof and column positions. No GUID/physics or stock asset edits.
local M={}
local points={
    LC200_game={{-99,0,181.69},{76.1,-42.4,120.65}},
    Matiz_game={{-48,0,135.23},{42,-32.43,85}},
    Priora_game={{-40,0,129.81},{37.9,-37.27,72.25}}
}
function M.hub(model)return table.unpack(points[model][2])end
local function v(o)return (type(o)=="userdata"or type(o)=="table")and o:IsValid()end
local function same(a,b)return v(a)and v(b)and a:GetAddress()==b:GetAddress()end
local function close(p,q)
    return p and math.abs(p.X-q[1])<.65 and math.abs(p.Y-q[2])<.65 and math.abs(p.Z-q[3])<.65
end
-- Stock bodies do not have these calibrated front/rear track widths AND
-- service points. Check the complete set. Suspension height is deliberately
-- excluded, so a raised car has the same identity.
local references={
    LC200_game={169,-116,81,81,{128.52,0,121.93},{-160.9,97.6,98.6}},
    Matiz_game={116.6,-117.4,64.8775,64.8775,{109.4817,0,86.6192},{-130.8,70.4948,67}},
    Priora_game={123.8,-125.4,70.5,69,{84.8,0,81.7},{-152.2,76,63.1}}
}
local wheelNames={"DriverFront","PassengerFront","DriverBack","PassengerBack"}
function M.geometry(c,model)
    local ref=references[model]
    if not ref then return false end
    for i,k in ipairs(wheelNames)do
        local m=c["Vehicle_Wheel_"..k]
        if not v(m) or not same(m:GetOwner(),c)then return false end
        local p=m.RelativeLocation
        local x,y=ref[i<=2 and 1 or 2],ref[i<=2 and 3 or 4]*(i%2==1 and -1 or 1)
        if not p or math.abs(p.X-x)>.85 or math.abs(p.Y-y)>.85 then return false end
    end
    local hood,tank=c.CarMovableHood,c.CarTankGasV2
    return (v(hood) and same(hood:GetOwner(),c) and close(hood.RelativeLocation,ref[5])) or
        (v(tank) and same(tank:GetOwner(),c) and close(tank.RelativeLocation,ref[6]))
end
function M.read(c)
    local sc=StaticFindObject("/Script/Engine.SceneComponent")
    if not v(sc)then return nil,0 end
    local hits={}
    local count=0
    for _,entry in ipairs(c:K2_GetComponentsByClass(sc))do
        local m=entry:get()
        if v(m)and same(m:GetClass(),sc) and same(m:GetOwner(),c) and same(m:GetAttachParent(),c.VehicleMesh) then
            count=count+1
            local p=m.RelativeLocation
            for key,anchors in pairs(points)do
                if close(p,anchors[1])then hits[key]=(hits[key]or 0)|1 end
                if close(p,anchors[2])then hits[key]=(hits[key]or 0)|2 end
            end
        end
    end
    local found
    for k,mask in pairs(hits)do
        if mask==3 then
            if found then return nil,count,"conflict" end
            found=k
        end
    end
    return found,count
end
function M.publish(c,model)
    assert(v(c)and c:HasAuthority()and v(c.VehicleMesh)and points[model],"invalid donor")
    local previous,_,err=M.read(c)
    if previous or err then return previous==model end
    local sc=StaticFindObject("/Script/Engine.SceneComponent")
    local created={}
    local ok,why=pcall(function()
        local unit={X=1,Y=1,Z=1}
        local rot={X=0,Y=0,Z=0,W=1}
        for _,point in ipairs(points[model])do
            local p={X=point[1],Y=point[2],Z=point[3]}
            local m=c:AddComponentByClass(sc,true,{Translation=p,Rotation=rot,Scale3D=unit},false)
            assert(v(m),"marker creation failed")
            created[#created+1]=m
            assert(m:K2_AttachToComponent(c.VehicleMesh,FName("None"),0,0,0,false),"marker parent")
            m:K2_SetRelativeLocation(p,false,{},true)
            m:SetIsReplicated(true)
            assert(m.bReplicates~=false and close(m.RelativeLocation,point),"marker rejected")
        end
        assert(M.read(c)==model,"marker readback")
    end)
    if not ok then
        for _,m in ipairs(created)do pcall(function()if v(m)then m:K2_DestroyComponent(m)end end)end
        error(why)
    end
    pcall(function()c:ForceNetUpdate()end)
    return true
end
return M
