local M={}
local function v(o)return o and o:IsValid()end
function M.attach(root,r)
    local src=StaticFindObject("/Game/DesertGasStation/Materials/Instances/Unique/M_Car_01_InteriorGlass_OneSided.M_Car_01_InteriorGlass_OneSided")
    assert(v(src),"missing clear glass material")
    local count=0
    for _,k in ipairs({"Glass_Door_FL","Glass_Door_FR","Glass_Door_RL","Glass_Door_RR","HatchGlass","Windshield"})do
        local w=r.parts[k]
        if w and v(w.mesh)then
            local m=w.mesh
            local slot=k=="Windshield" and 1 or 0
            local a=m:CreateDynamicMaterialInstance(slot,src,FName("None"))
            assert(v(a))
            local alpha=slot==1 and .064 or .095
            for key,val in pairs({Opacity=alpha,Opacity_01=.11,Opacity_02=.25,Reflectivty=.36,BaseColorAmount=.022,NormalIntensity=0,NormalScale=0,TextureTile=0,Refraction=1,Specular=.73,Roughness=.08,["Fresnel Power"]=4})do
                a:SetScalarParameterValue(FName(key),val)
            end
            a:SetVectorParameterValue(FName("DirtColor"),{R=.04,G=.05,B=.06,A=0})
            m:SetCastShadow(false)
            if r.tracks and r.tracks[k:sub(-2)]then r.tracks[k:sub(-2)].mat=a end
            if math.abs(a:K2_GetScalarParameterValue(FName("Opacity"))-alpha)<.001 then count=count+1 end
        end
    end
    print(("[Pit-glass] clear Matiz %d verified\n"):format(count))
    return function()end
end
function M.test(root,pc,r)
    if r.inner then for _,q in ipairs(r.inner.panes)do
        if v(q[1])then q[1]:SetHiddenInGame(true,false);q[1]:SetVisibility(false,false);q[1]:SetCastShadow(false)end
    end end
    M.attach(root,r)
end
return M
