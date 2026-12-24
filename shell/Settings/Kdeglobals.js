.pragma library
.import "Kconfig.js" as Kconfig

// The value of [KDE] AnimationDurationFactor in a kdeglobals text; KDE's default is 1.
function animationFactor(ini) {
    return Number(Kconfig.valueIn(ini, "KDE", "AnimationDurationFactor") ?? 1);
}
