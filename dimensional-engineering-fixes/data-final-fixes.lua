-- Dimensional Engineering Fixes
-- Two independent data-final-fixes bundled into one mod:
--   1. Alien Biomes water-cane autoplace
--   2. Dimensional Engineering roboport recharge threshold
-- The mod declares optional dependencies on Dimensional Engineering Core,
-- Logistics and Yeters, plus their legacy 5Dim counterparts and alien-biomes,
-- so its data-final-fixes runs after those mods whenever they are installed.

-- ===========================================================================
-- 1. Alien Biomes water-cane autoplace
-- ===========================================================================
-- Fix for: "Error while running setup for space-location prototype "yeters"
--           (planet): water-cane (entity) does not have an autoplace
--           specification."
--
-- Alien Biomes 0.8.x removes the autoplace specification from every "tree"
-- prototype whose name is not in its whitelist (prototypes/entity/trees.lua,
-- the "Disabling tree ..." loop). Its Space Age whitelist covers the Gleba
-- trees cuttlepop, slipstack, funneltrunk, hairyclubnub, teflilly, lickmaw,
-- stingfrond, boompuff and sunnycomb -- but not "water-cane", so this vanilla
-- Space Age tree loses its autoplace and silently stops generating on Gleba.
--
-- Dimensional Engineering Yeters (formerly 5dim_yeters) builds the map
-- generation settings of planet "yeters" from the Gleba name lists
-- (prototypes/yeters-map-gen.lua, glebaCollectableTreeNames), which do
-- include water-cane, and marks that autoplace group with
-- treat_missing_as_default = false. 5Dim Yeters then failed to load when the
-- name lost its specification; Dimensional Engineering Yeters 2.1.2 instead
-- drops missing entries in its data-final-fixes. Depending on load order that
-- either removes the Yeters setting before this block runs or keeps it after
-- the autoplace is restored.
--
-- This block puts the vanilla specification back. The values below are copied
-- verbatim from data/space-age/prototypes/entity/plants.lua, so Gleba
-- generation is restored exactly as Wube shipped it. It also makes sure the
-- water-cane entity setting exists on Yeters, so generation does not depend
-- on whether this block runs before or after the Yeters data-final-fixes.
--
-- It only acts when the specification is actually missing, so it stays
-- harmless if Alien Biomes fixes the whitelist later, and if either mod is not
-- installed.

do
    local water_cane = data.raw.tree and data.raw.tree["water-cane"]

    if water_cane and not water_cane.autoplace then
        water_cane.autoplace = {
            control = "gleba_plants",
            order = "a[tree]-d[decorative]-a[water-cane]",
            probability_expression = "min(0.8, (min(1, 1.5 * gleba_water_plant_ramp) + 0.5 * gleba_decal_noise - gleba_plants_noise - 0.5 * gleba_select(gleba_aux, 0.45, 0.55, 0.2, 0, 1) - 0.7) * control:gleba_plants:size)",
            richness_expression = 1
        }

        log("dimensional-engineering-fixes (water-cane): autoplace specification restored")
    end

    local yeters = data.raw.planet and data.raw.planet["yeters"]
    local map_gen_settings = yeters and yeters.map_gen_settings
    local autoplace_settings = map_gen_settings and map_gen_settings.autoplace_settings
    local entity_settings = autoplace_settings and autoplace_settings.entity
    local settings = entity_settings and entity_settings.settings

    if water_cane and water_cane.autoplace and settings and settings["water-cane"] == nil then
        settings["water-cane"] = {}
        log("dimensional-engineering-fixes (water-cane): Yeters autoplace setting restored")
    end
end

-- ===========================================================================
-- 2. Dimensional Engineering roboport recharge threshold
-- ===========================================================================
-- Dimensional Engineering Core
-- (lib/logistic/generation-roboport.lua, formerly 5dim_core) clamps
-- recharge_minimum against energy_usage:
--
--     if rechargeMinimum < inputs.energyUsage then
--         rechargeMinimum = inputs.energyUsage
--     end
--
-- but rechargeMinimum is energy (MJ) while inputs.energyUsage is power (MW).
-- From tier 5 upward energy_usage outgrows the work-scaled threshold and is
-- copied into recharge_minimum as if it were MJ. The result can exceed the
-- roboport's whole buffer capacity (tier 10: 7697 MJ threshold vs 4108 MJ
-- buffer), so a roboport that enters "recharging after power outage" can
-- never reach the threshold and stays stuck in that status forever.
--
-- Restore the intended 40% recharge threshold (40 MJ of the vanilla 100 MJ
-- buffer) on every Dimensional Engineering (and legacy 5Dim) roboport whose
-- threshold is at or above its buffer.

do
    local function parse_energy_joules(value)
        if type(value) == "number" then
            return value
        end
        if type(value) ~= "string" then
            return nil
        end

        local amount, unit = value:match("^%s*([%d%.eE%+%-]+)%s*([kKmMgGtTpP]?)")
        local number = tonumber(amount)
        if not number then
            return nil
        end

        local scale = ({ k = 1e3, m = 1e6, g = 1e9, t = 1e12, p = 1e15 })[(unit or ""):lower()] or 1
        return number * scale
    end

    local fixed, names = 0, {}

    for name, roboport in pairs(data.raw.roboport or {}) do
        if name:match("^dimensional%-engineering%-roboport%-") or name:match("^5d%-roboport%-") then
            local energy_source = roboport.energy_source
            local buffer = parse_energy_joules(energy_source and energy_source.buffer_capacity)
            local threshold = parse_energy_joules(roboport.recharge_minimum)

            if buffer and buffer > 0 and (not threshold or threshold >= buffer) then
                local target = buffer * 0.4
                roboport.recharge_minimum = string.format("%.3fMJ", target / 1e6)
                fixed = fixed + 1
                names[#names + 1] = string.format(
                    "%s=%.0f/%.0fMJ", name, target / 1e6, buffer / 1e6)
            end
        end
    end

    if fixed > 0 then
        log(string.format(
            "dimensional-engineering-fixes (roboport): restored recharge threshold on %d roboport(s): %s",
            fixed, table.concat(names, ", ")))
    else
        log("dimensional-engineering-fixes (roboport): no broken recharge thresholds found")
    end
end
