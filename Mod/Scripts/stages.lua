-- slots refer to the 1-based palette in Jet8/Scripts/roof.lua.
-- Model space is +Y forward and +Z up in DBH. Offsets are unscaled centimetres.
-- fan_spin replaces fan if using a rotating rotor. Do not display both.
return {
    nozzle={file="nozzle.glb",slots={1,6,2,5},offset={X=0,Y=0,Z=0}},
    body={file="body.glb",slots={1,4,3,2,5},offset={X=0,Y=0,Z=0}},
    frame={file="frame.glb",slots={1,2,3},offset={X=0,Y=0,Z=0}},
    fan={file="fan.glb",slots={2,3},offset={X=0,Y=0,Z=0}},
    fan_spin={file="fan_spin.glb",slots={2,3},offset={X=0,Y=62,Z=39}},
}
