"""Exercise guest instrument mounting, motion, release and re-fit using actual layouts."""
from pathlib import Path
import sys, os
from lupa.lua54 import LuaRuntime
os.chdir(Path(__file__).resolve().parents[1])
lua=LuaRuntime()
lua.globals().root=Path(sys.argv[1]).resolve().as_posix()+'/'
lua.execute(r"""
package.path="Scripts/?.lua;"..package.path
local I=require("instruments")
local t=0
local function obj(x)
 x=x or {}
 function x:IsValid()return not self.dead end
 function x:GetAddress()return self end
 return x
end
function FName(s)return s end
function StaticFindObject(path)
 local lib=obj()
 function lib:GetTimeSeconds()return t end
 function lib:glTFLoadAssetFromFilename(path)
  local spec=dofile((path:gsub("%.glb$",".lua")))
  function lib:LoadStaticMesh(i,flags)
   assert(not flags.bBuildSimpleCollision)
   for _,n in ipairs(spec.nodes)do if n.mesh==i then return obj{count=#n.slots}end end
   error("missing geometry")
  end
  return lib
 end
 return lib
end
local function nop()end
local function comp()
 local m=obj()
 function m:SetStaticMesh(mesh)self.count=mesh.count;return true end
 function m:GetNumMaterials()return self.count end
 function m:CreateDynamicMaterialInstance()return obj{SetVectorParameterValue=nop,SetScalarParameterValue=nop}end
 function m:K2_AttachToComponent(p)self.parent=p;return true end
 function m:GetAttachParent()return self.parent end
 function m:K2_SetRelativeLocationAndRotation(p,r)self.RelativeLocation=p;self.RelativeRotation=r end
 function m:K2_SetRelativeRotation(r)self.RelativeRotation=r end
 function m:K2_DestroyComponent()self.dead=true end
 function m:SetCollisionEnabled(i)assert(i==0)end
 function m:IsVisible()return not self.hide end
 function m:SetVisibility(q)self.hide=not q end
 function m:SetHiddenInGame(q)self.bHiddenInGame=q end
 for _,k in ipairs({"SetGenerateOverlapEvents","SetMobility","SetIntensity","SetAttenuationRadius","SetLightColor","SetRelativeScale3D"})do m[k]=nop end
 return m
end
local function slot(a)return obj{AttachedCarEquipableActor=a}end
for _,model in ipairs({"Matiz_game","Priora_game","LC200_game"})do
 local native=comp()
 native.StaticMesh=obj{GetFullName=function()return "/Game/stock"end}
 local item=obj()
 local made={}
 function item:K2_GetComponentsByClass()return {{get=function()return native end}}end
 function item:AddComponentByClass()local m=comp();made[#made+1]=m;return m end
 local car=obj{VehicleMesh=obj(),CarDashboardV2=slot(item),CarBatteryV2=slot(obj{CapacityLeft=1}),
 CarMotorV2=slot(obj{IsStart=true,RPM=.5,RPMMax=8000,Heat=80}),
 CarTankGasV2=slot(obj{ItemTankComponent=obj{ActualQuantity=8,MaxQuantity=16}}),["Light Beam"]=1}
 function car:GetVelocity()return {X=1000,Y=0,Z=0}end
 local r={car=car,model=model,sockets={CarDashboardV2=slot(item)},donorPeer=true}
 local slow,fast,release=I.attach(root,car,model,{X=0,Y=0,Z=0},r)
 local e=assert(slow())
 assert(not native:IsVisible() and not car.CarDashboardV2.CanBeRemoved)
 if model=="LC200_game"then
    require("lc_cabin").attach(root,r)(e)
    assert(e.lcPanel and e.lcPanel.bars==4)
 else assert(e.matiz and e.matiz.bars==4)end
 t=t+2;fast()
 assert(e.shownRpm==4000 and math.abs(e.shownKph-36)<.1)
 r.sockets.CarDashboardV2=slot(nil)
 assert(not slow() and native:IsVisible() and not fast())
 for _,m in ipairs(made)do assert(m.dead)end
 r.sockets.CarDashboardV2=slot(item)
 assert(slow()~=e)
 release()
 for _,m in ipairs(made)do assert(m.dead)end
 assert(native:IsVisible())
end
print("PASS 3 client clusters, fuel, speed, rpm, remove, remount and teardown")
""")
