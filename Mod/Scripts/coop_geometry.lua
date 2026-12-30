-- Resolve a part by its original layout. Placement still comes from the new
-- car's slot. Use only local manifests included in this build.
local W=require("coop_wire")
local M={}
local cache={}
local function nodes(root,model)
    local id=root..model
    if cache[id]then return cache[id]end
    local t={}
    local function add(file)
        local def=assert(loadfile(root.."Cars/"..file..".lua","t",{}))()
        for _,n in ipairs(def.nodes)do
            t[n.name]={file=def.file,n=n,palette=def.palette}
        end
    end
    add(model);add((model:gsub("_game","_trim")))
    if model=="LC200_game" then add("LC200LOD")
    elseif model=="Matiz_game"then add("MatizBody")end
    cache[id]=t
    return t
end
function M.source(root,r,actor,name,key)
    if not r.net or not key or key=="CarMotorV2" then return end
    local model,slot=r.net:origin(actor)
    if not W.model[model] or not W.slot[slot]or (r.model==model and key==slot)then return end
    if slot=="CarBanquetteLadaRear"or slot=="CarTankGasV2"or slot:match("^CarWheel")then return end
    local original=r.net:layout(model).byKey[slot]
    local destination=r.layout.byKey[key]
    if not original or not destination or not original.node or destination.node~=name then return end
    if original.part and destination.part and original.part~=destination.part then return end
    return nodes(root,model)[original.node]
end
return M
