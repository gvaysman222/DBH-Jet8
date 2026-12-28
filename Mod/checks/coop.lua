local W=require("coop_wire")
local I=require("coop_id")
local M=require("coop_host")
local C=require("coop_client")
local J=require("coop_jet")
local P=require("peer_parts")
local Peer=require("donor_peer")
local function eq(x,y)assert(x==y,tostring(x).." ~= "..tostring(y))end
local test={W.row("P",3,2,48,W.maxId,48),W.row("P",4,1,1,0,0),
    W.row("J",5,W.maxId,3,99999999999),W.row("J",6,0,4,0),
    W.row("D",7,3600,3000,16000,1000,300,255),
    W.row("F",8,4095,4095,4095,255,255)}
for _,r in ipairs(test)do
    local q={kind=r.kind=="P"and "P" or r.kind=="J"and "J"or "C",id=r.id}
    if q.kind~="J"then q.model=r.kind=="P"and r[1]or 1 end
    if q.kind=="P"then q.slot=r[2]end
    local meta=assert(W.parse(W.name(72,q)))
    for _,pulse in ipairs({true,false})do
        local vec=W.encode(r,pulse,100000000001)
        assert(W.equal(r,W.decode(meta,r.kind,vec,100001)))
        vec.X=1
        assert(not W.decode(meta,r.kind,vec,100001))
    end
end
for _,s in ipairs({"J8V2_1_P_4_2_1","J8V2_1_C_1_0_0","J8V2_1_P_1_0_3","J8V2_1_J_1_0_4","J8V2_1_A_1_0_4","J8V2_3_C_1_0_999999999"})do
    assert(not W.parse(s))
end
print("PASS bounded state vectors, invalid tags and incomplete snapshots")
local updates=0
local now=1000
local function obj(t)
    t=t or {}
    function t:IsValid()return not self.dead end
    function t:GetAddress()return self end
    function t:GetOwner()return self.owner end
    function t:GetClass()return self.cls or self end
    function t:GetWorld()return self.world end
    function t:GetFName()return self end
    function t:ToString()return self.kind end
    function t:HasAuthority()return self.host==true end
    function t:GetAttachParentActor()return self.parent end
    function t:K2_GetActorLocation()return {X=self.x or 0,Y=0,Z=0}end
    function t:IsLocalPlayerController()return self.isLocal==true end
    function t:ForceNetUpdate()end
    function t:FlushNetDormancy()end
    function t:GetVelocity()return {X=1000,Y=0,Z=0}end
    return t
end
local world,remoteWorld,sc=obj(),obj(),obj()
local stat=obj()
function stat:GetTimeSeconds()return now/1000 end
function stat:GetGameState()return {GetServerWorldTimeSeconds=function()return now/1000 end}end
local guid=obj()
function guid:NewGuid()return {A=7}end
function StaticFindObject(path)
    if path:find("KismetGuidLibrary")then return guid end
    if path:find("SceneComponent")then return sc end
    if path:find("GameplayStatics")then return stat end
end
function FName(name)return obj{kind=name}end
local function actor(host,kind)
    local a=obj{world=host and world or remoteWorld,host=host,kind=kind,RootComponent=obj(),points={}}
    function a:AddComponentByClass(cls)
        assert(self.host and cls==sc)
        local m=obj{owner=self,cls=cls}
        function m:K2_AttachToComponent(p,k)self.AttachSocketName=k;return true end
        function m:SetIsReplicated(enabled)self.bReplicates=enabled end
        function m:SetRelativeScale3D(v)self.RelativeScale3D=v;updates=updates+1 end
        function m:K2_SetRelativeLocation(v)self.RelativeLocation=v;updates=updates+1 end
        function m:K2_DestroyComponent()self.dead=true end
        self.points[#self.points+1]=m
        return m
    end
    function a:K2_GetComponentsByClass()
        local r={}
        for i,m in ipairs(self.points)do r[i]={get=function()return m end}end
        return r
    end
    return a
end
local clientPC=actor(false,"Controller")
clientPC.Pawn=actor(false,"Pawn")
local guest=C.new("./",clientPC,P.new())
local hostPC=actor(true,"Controller")
hostPC.isLocal=true
local viewer=actor(true,"Controller")
viewer.Pawn=actor(true,"Pawn")
local guests={hostPC,viewer}
local items={}
function FindAllOf(t)
    if t=="CarItemEquipableActor_C"then return items end
    if t=="PlayerController"then return guests end
    return {}
end
local rigs={}
local cars={}
for i,model in ipairs(W.models)do
    local a=actor(true,i==1 and "Roader_C" or "LadaCarNew_C")
    a.VehicleMesh=obj()
    rigs[i]={model=model,car=a,parts={}}
    cars[i]=a
end
local function attach(a,key,part)
    local slot=obj{owner=a,AttachedCarEquipableActor=part}
    a[key]=slot
    if part then part.parent=a;part.ParentCarEquipableV2=slot end
end
local seat=actor(true,"RoderSeat_C")
seat.CarPart=7
attach(cars[1],"CarSeatDriver",seat)
rigs[1].parts.Seat_L={item=seat,slot="CarSeatDriver"}
local motor=actor(true,"RoderMotor_C");motor.IsStart=true;motor.RPM=.5;motor.RPMMax=8000;motor.Heat=75
local battery=actor(true,"Battery");battery.CapacityLeft=1
local wheel=actor(true,"Steering");wheel.RootMeshComponent=obj{RelativeRotation={Yaw=170}}
attach(cars[1],"CarMotorV2",motor);attach(cars[1],"CarBatteryV2",battery);attach(cars[1],"CarSteeringWheelV2",wheel)
local paint={tint={R=.5,G=.25,B=.75},r=.5,p=.7}
rigs[1].finishGroups={[cars[1]]=paint}
local jetActor=actor(true,"CarItemEquipableActor_C")
jetActor.CarPart=108
attach(cars[1],"FlightReactor",jetActor)
local phase,start=1,0
local jet={each=function(fn)fn(jetActor,phase,start)end}
local session={pc=hostPC,level=world,rigs=rigs}
local host=M.new(session)
local copies={}
local function step(ms)
    now=ms
    host:step(now,jet)
    for m,c in pairs(copies)do
        c.RelativeLocation=m.RelativeLocation
        c.RelativeScale3D=m.RelativeScale3D
    end
    guest:drain(now)
    assert(not next(host.errors))
end
step(1000)
local function copy(a)
    local other=actor(false,a.kind)
    for i,m in ipairs(a.points)do
        assert(m.bReplicates)
        other.points[i]=obj{owner=other,cls=sc,AttachSocketName=m.AttachSocketName,
            RelativeScale3D=m.RelativeScale3D,RelativeLocation=m.RelativeLocation}
        copies[m]=other.points[i]
    end
    return other
end
local replicas={}
local records={}
for i,a in ipairs(cars)do
    local b=copy(a);b.VehicleMesh=obj()
    replicas[i]=b;records[b]={model=rigs[i].model,base=b}
    local model,_,via=Peer.identify(clientPC,b,guest)
    eq(model,W.models[i]);eq(via,"network")
end
local cid=guest:id(replicas[1])
local dial=guest.state.D[cid]
eq(dial[1],3500);eq(dial[2],360);eq(dial[3],4000)
eq(guest.state.F[cid][1],512);eq(guest.state.F[cid][4],128)
local seatReplica=copy(seat)
local sid=guest:id(seatReplica)
eq(guest.state.P[sid][3],cid)
local total=updates
step(1100);eq(total,updates)
seat.parent=nil;seat.ParentCarEquipableV2=nil;cars[1].CarSeatDriver=nil
step(1200);eq(guest.state.P[sid][3],0)
attach(cars[3],"CarSeatPassenger",seat);step(1400)
eq(guest.state.P[sid][3],guest:id(replicas[3]))
local model,slot=guest:origin(seatReplica)
eq(model,"LC200_game");eq(slot,"CarSeatDriver")
seatReplica.dead=true;seatReplica=copy(seat)
eq(guest:id(seatReplica),sid);eq(guest:origin(seatReplica),"LC200_game")
paint.r=0;motor.RPM=.75;step(1700);eq(guest.state.F[cid][4],0);eq(guest.state.D[cid][3],6000)
local total=updates
viewer.Pawn.x=85000;step(3800);eq(updates,total)
viewer.Pawn.x=0;step(4000);assert(updates>total)
local late=actor(true,"Controller");late.Pawn=actor(true,"Pawn")
guests[3]=late;step(4600)
local latePeer=C.new("./",clientPC,P.new())
latePeer:id(seatReplica);latePeer:id(replicas[1])
local lateState=latePeer.state
eq(lateState.P[sid][3],guest:id(replicas[3]))
eq(lateState.C[cid][1],1)
print("PASS three native proxies, paint, wear, dashboard, loose seat, transfer, streaming, 800m gate and late join")
local ja=copy(jetActor)
items={ja}
guest:discover(now)
local jid=guest:id(ja)
assert(jid and guest.state.J[jid][2]==1)
local U=require("network_ue")
local released,plays,offset=0,0,0
local detached,created,flashes=0,0,0
local function noop()end
local function visual()
    local m=obj()
    function m:K2_GetComponentLocation()return {X=0,Y=0,Z=100}end
    function m:SetCollisionEnabled(mode)eq(mode,0)end
    function m:SetStaticMesh()return true end
    function m:K2_AttachToComponent(parent)assert(parent);return true end
    function m:K2_DetachFromComponent()detached=detached+1 end
    function m:K2_DestroyComponent()self.dead=true end
    for _,k in ipairs({"SetMobility","SetGenerateOverlapEvents","SetRelativeScale3D","SetVisibility",
        "K2_SetRelativeRotation","K2_SetRelativeLocationAndRotation","K2_SetWorldLocationAndRotation"})do m[k]=noop end
    return m
end
function ja:AddComponentByClass()
    created=created+1
    return visual()
end
replicas[1].GetActorForwardVector=function()return {X=1,Y=0,Z=0}end
replicas[1].GetActorRightVector=function()return {X=0,Y=1,Z=0}end
package.loaded.native={paint=noop,loadMesh=function(_,collision)eq(collision,false);return obj()end,
 warm=function(q)
    q.flame=visual();q.flame.Activate=function()flashes=flashes+1 end;q.flame.Deactivate=noop
    q.lamp=visual();q.lamp.SetIntensity=noop
 end}

function U.showJet(root,a,car,model)
    assert(a==ja and car==replicas[1] and model=="LC200_game")
    return function()released=released+1 end,visual()
end
function stat:SpawnSound2D(pc,wave,vol,pitch,t)
    assert(pc==clientPC and vol>0)
    plays=plays+1;offset=t;return obj()
end
function jet.loadSound(path,fn)fn(obj())end
local fx=J.new("./",guest,jet)
assert(not next(fx:refresh(records)))
attach(replicas[1],"FlightReactor",ja)
assert(fx:refresh(records)[ja])
phase=2;start=5000;step(5000)
fx:refresh(records)
now=5200;fx:step(now);eq(plays,1);eq(offset,.2)
step(7200);fx:refresh(records);fx:step(now);eq(plays,1)
phase=3;step(11060);fx:refresh(records);fx:step(now);eq(plays,1)
eq(J.elapsed(guest.state.J[jid],now,now),6060)
eq(flashes,1);eq(created,4)
for _,ms in ipairs({11100,11540,12010,12160,12660})do
    now=ms;fx:step(now)
end
eq(detached,4);eq(plays,1);eq(flashes,1)
ja.dead=true;fx:refresh(records);eq(released,1)
fx:close();guest:close();host:close()
for _,a in ipairs(cars)do assert(a.points[1].dead)end
print("PASS Jet8 missing GUID and late parent, audio offset, repeat suppression, separation signal, cleanup")
