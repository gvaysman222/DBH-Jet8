"""Regression scenarios for 001-006. Lua component doubles, no game or save."""
from pathlib import Path
import os,sys
from lupa.lua54 import LuaRuntime
os.chdir(Path(__file__).resolve().parents[1])
vm=LuaRuntime()
vm.globals().root=Path(sys.argv[1]).resolve().as_posix()+'/'
vm.execute(r"""
package.path="Scripts/?.lua;"..package.path
local function noop()end
local function eq(a,b)assert(a==b,tostring(a).." ~= "..tostring(b))end
local function vec(x,y,z)return {X=x,Y=y,Z=z}end
local function obj(t)
 local a=t or {}
 function a:IsValid()return not self.dead end
 function a:GetAddress()return self end
 function a:GetClass()return self.cls or self end
 function a:GetFName()return self end
 function a:ToString()return self.name or "Item"end
 function a:HasAuthority()return self.host or false end
 function a:GetOwner()return self.owner end
 function a:GetWorld()return self.world end
 function a:GetAttachParentActor()return self.car end
 function a:K2_GetActorLocation()return vec(0,0,0)end
 function a:GetUpVector()return vec(0,0,1)end
 function a:GetForwardVector()return vec(1,0,0)end
 function a:GetRightVector()return vec(0,1,0)end
 a.GetActorUpVector=a.GetUpVector;a.GetActorForwardVector=a.GetForwardVector
 function a:K2_GetActorRotation()return {Pitch=0,Yaw=0,Roll=0}end
 return a
end
local created={}
local function mesh(owner)
 local m=obj{channels={},owner=owner,RelativeLocation=vec(0,0,20),RelativeRotation={Pitch=0,Yaw=0,Roll=0}}
 function m:SetCollisionEnabled(x)assert(x==0 or x==1);self.mode=x end
 function m:SetCollisionObjectType(x)self.object=x end
 function m:SetCollisionResponseToChannel(i,r)self.channels[i]=r end
 function m:GetCollisionResponseToChannel(i)return self.channels[i]or 0 end
 function m:SetCollisionResponseToAllChannels(x)eq(x,0)end
 function m:SetStaticMesh(asset)self.StaticMesh=asset;return true end
 function m:K2_AttachToComponent(p)assert(p);self.parent=p;return true end
 function m:GetAttachParent()return self.parent end
 function m:K2_SetRelativeLocationAndRotation(p,r)self.RelativeLocation=p;self.RelativeRotation=r end
 m.K2_SetWorldLocationAndRotation=m.K2_SetRelativeLocationAndRotation
 function m:K2_GetComponentLocation()return self.RelativeLocation end
 function m:K2_GetComponentScale()return vec(1,1,1)end
 function m:K2_DestroyComponent()self.dead=true end
 function m:GetNumMaterials()return 6 end
 function m:CreateDynamicMaterialInstance()
  self.mid=obj{SetVectorParameterValue=noop,SetScalarParameterValue=function(o,k,x)o[k]=x end}
  return self.mid
 end
 for _,k in ipairs({"SetBoxExtent","SetGenerateOverlapEvents","SetMobility","SetWorldScale3D","SetRelativeScale3D","SetCastShadow","SetHiddenInGame","SetVisibility"})do m[k]=noop end
 return m
end
local world=obj()
local function actor(kind)
 local a=obj{name=kind,world=world,RootComponent=mesh()}
 function a:AddComponentByClass()
  local m=mesh(self);created[#created+1]=m;return m
 end
 return a
end
local lib=obj()
function StaticFindObject(path)return lib end
function FName(s)return s end
function lib:GetTimeSeconds()return 0 end
function lib:GetWorldDeltaSeconds()return 1/60 end
function lib:glTFLoadAssetFromFilename(path)
 return obj{LoadStaticMesh=function(_,i,cfg)
  local a=obj{file=path,index=i,simple=cfg.bBuildSimpleCollision}
  if cfg.BoxCollisions then a.BodySetup=obj{AggGeom={BoxElems=cfg.BoxCollisions}}end
  return a
 end}
end
local car=actor("LadaCarNew_C");car.VehicleMesh=mesh()
local pc=actor("Controller");pc.PlayerCameraManager=obj{GetCameraLocation=function()return vec(0,0,120)end}
package.loaded.UEHelpers={GetPlayerController=function()return pc end}
local r={car=car,base=car,parts={},model="Priora_game",origin=vec(-7.7,0,-9.8)}
local glass=require("priora_glass").peer(root,r)
local function wind()
 r.parts.Windshield={mesh=mesh(),node={x=56,y=0,z=103}}
 glass()
 local m=r.parts.Windshield.mesh
 eq(m.StaticMesh.index,192);assert(m.StaticMesh.file:match("PrioraWindows.glb"))
 eq(m.mid.Opacity,.063);eq(m.parent,car.VehicleMesh)
 local a=m.StaticMesh
 m.parent=mesh();glass();eq(m.StaticMesh,a);eq(m.parent,car.VehicleMesh)
end
wind();wind()
local panel=actor("Door")
r.parts.Door_Front_L={slot="CarDoorFL",item=panel,mesh=mesh(),node={x=74,y=-76,z=70}}
local picker,release=require("priora_body").peer(root,r)
picker(pc);eq(#created,0)
pc.ItemBaseInHand=actor("BP_SprayCan_C");picker(pc);picker(pc)
eq(#created,3);eq(r.surfaceMesh.owner,car);eq(created[2].owner,panel)
for _,m in ipairs(created)do eq(m.mode,1);eq(m.channels[3],2);eq(m.channels[16],2);assert(not m.channels[2])end
r.parts.Door_Front_L=nil;picker(pc);assert(created[2].dead and created[3].dead)
pc.ItemBaseInHand=nil;picker(pc);assert(created[1].dead);release()
car.CarSeatDriver=obj{VehicleCameraOffset=vec(0,0,60)}
local view,reset=require("priora_driver").peer(root,r)
view(pc);eq(car.CarSeatDriver.VehicleCameraOffset.Z,60)
pc.Pawn=car;view(pc);eq(car.CarSeatDriver.VehicleCameraOffset.Z,72.8)
pc.Pawn=nil;view(pc);eq(car.CarSeatDriver.VehicleCameraOffset.Z,60);reset()
print("PASS cut glass + reattach, paint queries + removal, guest camera + exit")
local mount=mesh(car);car.FlightReactor=mount
local stock=actor("BP_FlightReactor_C")
stock.car=car;stock.RootMeshComponent=mesh(stock);mount.AttachedCarEquipableActor=stock
stock.RootMeshComponent.StaticMesh=obj{GetBoundingBox=function()return {Min=vec(-50,-10,-15),Max=vec(50,10,15)}end}
function stock.RootMeshComponent:K2_GetComponentLocation()return mount.RelativeLocation end
local tick,restore=require("roofguard").peer(root,r)
for i=1,20 do tick();eq(mount.RelativeLocation.Z,129.81+16)end
stock.name="CarItemEquipableActor_C";tick();eq(mount.RelativeLocation.Z,129.81)
mount.AttachedCarEquipableActor=nil;tick();eq(mount.RelativeLocation.Z,129.81)
restore();eq(mount.RelativeLocation.Z,20)
local ue=require("network_ue")
stock.name="BP_FlightReactor_C"
assert(not ue.showJet(root,stock,nil,nil))
local jet=actor("CarItemEquipableActor_C")
local done,m=ue.showJet(root,jet,nil,nil)
assert(m.StaticMesh.simple);eq(m.mode,1);eq(m.object,16);eq(m.channels[3],2);eq(m.channels[16],2)
eq(m.owner,jet);eq(jet.RootMeshComponent,m)
local actual=mesh(jet);jet.RootMeshComponent=actual;done();eq(jet.RootMeshComponent,actual);assert(m.dead and m.mode==0)
local remove,proxy=ue.showJet(root,jet,car,"Priora_game")
eq(proxy.parent,car.VehicleMesh);eq(proxy.RelativeLocation.Z,129.81);remove();eq(jet.RootMeshComponent,actual)
local cb
function NotifyOnNewObject(_,fn)cb=fn end
local c=require("coop_client").new(root,pc,require("peer_parts").new())
local w=require("coop_wire")
local point=obj{cls=lib,owner=jet,AttachSocketName=obj{name=w.name(8,{kind="J",id=21})},
 RelativeScale3D=w.encode(w.row("J",21,0,1,0),false,0)}
local list={}
function jet:K2_GetComponentsByClass()return list end
cb(jet);c:drain(10);eq(#c.pending,1)
list[1]={get=function()return point end};c:drain(80)
assert(c.state.J[21]);eq(#c.pending,0)
c:close();cb(jet);eq(#c.pending,0)
print("PASS stock reactor height, repeated updates, Jet8 query only, late marker and cleanup")
""")
