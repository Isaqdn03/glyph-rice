-- local: springy motion, prefs → WINDOWS → spring. Rules.motionLua() runs animations.lua, then this on top of it, so it may
-- only touch leaves animations.lua sets too: turning it off just runs that file again.
-- The spring, curves and speeds are NoesiphOS's (github.com/noesiph/noesiphos, MIT, Copyright (c) 2026 noesiph)

hl.curve("noesiSoft", { type = "spring", mass = 1, stiffness = 300, damping = 28 })
hl.curve("noesiSnap", { type = "bezier", points = { { 0.2, 1 }, { 0.2, 1 } } })
hl.curve("noesiQuick", { type = "bezier", points = { { 0.15, 0 }, { 0.1, 1 } } })

hl.animation({ leaf = "windowsIn", enabled = true, speed = 2.5, spring = "noesiSoft", style = "popin 90%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 2, bezier = "noesiSnap", style = "popin 90%" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 2.5, spring = "noesiSoft" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 5, spring = "noesiSoft", style = "slidefade 20%" })
hl.animation({ leaf = "specialWorkspace", enabled = true, speed = 5, spring = "noesiSoft", style = "slidefadevert 20%" })
hl.animation({ leaf = "fade", enabled = true, speed = 1.5, bezier = "noesiQuick" })
hl.animation({ leaf = "border", enabled = true, speed = 2.5, bezier = "noesiSnap" })
