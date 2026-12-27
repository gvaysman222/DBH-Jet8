-- Only noninteractive graphics fixed to this car, plus the two displays
-- themselves. Never cull external actors, windows or removable items.
local M={}
local function v(o)return o and o:IsValid()end
local keys={"Console","Dashboard","InteriorShell","InteriorTrim","Mirror_Centre","Wipers","EngineBay","MatizBay","PrioraBay"}
function M.attach(root,r)
    if not r.views or r.passCount then return end
    local c=r.base or r.car
    local count=0
    local function hide(camera,mesh)
        if v(mesh) then camera:HideComponent(mesh);count=count+1 end
    end
    for _,q in ipairs(r.views.list)do
        if v(q.cam) then
            for _,m in ipairs(r.views.list)do hide(q.cam,m.plate) end
            for _,k in ipairs(keys)do
                local p=r.parts[k]
                if p and v(p.item)and p.item:GetAddress()==c:GetAddress()then hide(q.cam,p.mesh)end
            end
        end
    end
    r.passCount=count
    print("[ViewPass] "..r.model.." excluded="..count.."\n")
end
return M
