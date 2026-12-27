local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function log(s)print("[DBH-physical] "..s.."\n")end
local weights={Matiz_game=9,Priora_game=13,LC200_game=19,Fielder_game=13}
local function setup(car,model,parts)
    local lc=model=="LC200_game"
    local comp=StaticFindObject("/Script/Engine.PrimitiveComponent")
    local hood=car.CarMovableHood.AttachedCarEquipableActor
    local hatch=car.CarMovableBoot.AttachedCarEquipableActor
    local kg=weights[model]
    local mass={}
    local block={}
    local function collect(item,light)
        if not v(item) then return end
        for _,raw in ipairs(item:K2_GetComponentsByClass(comp)) do
            local m=raw:get()
            if v(m) then
                block[#block+1]=m
                m:SetCollisionResponseToChannel(2,0)
                if light and m:IsA(StaticFindObject("/Script/Engine.StaticMeshComponent")) and v(m.StaticMesh) then
                    local q=m:GetMass()
                    if q>0 and q<200 then
                        local target=m:GetAddress()==item.RootMeshComponent:GetAddress() and kg or .01
                        m:SetMassOverrideInKg(FName("None"),target,true)
                        mass[#mass+1]={m,target}
                        log(("%s hood %s %.2f -> %.2f kg pawn=%d"):format(model,m:GetFName():ToString(),q,m:GetMass(),m:GetCollisionResponseToChannel(2)))
                    end
                end
            end
        end
    end
    if v(hood) then hood.OvverideMass=kg;collect(hood,true) end
    if model=="Matiz_game" then collect(hatch,false);collect(car.CarGlassBack.AttachedCarEquipableActor,false) end
    if lc then
        if v(hatch) and v(hatch.BP_Movable) then
            hatch.BP_Movable.MaxRotation=vec(0,92,0)
        end
        collect(hatch,false)
        collect(car.CarGlassBack.AttachedCarEquipableActor,false)
        for _,key in ipairs({"CarEquipableV28","CarEquipableV29","CarItemContainerBoot","CarEquipableV27"})do
            local s=car[key]
            if v(s) then collect(s.AttachedCarEquipableActor,false) end
        end
    end
    local step=0
    return function()
        step=step+1
        if step%3~=1 then return end
        for _,m in ipairs(block) do
            if v(m) and m:GetCollisionResponseToChannel(2)~=0 then m:SetCollisionResponseToChannel(2,0) end
        end
        for _,a in ipairs(mass) do
            local m,k=a[1],a[2]
            if v(m) then
                local actual=m:GetMass()
                if actual>0 and actual<200 and math.abs(actual-k)>.03 then m:SetMassOverrideInKg(FName("None"),k,true) end
            end
        end
    end
end
function M.attach(root,r)return setup(r.car,r.model,r.parts)end
function M.service(root,pc,cars)
    for k,c in pairs(cars)do
        local ok,err=pcall(setup,c,k)
        if not ok then log(tostring(err)) end
    end
end
return M
