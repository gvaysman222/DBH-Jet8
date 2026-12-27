-- Preserve optics.lua and indicators.lua emitters and the DBH light actors.
-- Only change lens and backing materials, once per LC200 assembly.
local M={}
local function v(o)return o and o:IsValid()end
local function idle()end
local function rgb(r,g,b)return {R=r,G=g,B=b,A=1}end
local function lens(p,index,src,opacity)
    if not v(src) then return 0 end
    local m=p.mesh:CreateDynamicMaterialInstance(index,src,FName("None"))
    if not v(m) then return 0 end
    for name,value in pairs({Opacity=opacity,Opacity_01=.12,Opacity_02=.28,Reflectivty=.44,
        BaseColorAmount=.022,NormalIntensity=0,NormalScale=0,TextureTile=0,Refraction=1,
        Specular=.70,Roughness=.095,["Fresnel Power"]=4}) do
        m:SetScalarParameterValue(FName(name),value)
    end
    m:SetVectorParameterValue(FName("DirtColor"),{R=.045,G=.05,B=.06,A=0})
    return 1
end
-- The grey diffuser and amber turn reflector are flat-colour embedded
-- images t1 and t2. Using the palette factors alone makes both pure white.
-- Values are linearised from 121/121/121 and 255/118/0 sRGB.
local filters={
    [16]={.19120,.19120,.19120,.24,.28},
    [19]={1,.18116,0,.37,.21},
    [22]={.263,.00165,.0055,.17,.155}
}
function M.attach(root,r)
    if r.model~="LC200_game" or r.lcLights then return idle end
    local src=StaticFindObject("/Game/DesertGasStation/Materials/Instances/Unique/M_Car_01_InteriorGlass_OneSided.M_Car_01_InteriorGlass_OneSided")
    local clear,back=0,0
    for _,key in ipairs({"Headlamp_L","Headlamp_R","TailLamp_L","TailLamp_R","HatchLamp_L","HatchLamp_R"}) do
        local p=r.parts[key]
        if p and p.node and v(p.mesh) then
            for i,k in ipairs(p.node.slots) do
                local c=filters[k]
                if c then
                    local m=p.mesh:GetMaterial(i-1)
                    if v(m) then
                        m:SetVectorParameterValue(FName("Base Color"),rgb(c[1],c[2],c[3]))
                        m:SetScalarParameterValue(FName("Metallic"),c[4])
                        m:SetScalarParameterValue(FName("Roughness"),c[5])
                        back=back+1
                    end
                elseif k==14 or k==23 then
                    clear=clear+lens(p,i-1,src,k==14 and .095 or .18)
                end
            end
        end
    end
    r.lcLights={clear=clear,back=back}
    print(("[LC-lights] clear=%d backing=%d\n"):format(clear,back))
    return idle
end
return M
