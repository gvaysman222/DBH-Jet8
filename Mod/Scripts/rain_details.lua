local M={}
function M.run(root,pc,r)
    local seen={}
    local function fields(o)
        local cls=o:GetClass()
        for i=1,5 do
            if not cls or not cls:IsValid() or seen[cls:GetAddress()]then return end
            seen[cls:GetAddress()]=true
            local list={}
            local function collect(a)
                local name=a:GetFName():ToString()
                local k=name:lower()
                if k:find("rain") or k:find("weather") or k:find("occlu") or k:find("indoor") or k:find("mask") or k:find("shelter") or k:find("block") or k:find("precip") or k:find("splash") then list[#list+1]=name end
            end
            cls:ForEachProperty(collect);cls:ForEachFunction(collect)
            print("[Pit-rain] "..cls:GetFName():ToString().." "..table.concat(list,", ").."\n")
            cls=cls:GetSuperStruct()
        end
    end
    for _,q in ipairs(FindAllOf("NiagaraComponent") or {})do
        if q:IsValid() and q:GetFName():ToString()=="Rain_Particles" then fields(q:GetOwner())end
    end
    fields(r.car)
    fields(r.parts.Windshield.item)
end
return M
