-- Paint, polish and wear follow each item's own DBH material parameters.
-- Preserve the supplied livery until that particular panel is repainted.
local M={}
local function v(o)return o and o:IsValid() end
local function clamp(n)return math.max(0,math.min(1,n)) end
local function col(r,g,b)return {R=r,G=g,B=b,A=1} end
local function log(s)print("[DBH-finish] "..s.."\n")end
local profiles={
    Fielder_game={4,.215,.265,.32,.5,.26},
    LC200_game={2,.57,.60,.625,.085,.70},
    Matiz_game={4,.18969,.25846,.59017,.18,.245},
    Priora_game={1,.52,.555,.592,.48,.23}
}
local function read(owner)
    local dyn=owner.MaterialDynComponent
    if not v(dyn) then return end
    local color,rust,polish
    dyn.ListDynParam:ForEach(function(_,entry)
        local d=entry:get()
        local key=d.Key_2_9A8C438B4224A6B1657E3997CF43EB5B:ToString()
        local value=d.ScalarParameter_8_52C9880A475C4002B11BC8A2E153EE81
        if key=="Color" then
            local c=d.VectorParameter_12_33A11DA14457E338EF9919B9B47CA282
            color=col(c.R,c.G,c.B)
        elseif key=="Rust and wear" then rust=clamp(value)
        elseif key=="Polish" then polish=clamp(value) end
    end)
    return color,rust,polish
end
local function texture(root,rig)
    local tex=assert(loadfile(root.."Textures/LC200_game.lua","t",{}))()
    local base=StaticFindObject("/Game/Environments/Materials/Master/M_Tilleable.M_Tilleable")
    local lib=StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
    if not v(base) or not v(lib) then log("texture parent unavailable");return end
    local count=0
    local cache={}
    for name,p in pairs(rig.parts) do
        if p.node and name~="Dashboard" and v(p.mesh) then
            for i,k in ipairs(p.node.slots) do
                -- Only the nonuniform maps. Most remaining embedded images
                -- are one flat colour and include red door lining placeholders.
                if k==26 or k==30 or k==32 then
                    if not cache[k] then cache[k]=lib:ImportFileAsTexture2D(rig.car,root.."Textures/"..tex[k]) end
                    local t=cache[k]
                    if v(t) then
                        local old=p.mesh:GetMaterial(i-1)
                        local mat=p.mesh:CreateDynamicMaterialInstance(i-1,base,FName("None"))
                        if v(mat) then
                            mat:SetTextureParameterValue(FName("Diff"),t)
                            local applied=mat:K2_GetTextureParameterValue(FName("Diff"))
                            if v(applied) and applied:GetAddress()==t:GetAddress() then count=count+1
                            elseif v(old) then p.mesh:SetMaterial(i-1,old) end
                        end
                    end
                end
            end
        end
    end
    log("LC200 textured slots="..count)
end
local function guid(g)
    if not g then return end
    local s=("%08x%08x%08x%08x"):format(g.A&0xffffffff,g.B&0xffffffff,g.C&0xffffffff,g.D&0xffffffff)
    if not s:match("^0+$") then return s end
end
local native=setmetatable({},{__mode="k"})
local function close(x,y)
    return math.abs(x.R-y.R)+math.abs(x.G-y.G)+math.abs(x.B-y.B)<.001
end
local function nativeSample(m)
    local x=m:K2_GetVectorParameterValue(FName("Color"))
    return {R=x.R,G=x.G,B=x.B,A=x.A},m:K2_GetScalarParameterValue(FName("Rust and wear")),
        m:K2_GetScalarParameterValue(FName("Polish"))
end
local function nativeSet(m,c,r,p)
    m:SetVectorParameterValue(FName("Color"),c)
    m:SetScalarParameterValue(FName("Rust and wear"),r)
    m:SetScalarParameterValue(FName("Polish"),p)
end
local function nativeCheck(m)
    local old,r,p=nativeSample(m)
    local ok,err=pcall(function()
        local target=col(.07,.37,.82)
        nativeSet(m,target,.723,.357)
        local color,rust,polish=nativeSample(m)
        assert(close(color,target) and math.abs(rust-.723)<.001 and math.abs(polish-.357)<.001,"native readback")
    end)
    nativeSet(m,old,r,p)
    local color,rust,polish=nativeSample(m)
    assert(close(color,old) and math.abs(rust-r)+math.abs(polish-p)<.001,"native restore")
    assert(ok,err)
end
-- Match the hidden donor's actual dynamic paint parameters before cloning.
-- Never edit the original MID, nor use a dynamic instance as a parent.
local function source(mesh,item)
    if not v(mesh) then return end
    local expected,wear=read(item)
    for i=0,mesh:GetNumMaterials()-1 do
        local m=mesh:GetMaterial(i)
        if v(m) and m:GetClass():GetFName():ToString()=="MaterialInstanceDynamic" then
            local c,r=nativeSample(m)
            if (r>0 and wear and math.abs(r-wear)<.001) or
                (expected and close(c,expected) and c.R+c.G+c.B>.001) then
                if v(m.Parent) then return m.Parent end
            end
        end
    end
end
local function skin(p,i,parent,old)
    if not v(parent) then return old end
    local m=p.mesh:CreateDynamicMaterialInstance(i,parent,FName("None"))
    if v(m) and m:GetAddress()~=old:GetAddress() and pcall(nativeCheck,m) then
        native[m]=true
        return m
    end
    p.mesh:SetMaterial(i,old)
    return old
end
local function mapped(model,n,uv)
    -- Original donor UV masks encode trim, lenses and body islands. Matching
    -- parameter names alone is insufficient to identify compatible UV sets.
    if model then return false end
    -- Require >=90% nondegenerate UV0 by painted triangle surface area.
    if model=="Priora_game" then return uv or n=="Hood" or n=="FuelDoor" end
    return n~="EngineBay"
end
local function paint(m,c,rust,polish,s)
    if not v(m) then return end
    if native[m] then return nativeSet(m,c,rust,polish) end
    local fade=rust*rust*.58
    m:SetVectorParameterValue(FName("Base Color"),col(
        c.R*(1-fade)+.22*fade,c.G*(1-fade)+.066*fade,c.B*(1-fade)+.022*fade))
    m:SetScalarParameterValue(FName("Roughness"),clamp(s[6]+(s==profiles.LC200_game and (.19*rust-.035*polish) or (.46*rust-.12*polish))))
    m:SetScalarParameterValue(FName("Metallic"),s[5]*(1-rust*.78))
end
local function paintable(name)
    return (name=="Body" or name=="Roof" or name=="Chassis" or name=="Hood"
            or name=="Trunk" or name=="Hatch" or name=="FuelDoor" or name=="EngineBay" or name:match("^Door_")
            or name:match("^Bumper_") or name:match("^Mirror_[LR]$"))
end
-- Apply server paint only to the replacement material on the local mesh.
function M.peer(p,model,name,row)
    if not paintable(name)or not p or not p.node or not v(p.mesh) or not row or p.finishSeq==row.seq then return end
    local s=profiles[model]
    local expected=model=="Matiz_game" and name=="Body" and 1 or s[1]
    local c=col(row[1]/1024,row[2]/1024,row[3]/1024)
    for i,k in ipairs(p.geometry and p.geometry.n.slots or p.node.slots)do
        if k==expected then
            local m=p.mesh:GetMaterial(i-1)
            if v(m)and m:GetClass():GetFName():ToString()=="MaterialInstanceDynamic"then
                paint(m,c,row[4]/255,row[5]/255,s)
            end
        end
    end
    if model=="Priora_game"then
        local tint=("%d,%d,%d"):format(row[1],row[2],row[3])
        if p.netTint and p.netTint~=tint then log("guest paint "..name.." "..tint)end
        p.netTint=tint
    end
    p.finishSeq=row.seq
end
function M.attach(root,rig)
    local s=assert(profiles[rig.model])
    local original=col(s[2],s[3],s[4])
    local groups={}
    local flags={}
    local path=root.."state/painted-panels.txt"
    local f=io.open(path,"r")
    if f then for id in f:lines() do flags[id]=true end;f:close() end
    local count,eligible=0,0
    local marker=loadfile(root.."Cars/paint_uv.lua","t",{})
    local uv=marker and marker()[rig.model]==true
    local function find(mesh,item)
        local ok,result=pcall(source,mesh,item)
        if ok then return result end
        log("source "..tostring(result))
    end
    local function inspect(label,mesh)
        if not v(mesh) then return end
        local seen={}
        for i=0,mesh:GetNumMaterials()-1 do
            local m=mesh:GetMaterial(i)
            for level=1,3 do
                if not v(m) or seen[m:GetAddress()] then break end
                seen[m:GetAddress()]=true
                local kind=m:GetClass():GetFName():ToString()
                if not kind:find("MaterialInstance") then break end
                local names={}
                m.TextureParameterValues:ForEach(function(_,entry)
                    local a=entry:get()
                    local tex=a.ParameterValue
                    local name=a.ParameterInfo.Name:ToString()
                    names[#names+1]=name.."="..(v(tex) and tex:GetFName():ToString() or "nil")
                end)
                if #names>0 then log(rig.model.." "..label.." "..m:GetFName():ToString().." "..table.concat(names,",")) end
                m=m.Parent
            end
        end
    end
    local function audit()
        inspect("shell",rig.car.StaticMesh_0)
        for _,k in ipairs({"Door_FL","Door_Front_L","Hood"}) do
            local q=rig.parts[k]
            if q then inspect(k,q.item.RootMeshComponent) end
        end
    end
    local ok,e=pcall(audit)
    if not ok then log("texture audit "..tostring(e)) end
    local body=find(rig.car.StaticMesh_0,rig.car) or find(rig.car.VehicleMesh,rig.car)
    local door=rig.parts.Door_FL or rig.parts.Door_Front_L
    local template=door and find(door.item.RootMeshComponent,door.item)
    for name,p in pairs(rig.parts) do
        if p.node and v(p.mesh) and v(p.item) and paintable(name) then
            local expected=rig.model=="Matiz_game" and name=="Body" and 1 or s[1]
            for i,k in ipairs(p.node.slots) do
                if k==expected then
                    local key=p.item:GetAddress()
                    local a=groups[key]
                    if not a then
                        local id=key==rig.car:GetAddress() and guid(rig.car.GuidGarage) or guid(p.item.GuidUnique)
                        a={item=p.item,name=name,id=id,painted=flags[id],probe={}}
                        groups[key]=a
                    end
                    local m=p.mesh:GetMaterial(i-1)
                    if v(m) then
                        if mapped(rig.model,name,uv) then
                            eligible=eligible+1
                            local parent
                            if key==rig.car:GetAddress() then parent=body
                            else parent=find(p.item.RootMeshComponent,p.item) end
                            local ok,result=pcall(skin,p,i-1,parent or template or body,m)
                            if ok then
                                m=result
                                if native[m] then count=count+1 end
                            else
                                p.mesh:SetMaterial(i-1,m)
                                log("native "..tostring(result))
                            end
                        end
                        a[#a+1]=m
                        if name=="Body" or name=="Chassis" or name:match("^Door_") then
                            a.probe[#a.probe+1]={m,name}
                        end
                        paint(m,original,0,0,s)
                    end
                end
            end
        end
    end
    rig.finishGroups=groups
    log(("%s native wear=%d/%d"):format(rig.model,count,eligible))
    if rig.model=="LC200_game" then
        local ok,err=pcall(texture,root,rig)
        if not ok then log(tostring(err)) end
    end
    rig.testPaint=function()
        local success,total=0,0
        local base,metal,rough=FName("Base Color"),FName("Metallic"),FName("Roughness")
        local function sample(m)
            local x=m:K2_GetVectorParameterValue(base)
            return col(x.R,x.G,x.B),m:K2_GetScalarParameterValue(metal),m:K2_GetScalarParameterValue(rough)
        end
        local function near(x,y)
            return math.abs(x.R-y.R)+math.abs(x.G-y.G)+math.abs(x.B-y.B)<.001
        end
        local function check(m)
            if native[m] then return nativeCheck(m) end
            local old,met,ro=sample(m)
            local ok,err=pcall(function()
                local c=col(.07,.37,.82)
                paint(m,c,0,0,s)
                local clean,k,r=sample(m)
                paint(m,c,.9,0,s)
                local aged,ak,ar=sample(m)
                assert(near(c,clean) and aged.B<clean.B and ar>r and ak<k,"readback mismatch")
            end)
            m:SetVectorParameterValue(base,old)
            m:SetScalarParameterValue(metal,met)
            m:SetScalarParameterValue(rough,ro)
            local restored,rk,rr=sample(m)
            assert(near(restored,old) and math.abs(rk-met)+math.abs(rr-ro)<.001,"restore mismatch")
            assert(ok,err)
        end
        for _,a in pairs(groups) do
            for _,entry in ipairs(a.probe) do
                total=total+1
                local ok,err=pcall(check,entry[1])
                if ok then success=success+1 else log(entry[2].." "..tostring(err)) end
            end
        end
        log(("%s MID paint/wear/restore=%d/%d"):format(rig.model,success,total))
        return success,total
    end
    local ticks=0
    return function()
        ticks=ticks+1
        if ticks%8~=1 then return end
        local total,seen=0,0
        for _,a in pairs(groups) do
            if v(a.item) then
                total=total+1
                local c,r,p=read(a.item)
                if c or r or p then
                    seen=seen+1
                    local key=c and ("%.5f %.5f %.5f"):format(c.R,c.G,c.B)
                    if key and a.key and key~=a.key and not a.painted then
                        a.painted=true
                        if a.id then
                            local out=io.open(path,"a")
                            if out then out:write(a.id,"\n");out:close() end
                        end
                    end
                    if a.key~=key or a.r~=r or a.p~=p then
                        if a.key and key~=a.key then log(rig.model.." "..a.name.." paint "..tostring(key)) end
                        a.tint=a.painted and c or original
                        for _,m in ipairs(a) do paint(m,a.tint,r or 0,p or 0,s) end
                        a.key,a.r,a.p=key,r,p
                    end
                end
            end
        end
        if ticks==1 then log(("%s DBH materials=%d/%d"):format(rig.model,seen,total)) end
    end
end
return M
