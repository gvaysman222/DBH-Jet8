"""No game or connections. Pass independent simulated replicas to the actual guest scanner."""
from pathlib import Path
import os,sys
from lupa.lua54 import LuaRuntime
os.chdir(sys.argv[1] if len(sys.argv)>1 else Path(__file__).resolve().parents[1])
LuaRuntime().execute(r"""
package.path='Scripts/?.lua;'
local function obj(t)
 t=t or {}
 function t:IsValid()return not self.dead end
 function t:GetAddress()return self end
 function t:GetOwner()return self.owner end
 function t:GetClass()return self.cls or self end
 function t:GetFName()return self end
 function t:ToString()return self.class end
 function t:GetWorld()return self.world end
 function t:HasAuthority()return self.host==true end
 function t:GetAttachParent()return self.parent end
 function t:IsVisible()return self.visible~=false end
 function t:SetVisibility(value)self.visible=value end
 function t:SetHiddenInGame(value)self.bHiddenInGame=value end
 return t
end
local world=obj()
local pc=obj{world=world}
local sc=obj{class="SceneComponent"}
function StaticFindObject(n)if n=="/Script/Engine.SceneComponent" then return sc end end
function FName(s)return s end
local function newPoint(car)
 local m=obj{cls=sc,owner=car}
 function m:K2_AttachToComponent(p)self.parent=p;return true end
 function m:K2_SetRelativeLocation(p)self.RelativeLocation=p end
 function m:SetIsReplicated(value)self.bReplicates=value end
 function m:K2_DestroyComponent()self.dead=true end
 table.insert(car.points,m)
 return m
end
local function car(kind,authority)
 local a=obj{world=world,host=authority,class=kind,VehicleMesh=obj(),StaticMesh_0=obj(),points={}}
 function a:K2_GetComponentsByClass(cls)
  assert(cls==sc)
  local list={}
  for i,p in ipairs(self.points)do list[i]={get=function()return p end}end
  return list
 end
 function a:AddComponentByClass(cls)assert(cls==sc and self.host);return newPoint(self)end
 function a:ForceNetUpdate()self.notified=true end
 return a
end
local all={}
function FindAllOf(k)
 local t={}
 for _,a in ipairs(all)do if a.class==k or k=="VehicleSystemBase"then t[#t+1]=a end end
 return t
end
local count,removed=0,0
package.loaded.standalone_visual={
 start=function(root,r)r.parts.Body={mesh=obj()};r.refresh=function()end;count=count+1 end,
 release=function(r)removed=removed+1 end
}
local Net=require("donor_marker")
local Peer=require("donor_peer")
local Store=require("standalone_store")
local client=Peer.open("./",{jets=function()return {}end})
local function copy(a,b,i)
 local m=a.points[i]
 assert(m.bReplicates)
 local n=newPoint(b)
 n.parent=b.VehicleMesh
 local p=m.RelativeLocation
 n.RelativeLocation={X=p.X+.09,Y=p.Y-.12,Z=p.Z+.15}
end
local function scan()for _=1,4 do client:update(pc)end end
for model,tag in pairs(Store.tags)do
 local kind=model=="LC200_game" and "Roader_C" or "LadaCarNew_C"
 local h=car(kind,true)
 assert(Net.publish(h,model) and h.notified and #h.points==2)
 assert(Net.publish(h,model) and #h.points==2)
 local b,stock=car(kind,false),car(kind,false)
 local wrong=car(kind=="Roader_C" and "LadaCarNew_C" or "Roader_C",false)
 b.GuidGarage=Store.struct(string.rep("a",32))
 all={b,h,stock,wrong}
 scan();assert(not next(client.cars))
 copy(h,b,2);scan();assert(not next(client.cars))
 copy(h,b,1);copy(h,wrong,1);copy(h,wrong,2)
 local before=count
 scan();scan();assert(count==before+1 and client.cars[b].model==model and not b.VehicleMesh:IsVisible())
 assert(not client.cars[h] and not client.cars[stock] and not client.cars[wrong] and stock.VehicleMesh:IsVisible())
 b.world=obj();scan();assert(not next(client.cars) and b.VehicleMesh:IsVisible())
 b.world=world;b.points={};b.GuidGarage=Store.struct(tag..string.rep("b",24))
 scan();assert(client.cars[b].model==model)
 b.GuidGarage=nil;b.points={}
 local d=dofile("Platforms/"..model..".lua")
 for _,s in ipairs(d.mounts)do
  local p=s.pos
  b[s.key]=obj{owner=b,RelativeLocation={X=p[1],Y=p[2],Z=p[3]}}
 end
 assert(Peer.identify(pc,b)==model)
 b.Vehicle_Wheel_DriverBack.RelativeLocation.X=500;assert(not Peer.identify(pc,b))
 client:close(); assert(not next(client.cars))
end
assert(count==removed)
print("PASS 3 models, GUID absent/ordinary, late and partial replicas, wrong class, stock, owner, geometry and teardown")
""")
