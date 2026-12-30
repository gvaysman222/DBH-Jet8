"""Check render and transfer using the GLB manifests in a local build."""
import os, sys
from pathlib import Path
from lupa.lua54 import LuaRuntime
os.chdir(Path(__file__).resolve().parents[1])
lua=LuaRuntime()
lua.globals().root=Path(sys.argv[1]).resolve().as_posix()+'/'
lua.execute(r"""
package.path="Scripts/?.lua;"..package.path
local Visual=require("standalone_visual")
local client=require("coop_client")
local W=require("coop_wire")
local pool=require("peer_parts").new()
local no=function()end
local count=0
local function obj(x)
 x=x or {}
 function x:IsValid()return not self.dead end
 function x:GetAddress()return self end
 function x:GetFName()return self end
 function x:GetClass()return self end
 function x:ToString()return self.kind or "native" end
 function x:GetWorld()return self.world end
 return x
end
local function component()
 local c=obj{mats={}}
 function c:K2_GetComponentLocation()return self.p end
 c.scale={X=1,Y=1,Z=1}
 function c:K2_GetComponentScale()
  local s=self.scale
  if self.absolute or not self.parent then return s end
  local t=self.parent:K2_GetComponentScale()
  return {X=s.X*t.X,Y=s.Y*t.Y,Z=s.Z*t.Z}
 end
 function c:SetRelativeScale3D(s)self.scale=s end
 function c:SetAbsolute(pos,rot,scale)assert(not pos and not rot);self.absolute=scale end
 function c:K2_AttachToComponent(p,_,_,_,rule)
  local s=self:K2_GetComponentScale()
  self.parent=p
  if rule==1 and not self.absolute then
   local t=p:K2_GetComponentScale()
   self.scale={X=s.X/t.X,Y=s.Y/t.Y,Z=s.Z/t.Z}
  end
  return true
 end
 function c:GetAttachParent()return self.parent end
 function c:K2_SetRelativeLocationAndRotation(p,r)self.p=p;self.r=r end
 function c:K2_DestroyComponent()self.dead=true end
 function c:SetVisibility(x)self.visible=x end
 function c:SetHiddenInGame(x)self.bHiddenInGame=x end
 function c:IsVisible()return self.visible~=false end
 function c:SetStaticMesh(m)self.asset=m;return true end
 function c:GetNumMaterials()return #self.asset.node.slots end
 function c:SetCollisionEnabled(n)assert(n==0)end
 function c:SetMaterial(i,m)self.mats[i]=m end
 function c:GetMaterial(i)return self.mats[i]end
 function c:CreateDynamicMaterialInstance(i)
  local m=obj{kind="MaterialInstanceDynamic"}
  function m:SetVectorParameterValue(k,c)self[k]=c end
  function m:SetScalarParameterValue(k,s)self[k]=s end
  self.mats[i]=m
  return m
 end
 c.SetMobility=no;c.SetGenerateOverlapEvents=no
 return c
end
local function actor()
 local a=obj{RootMeshComponent=component(),VehicleMesh=component()}
 function a:K2_GetComponentsByClass()return {{get=function()return self.RootMeshComponent end}}end
 a.RootMeshComponent.StaticMesh=obj{GetFullName=function()return "/Game/Stock"end}
 function a:AddComponentByClass()count=count+1;return component()end
 return a
end
function FName(q)return q end
function RegisterHook()end
local lib=obj()
function lib:GetTimeSeconds()return 1 end
function StaticFindObject()return lib end
function lib:glTFLoadAssetFromFilename(path)
 local t=dofile((path:gsub("%.glb$",".lua")))
 local d=obj()
 function d:LoadStaticMesh(i)
  for _,n in ipairs(t.nodes)do
    if n.mesh==i then return obj{node=n,path=path}end
  end
  error("node missing "..path)
 end
 return d
end
local net=client.new(root,actor(),pool)
local origins={}
function net:origin(a)
 local pair=origins[a]
 if pair then return pair[1],pair[2] end
end
local rigs={}
for _,model in ipairs(W.models) do
 local def=net:layout(model)
 local r={base=actor(),client=true,donorPeer=true,model=model,layout=def,
   sockets={},parts={},origin={X=def.origin[1],Y=def.origin[2],Z=def.origin[3]},pool=pool,net=net}
 for k in pairs(def.byKey)do
  assert(W.slot[k],k)
  local a=actor()
  r.sockets[k]={AttachedCarEquipableActor=a}
  origins[a]={model,k}
 end
 Visual.start(root,r)
 local body=r.parts.Body or r.parts.Chassis
 assert(body and r.parts.Steering and r.parts[def.byKey.CarSeatDriver.node])
 local before=count
 r.refresh();assert(before==count)
 local finish=require("finish")
 local paintRow={100,200,300,12,100,seq=4}
 finish.peer(body,model,body.node.name,paintRow)
 assert(body.finishSeq==4)
 finish.peer(r.parts.Steering,model,"Steering",paintRow)
 assert(not r.parts.Steering.finishSeq)
 local saved=body.mesh
 r.parts.Steering.mesh.dead=true;r.refresh()
 assert(r.parts.Steering.mesh:IsValid()and count==before+1 and body.mesh==saved)
 rigs[model]=r
end
local cycles=0
local function checkSize(m,q,name,step)
 local t=m:K2_GetComponentScale()
 for _,k in ipairs({"X","Y","Z"})do
  assert(math.abs(t[k]-q)<1e-6,("%s cycle %d %s expected %.4f, got %.4f"):format(name,step,k,q,t[k]))
 end
end
for _,model in ipairs({"Priora_game","Matiz_game","LC200_game"})do
 local r=rigs[model]
 local function cycle(key)
  local slot=r.sockets[key]
  local item=slot.AttachedCarEquipableActor
  local rootMesh=item.RootMeshComponent
  local tracked={}
  for name,p in pairs(r.parts)do
   if p.item==item then tracked[name]=p.mesh end
  end
  if not next(tracked)then return end
  for i=1,20 do
   local scale={X=.62,Y=.79,Z=.83}
   rootMesh:SetRelativeScale3D(scale)
   local function verify()
    for name,m in pairs(tracked)do
     local wheel=model=="LC200_game" and (name:match("^Tire_") or name:match("^Rim_"))
     checkSize(m,wheel and 35.8/40.0641 or 1,model.."/"..name,i)
    end
   end
   r.sockets[key]={};r.withdraw();r.refresh()
   assert(rootMesh.scale==scale)
   rootMesh:SetRelativeScale3D({X=1,Y=1,Z=1})
   verify()
   rootMesh:SetRelativeScale3D(scale)
   r.sockets[key]=slot;r.refresh();verify()
   for name,m in pairs(tracked)do
    assert(r.parts[name].mesh==m)
    if model=="LC200_game" and (name:match("^Tire_")or name:match("^Rim_"))then assert(math.abs(m.p.Y)==81)end
   end
   assert(rootMesh.scale==scale)
   cycles=cycles+1
  end
 end
 cycle("CarMotorV2")
 for key in pairs(r.sockets)do if key~="CarMotorV2"then cycle(key)end end
 if model=="Matiz_game"then assert(r.parts.Engine.mesh.asset.path:find("MatizMotor.glb",1,true))
 else
  assert(not r.parts.Engine and r.sockets.CarMotorV2.AttachedCarEquipableActor.RootMeshComponent:IsVisible())
 end
end
print("PASS "..cycles.." removal/refit cycles, nonuniform parents, original scales and LC wheel track")
local lc,p=rigs.LC200_game,rigs.Priora_game
local a=lc.sockets.CarSeatDriver.AttachedCarEquipableActor
local m=lc.parts.Seat_L.mesh
lc.sockets.CarSeatDriver={};lc.withdraw();lc.refresh()
assert(pool.owns(a)and m:IsValid()and not a.RootMeshComponent:IsVisible())
p.sockets.CarSeatPassenger={};p.withdraw();p.refresh()
p.sockets.CarSeatPassenger={AttachedCarEquipableActor=a};p.refresh()
assert(p.parts.Seat_Front_R.mesh==m and m.asset.path:match("LC200") and not pool.owns(a))
m.dead=true;p.refresh()
local respawned=p.parts.Seat_Front_R.mesh
assert(respawned.asset.path:match("LC200") and respawned.asset.node.name=="Seat_L")
assert(not a.RootMeshComponent:IsVisible())
for _,r in pairs(rigs)do Visual.release(r)end
pool.close();net:close()
assert(a.RootMeshComponent:IsVisible())
print("PASS all three model manifests, all mapped sockets, lost wheel visual, seat in hand, cross-fit and reconstruction")
""")
