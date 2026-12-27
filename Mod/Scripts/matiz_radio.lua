local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function same(a,b)return v(a) and v(b) and a:GetAddress()==b:GetAddress()end
local function log(s)print("[M-radio] "..s.."\n")end
function M.attach(root,r)
    if r.model~="Matiz_game" then return function()end end
    if r.audioTick then return r.audioTick end
    local c=r.car
    local radio=r.parts.Radio
    if not radio or not v(radio.item) then return function()end end
    local key=radio.item
    local b=key.ChangeStationTriggerBox
    local m=radio.mesh
    local n=radio.node
    local slot=c.CarRadioV2
    local rim,hub
    local t={Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}
    local cls=StaticFindObject("/Script/Engine.BoxComponent")
    local function prepare()
        local a=key.RootMeshComponent
        local p=slot.RelativeLocation
        if math.abs(p.X-n.x)+math.abs(p.Y-n.y)+math.abs(p.Z-n.z)>.1 then
            slot:K2_SetRelativeLocation(vec(n.x,n.y,n.z),false,{},true)
            slot.BaseRelativeTransform.Translation=vec(n.x,n.y,n.z)
        end
        local kl=StaticFindObject("/Script/Engine.Default__KismetMathLibrary")
        local rot=kl:ComposeRotators({Pitch=0,Yaw=-90,Roll=0},c:K2_GetActorRotation())
        m:K2_SetWorldLocationAndRotation(slot:K2_GetComponentLocation(),rot,false,{},true)
        m:SetWorldScale3D(vec(1.13,1,1.08))
        m:SetCollisionEnabled(0)
        a:SetCollisionResponseToChannel(3,0)
        if v(b) then
            assert(b:K2_AttachToComponent(m,FName("None"),0,0,0,false))
            b:K2_SetRelativeLocationAndRotation(vec(0,-1.7,-.15),{Pitch=0,Yaw=0,Roll=0},false,{},true)
            b:SetRelativeScale3D(vec(1,1,1))
            b:SetBoxExtent(vec(7.7,.8,2.45),false)
            b:SetCollisionEnabled(1)
            b:SetCollisionResponseToChannel(2,0)
            b:SetCollisionResponseToChannel(3,2)
        end
        local widget=key.Widget_0
        if v(widget) then widget:SetCollisionEnabled(0) end
    end
    local installed
    local i=0
    local function tick()
        i=i+1;if i%4~=1 then return end
        if not v(c) then return end
        if v(key) and v(m) and same(slot.AttachedCarEquipableActor,key) then
            local q=slot.RelativeLocation
            if not installed or math.abs(q.X-n.x)+math.abs(q.Y-n.y)+math.abs(q.Z-n.z)>.1 then
                prepare();installed=true
                log("station box on face="..tostring(v(b) and same(b:GetAttachParent(),m)))
            end
        elseif installed and v(key) then
            key.RootMeshComponent:SetCollisionResponseToChannel(3,2)
            installed=false
        end
        local s=c.CarSteeringWheelV2
        local a=s.AttachedCarEquipableActor
        if rim and not same(rim,a) then
            if v(rim) then rim.RootMeshComponent:SetCollisionResponseToChannel(3,2) end
            if v(hub)then hub:SetCollisionEnabled(0) end
            r.steerBox=nil
            rim=nil
        end
        if v(a) and not rim then
            local q=a.RootMeshComponent
            hub=a:AddComponentByClass(cls,true,t,false)
            hub:SetCollisionEnabled(0)
            assert(hub:K2_AttachToComponent(q,FName("None"),0,0,0,false))
            hub:SetBoxExtent(vec(10,9,4),false)
            hub:SetCollisionObjectType(16);hub:SetCollisionResponseToAllChannels(0)
            hub:SetCollisionResponseToChannel(3,2);hub:SetCollisionEnabled(1)
            r.steerBox=hub
            rim=a
        end
        if rim and v(rim) then rim.RootMeshComponent:SetCollisionResponseToChannel(3,0) end
    end
    tick()
    r.audioTick=tick
    return tick
end
function M.run(root,pc,r,live)
    live.updates.matizRadio=M.attach(root,r)
    local sc=StaticFindObject("/Script/Engine.PrimitiveComponent")
    for _,k in ipairs({"CarLightsV3_Interior","CarLightsV3_Interior1","CarLightsV3_Interior2"})do
        local s=r.car[k]
        local a=v(s) and s.AttachedCarEquipableActor
        if a and v(a) then
            for _,x in ipairs(a:K2_GetComponentsByClass(sc))do
                local o=x:get()
                if v(o) then o:SetCollisionResponseToChannel(2,0);o:SetCollisionResponseToChannel(3,0) end
            end
        end
    end
end
return M
