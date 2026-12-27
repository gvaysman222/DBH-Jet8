local M={}
local function v(o)return o and o:IsValid()end
function M.attach(root,r)
    if r.model~="LC200_game"then return function()end end
    if r.satin then return r.satin end
    local rough,metal=FName("Roughness"),FName("Metallic")
    local targets={}
    local function add(m,lo,hi,maximum)
        if not v(m) or m:GetClass():GetFName():ToString()~="MaterialInstanceDynamic"then return end
        targets[#targets+1]={m,lo,hi,maximum}
    end
    for name,q in pairs(r.parts)do
        if q.node and v(q.mesh) then
            if name=="Body" or name=="Hood" or name=="Hatch" or name:find("^Door_") or name:find("^Bumper_") or name:find("^Mirror_[LR]$") then
                for i,k in ipairs(q.node.slots)do
                    local m=q.mesh:GetMaterial(i-1)
                    if k==2 then add(m,.69,.97,.085)
                    elseif k==3 then add(m,.465,.74,.72)
                    elseif k==13 or k==4 then add(m,.64,.88,.14)end
                end
            elseif name:find("^Rim_")then
                for i,k in ipairs(q.node.slots)do
                    local m=q.mesh:GetMaterial(i-1)
                    if k==3 or k==4 then
                        m:SetVectorParameterValue(FName("Base Color"),k==3 and {R=.23,G=.25,B=.27,A=1}or{R=.46,G=.49,B=.51,A=1})
                        m:SetScalarParameterValue(rough,k==3 and .49 or .37)
                        m:SetScalarParameterValue(metal,.80)
                    end
                end
            end
        end
    end
    local count=0
    local function update()
        count=count+1
        if count%8~=1 then return end
        for _,t in ipairs(targets)do
            local m=t[1]
            if v(m)then
                local a,b=m:K2_GetScalarParameterValue(rough),m:K2_GetScalarParameterValue(metal)
                if a<t[2] or a>t[3]then m:SetScalarParameterValue(rough,math.max(t[2],math.min(t[3],a)))end
                if b>t[4]+.001 then m:SetScalarParameterValue(metal,t[4])end
            end
        end
    end
    update();r.satin=update
    for _,k in ipairs({"Body","Door_RR","Door_FR","Hood"})do
        local q=r.parts[k]
        if q and v(q.mesh) then for i,n in ipairs(q.node.slots)do
            if n==2 then
                local a=q.mesh:GetMaterial(i-1)
                local b=a:K2_GetVectorParameterValue(FName("Base Color"))
                print(("[LC-paint] %s rough=%.2f metal=%.2f rgb=%.2f %.2f %.2f\n"):format(k,a:K2_GetScalarParameterValue(rough),a:K2_GetScalarParameterValue(metal),b.R,b.G,b.B))
            end
        end end
    end
    return update
end
return M
