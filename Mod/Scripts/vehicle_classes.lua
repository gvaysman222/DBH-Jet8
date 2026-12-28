-- The packaged class path is the identity. It is never a compatibility test.
-- DBH's existing slot checks stay in charge of accepting another car's part.
local M={vehicles={},byName={},items={},families={"Roader_C","LadaCarNew_C"}}
local function v(o)return (type(o)=="userdata" or type(o)=="table") and o.IsValid and o:IsValid()end
for _,row in ipairs(require("class_catalog"))do
    local model,key,name,parent=table.unpack(row)
    local short=name.."_C"
    local q={model=model,key=key,name=short,parent=parent,path="/Game/Jet8/"..name.."."..short}
    assert(not M.byName[short])
    M.byName[short]=q
    M.items[model]=M.items[model] or {}
    if key=="" then
        M.vehicles[model]=q
        M.families[#M.families+1]=short
    else M.items[model][key]=q end
end
function M.describe(a)
    if not v(a)then return end
    local c=a:GetClass()
    if not v(c) then return end
    local q=M.byName[c:GetFName():ToString()]
    if q and c:GetFullName():match("%s(/%S+)$")==q.path then return q end
end
function M.vehicle(a)
    local q=M.describe(a)
    if q and q.key==""then return q.model end
end
-- Resolve the visual from the seat itself. Use the receiving socket only
-- for placement, even when a passenger seat moved to the driver's side.
local assets={}
function M.seat(root,actor)
    local q=M.describe(actor)
    if not q or not q.key:match("^CarSeat")then return end
    local cached=assets[q.path]
    if cached then return cached end
    local file=q.model=="LC200_game" and "LC200LOD" or q.model
    local t=assert(loadfile(root.."Cars/"..file..".lua","t",{}))()
    local tag=q.name:match("_(Seat_.+)_C$")
    for _,n in ipairs(t.nodes)do
        if n.name==tag then
            cached={file=t.file,n=n,palette=t.palette}
            assets[q.path]=cached
            return cached
        end
    end
end
function M.load(q)
    if not q then return end
    local c=StaticFindObject(q.path)
    if not v(c) and type(LoadAsset)=="function" then
        local ok,res=pcall(LoadAsset,q.path)
        if ok then c=res end
        if not v(c) then c=StaticFindObject(q.path)end
    end
    -- Separate IoStore content isn't indexed in the base game's registry.
    -- Resolve a mounted package by its complete class path on the game thread.
    if not v(c) then
        local lib=StaticFindObject("/Script/Engine.Default__KismetSystemLibrary")
        if v(lib)then
            local ok,res=pcall(function()
                local path=lib:MakeSoftClassPath(q.path)
                return lib:LoadClassAsset_Blocking(lib:Conv_SoftClassPathToSoftClassRef(path))
            end)
            if ok then c=res end
        end
    end
    if not v(c) or c:GetFullName():match("%s(/%S+)$")~=q.path then return end
    local parent=c:GetSuperStruct()
    if v(parent) and parent:GetFullName():match("%s(/%S+)$")==q.parent then return c end
end
-- Opt in only from the isolated test build. Stock sessions must never
-- acquire references to packages that the stable launcher does not install.
function M.mounted()
    local paths=StaticFindObject("/Script/Engine.Default__BlueprintPathsLibrary")
    if not v(paths)then return false end
    local dir=paths:ProjectContentDir():ToString()
    return paths:FileExists(dir.."Jet8/Jet8Classes.version")
end
-- Validate the full set once, before any factory changes a car or a slot.
-- Keep the same choice throughout this process, including world changes.
function M.preflight()
    if not M.mounted() then return false,"package not mounted"end
    for _,row in ipairs(require("class_catalog"))do
        local q=M.byName[row[3].."_C"]
        if not M.load(q) then return false,"missing class or invalid parent "..q.path end
    end
    return true,"ready"
end
local mode={}
function M.enabled(root)
    if mode[root]~=nil then return mode[root]end
    mode[root]=false
    local f=io.open(root.."classes.enabled","rb")
    if not f then return false end
    local line=f:read("l");f:close()
    if line~="Jet8-UE52-1" then return false end
    local ok,loaded,reason=pcall(M.preflight)
    mode[root]=ok and loaded==true
    if not mode[root] then
        print("[J8Classes] "..tostring(ok and reason or loaded)..", retaining original DBH classes\n")
    end
    return mode[root]
end
function M.prepare(model)
    local q=assert(M.vehicles[model])
    local base=assert(M.load(q),"unavailable class "..q.path)
    local parts={}
    for key,p in pairs(M.items[model])do
        parts[key]=assert(M.load(p),"unavailable part "..p.path)
    end
    return base,parts
end
function M.defaults(car,parts)
    -- Only change the default spawn choice on a new actor, never change
    -- CarEquipableActorClass, CarPart, an occupied slot or the parent CDO.
    assert(car:HasAuthority() and car.FromSaveVar~=true and M.vehicle(car))
    for key,c in pairs(parts)do
        local slot=car[key]
        if v(slot) and v(slot:GetOwner()) and slot:GetOwner():GetAddress()==car:GetAddress()
            and not v(slot.AttachedCarEquipableActor) then
            slot.InitialCarEquipableActorClass=c
        end
    end
end
return M
