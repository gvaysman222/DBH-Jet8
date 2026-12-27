local function v(o)return o and o:IsValid()end
local function color(m,node,palette)
    local base=StaticFindObject("/Game/Environments/Materials/Master/M_Colors.M_Colors")
    local glass=StaticFindObject("/Game/Abandoned_car/Materials/MI_abandoned_car_Glass.MI_abandoned_car_Glass")
    assert(v(base) and #node.slots==m:GetNumMaterials(),"material layout "..node.name)
    for i,index in ipairs(node.slots) do
        local p=palette[index]
        if p[4]<.95 and v(glass) then m:SetMaterial(i-1,glass)
        else
            local silver=(node.name:match("^Wheel") and p[5]>.45) and StaticFindObject("/Game/Environments/Materials/Master/MI_Metal.MI_Metal")
            if silver and v(silver) then p={.205,.23,.245,1,.96,.29} end
            local mat=m:CreateDynamicMaterialInstance(i-1,silver and v(silver) and silver or base,FName("None"))
            assert(v(mat),"surface "..node.name)
            mat:SetVectorParameterValue(FName("Base Color"),{R=p[1],G=p[2],B=p[3],A=1})
            mat:SetScalarParameterValue(FName("Metallic"),p[5])
            mat:SetScalarParameterValue(FName("Roughness"),p[6])
        end
    end
end
return color
