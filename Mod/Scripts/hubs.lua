-- Keep DBH's own hub -> rim -> tire chain. Each vacant slot retains
-- its own attach volume. Physical parts keep their DBH collision and size.
local H={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[DBH-hub] "..s.."\n")end
function H.attach(root,rig)
    if rig.model~="LC200_game" then return function()end end
    local prev={}
    local box=StaticFindObject("/Script/Engine.BoxComponent")
    local function socket(s,tag,kind)
        if not v(s) then return end
        local item=s.AttachedCarEquipableActor
        local a=s:GetAddress()
        local key=v(item) and item:GetAddress() or false
        local changed=prev[a]~=key
        if changed then
            prev[a]=key
            log(tag.." "..kind.." "..(v(item) and item:GetFName():ToString() or "vacant").." attach="..tostring(s.CanBeAttached))
        end
        if not key then
            s.CanBeAttached=true
            local shape=s.ShapeComponent
            if v(shape) and shape:IsA(box) and shape:GetAddress()~=a then
                local t=s:K2_GetComponentLocation()
                local p=shape:K2_GetComponentLocation()
                if changed or (t.X-p.X)^2+(t.Y-p.Y)^2+(t.Z-p.Z)^2>1 then
                    shape:K2_SetWorldLocation(t,false,{},true)
                    local sc=shape:K2_GetComponentScale()
                    local function h(k)return 17/math.max(.1,math.abs(k))end
                    shape:SetBoxExtent(vec(h(sc.X),h(sc.Y),h(sc.Z)),true)
                end
                if shape:GetCollisionEnabled()==0 then shape:SetCollisionEnabled(1) end
            end
        end
        return item
    end
    local tick=0
    return function()
        tick=tick+1
        if tick%2==0 then return end
        for _,k in ipairs({"FL","FR","BL","BR"}) do
            local rim=socket(rig.car["CarWheel"..k],k,"rim")
            if v(rim) then socket(rim.CarWheelyV2,k,"tire") end
        end
    end
end
return H
