local M={}
function M.run(root,pc,r)
    for _,q in ipairs(FindAllOf("NiagaraComponent") or {})do
        if q:IsValid() and q:GetFName():ToString()=="Rain_Particles" then
            local w=q:GetOwner()
            local cls=w:GetClass():GetSuperStruct()
            cls:ForEachProperty(function(p)
                local k=p:GetFName():ToString()
                if k=="Weather Particle Collision Channel" or k=="Occlusion Trace Channel" or k=="Raining Factor" then
                    print("[Pit-channel] "..p:GetFullName().."="..tostring(w[k]).."\n")
                end
            end)
        end
    end
end
return M
