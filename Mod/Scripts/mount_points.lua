local M={}
function M.attach(root,r)return require("mount_geometry").attach(root,r)end
function M.test(root,pc,r)
    local f=io.open(root.."state/matiz-job.txt","r")
    local k=f and f:read("l")
    if f then f:close()end
    if k=="brushes"then require("brush_batch").run(root,pc,r)
    elseif k=="roof"then require("roof_scan").run(root,pc,r)
    elseif k=="body"then require("body_check").run(root,pc,r)
    elseif k=="surface"then require("body_surface").test(root,pc,r)
    elseif k=="detail"then require("surface_test").run(root,pc,r)
    elseif k=="markers"then require("mount_geometry").test(root,pc,r)
    elseif k=="verify"then require("track_trial").run(root,pc,r)
    end
end
return M
