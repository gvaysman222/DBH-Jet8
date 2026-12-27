local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[LC-hinge] "..s.."\n")end
function M.attach(root,r)
    if r.lcHinge then return r.lcHinge end
    local h=r.parts.Hatch
    local s=r.car.CarMovableBoot
    if not h or not v(h.mesh) then return function()end end
    local old=h.item.RootMeshComponent
    local was
    local function tick()
        if not v(h.item)or not v(s)or not v(old)then return end
        local a=s.AttachedCarEquipableActor
        if v(a) and h.item:GetAddress()==a:GetAddress()then
            if not was then
                was=old:GetCollisionResponseToChannel(3)
                old:SetCollisionResponseToChannel(3,0)
                local m=h.item.BP_Movable
                if v(m)then
                    m.MaxRotation=vec(0,89,0)
                    if v(m.MovableComponent) then log("motion="..m.MovableComponent:GetFName():ToString())end
                end
            end
        elseif was then old:SetCollisionResponseToChannel(3,was);was=nil end
    end
    r.lcHinge=tick
    return tick
end
function M.test(root,pc,r)
    local update=M.attach(root,r)
    update()
    local state=r.lcLive
    if not state.active.lc_hinge then
        state.order[#state.order+1]="lc_hinge"
        state.active.lc_hinge=update
    end
    local h=r.parts.Hatch
    local s=r.car.CarMovableBoot
    local function gap(a,b)return math.sqrt((a.X-b.X)^2+(a.Y-b.Y)^2+(a.Z-b.Z)^2)end
    local p=pc.Pawn:K2_GetActorLocation()
    local c=r.car
    local angle=s.RelativeRotation.Pitch
    log(("door %.2f visual %.2f"):format(angle,r.lcHatchAngle or 0))
    if c:IsPlayerControlled()or math.abs(angle)>.1 or gap(p,c:K2_GetActorLocation())<400 then return end
    local n=0
    local fixed=r.parts.TailLamp_L.mesh:K2_GetComponentLocation()
    local left=r.parts.HatchLamp_L.mesh:K2_GetComponentLocation()
    local function finish()
        s:K2_SetRelativeRotation({Pitch=0,Yaw=0,Roll=0},false,{},true)
        state.active.probehinge=nil
    end
    if not r.probeRegistered then state.order[#state.order+1]="probehinge";r.probeRegistered=true end
    state.active.probehinge=function()
        n=n+1
        if c:IsPlayerControlled()or gap(pc.Pawn:K2_GetActorLocation(),c:K2_GetActorLocation())<390 then finish();return end
        local a=math.min(1,math.max(0,(40-n)/9),n/10)*89
        s:K2_SetRelativeRotation({Pitch=a,Yaw=0,Roll=0},false,{},true)
        r.hatchTick()
        if n==26 or n==61 then
            log(("native %.1f visual %.1f inner %.1f fixed %.3f"):format(s.RelativeRotation.Pitch,r.lcHatchAngle,gap(left,r.parts.HatchLamp_L.mesh:K2_GetComponentLocation()),gap(fixed,r.parts.TailLamp_L.mesh:K2_GetComponentLocation())))
        end
        if n>=62 then finish()end
    end
end
return M
