-- Each housing carries a small rear camera. The glass UVs flip the image.
local M={}
local function v(o)return o and o:IsValid()end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function tr()return {Translation=vec(0,0,0),Rotation={X=0,Y=0,Z=0,W=1},Scale3D=vec(1,1,1)}end
local function log(s)print("[Mirrors] "..s.."\n")end
local function mount(parent,p,geom,def,dir)
    local render=StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
    local mat=StaticFindObject("/Engine/EngineMaterials/Widget3DPassThrough_Opaque.Widget3DPassThrough_Opaque")
    assert(v(mat) and v(render),"material unavailable")
    local mesh=geom:LoadStaticMesh(def.mesh,{bAllowCPUAccess=true,bBuildSimpleCollision=false,bBuildComplexCollision=false})
    assert(v(mesh))
    local width,height=288,math.floor(288*def.height/def.width+.5)
    local rt=render:CreateRenderTarget2D(parent,width,height,6,{R=.01,G=.02,B=.03,A=1},false,false)
    assert(v(rt),"no target")
    local item=p.item
    local mirror=item:AddComponentByClass(StaticFindObject("/Script/Engine.StaticMeshComponent"),true,tr(),false)
    mirror:SetVisibility(false,false)
    mirror:SetCollisionEnabled(0);mirror:SetGenerateOverlapEvents(false);mirror:SetMobility(2)
    assert(mirror:SetStaticMesh(mesh))
    assert(mirror:K2_AttachToComponent(p.mesh,FName("None"),0,0,0,false))
    mirror:K2_SetRelativeLocationAndRotation(vec(0,0,0),{Pitch=0,Yaw=0,Roll=0},false,{},true)
    local mid=mirror:CreateDynamicMaterialInstance(0,mat,FName("None"))
    mid:SetTextureParameterValue(FName("SlateUI"),rt)
    mid:SetVectorParameterValue(FName("TintColorAndOpacity"),{R=.82,G=.82,B=.82,A=1})
    local actual=mid:K2_GetTextureParameterValue(FName("SlateUI"))
    assert(v(actual) and actual:GetAddress()==rt:GetAddress(),"texture binding")
    local camera=item:AddComponentByClass(StaticFindObject("/Script/Engine.SceneCaptureComponent2D"),true,tr(),false)
    assert(v(camera),"no capture")
    camera.bCaptureEveryFrame=false
    camera.bCaptureOnMovement=false
    camera.CaptureSource=0
    camera.PostProcessBlendWeight=0
    camera.FOVAngle=66
    camera.MaxViewDistanceOverride=24000
    camera.TextureTarget=rt
    assert(camera:K2_AttachToComponent(p.mesh,FName("None"),0,0,0,false))
    local pt,n=def.center,def.normal
    camera:K2_SetRelativeLocationAndRotation(vec(pt.X+n.X*3,pt.Y+n.Y*3,pt.Z+n.Z*3),{Pitch=-5,Yaw=-90-dir*12,Roll=0},false,{},true)
    return {item=item,plate=mirror,cam=camera,rt=rt,mid=mid,w=width,h=height,frames=0}
end
function M.attach(root,r)
    if r.views then return r.views.update end
    local defs=assert(loadfile(root.."Platforms/Mirrors.lua","t",{}))()[r.model]
    if not defs then return function()end end
    local lib=StaticFindObject("/Script/glTFRuntime.Default__glTFRuntimeFunctionLibrary")
    local geom=lib:glTFLoadAssetFromFilename(root.."Cars/MirrorFaces.glb",false,{SceneScale=100,bAllowExternalFiles=false})
    local car=r.base or r.car
    local views={}
    for _,side in ipairs({"L","R"})do
        local p=r.parts["Mirror_"..side]
        if p and v(p.item) and v(p.mesh) then
            local ok,result=pcall(mount,car,p,geom,defs[side],side=="L" and -1 or 1)
            if ok then views[#views+1]=result else log(r.model.." "..side.." "..tostring(result)) end
        end
    end
    log(r.model.." views="..#views)
    r.views={list=views}
    return require("mirror_motion").attach(root,r)
end
function M.test(root,pc,r,live,rigs)
    local render=StaticFindObject("/Script/Engine.Default__KismetRenderingLibrary")
    for k,q in pairs(rigs) do
        if not q.views then
            local ok,result=pcall(M.attach,root,q)
            if ok then live.updates["sideview_"..k]=result else log(k.." "..tostring(result))end
        else
            for i,b in ipairs(q.views.list) do
                local colors={}
                for _,j in ipairs({.22,.44,.74})do
                    local t=render:ReadRenderTargetRawPixel(pc,b.rt,math.floor(b.w*j),math.floor(b.h*j),false)
                    colors[#colors+1]=("%.0f/%.0f/%.0f"):format(t.R,t.G,t.B)
                end
                log(k..i.." manual="..b.frames.." native="..tostring(b.cam.bCaptureEveryFrame).." pixels="..table.concat(colors," "))
            end
        end
    end
end
return M
