-- Boat, zeppelin and Skycutter measurements adapted for VYF1 compatibility from
-- Voyager: Forever 1.0.3 (HachiDog, CMaNGOS / Polestar), GPL-3.0.
-- Dock O'Clock changes, 2026-12-18: omit trajectories, derive initial headings,
-- organize stops by path and retime the Horde Skycutter from measured rides.
-- Routes marked serverClock use Cloverdev's Azeroth Tripview 1.16.3
-- timetable (GPLv3). Keep the original offsets in the same physical stop
-- order for saved sightings and VYF1 messages.
-- See COPYING.txt and README.md.
local _, ns = ...
ns.Paths = {}

-- t values are milliseconds within a repeating path, not live departure times.
-- UnitPosition coordinates are in yards. The pier and vessel centers may differ.
local function stop(id, side, name, map, x, y, arrival, departure, dx, dy, dockX, dockY)
    return {
        id = id, side = side, name = name, map = map, x = x, y = y,
        arrival = arrival, departure = departure, dx = dx, dy = dy,
        dockX = dockX or x, dockY = dockY or y,
    }
end

ns.Paths["path-11167"] = {
    period = 486207.14, kind = "boat", faction = "Alliance", serverClock = true,
    vyf = {
        period = 486155,
        stops = {
            { arrival = 43530, departure = 103554 },
            { arrival = 245597, departure = 305621 },
            { arrival = 390196, departure = 450219 },
        },
    },
    stops = {
        stop("boat-menethil-southshore", "a", "Menethil Harbor",
            0, -3709.5, -575.1, 43526, 103526, -30.4, 80.3),
        stop("boat-southshore-auberdine", "a", "Southshore",
            0, -1102.6, -554.7, 245665, 305665, -57, 213.3),
        stop("boat-auberdine-menethil", "a", "Auberdine",
            1, 6406.2, 823.1, 390266, 450266, 10.9, 70.3),
    },
}

ns.Paths["path-11391"] = {
    period = 271036.30, kind = "boat", serverClock = true,
    vyf = {
        period = 271091,
        stops = {
            { arrival = 37913, departure = 97936 },
            { arrival = 174415, departure = 234438 },
        },
    },
    stops = {
        stop("boat-tanaris-powderfuse", "a", "Steamwheedle Port",
            1, -6939.9, -4883.1, 37910, 97910, -58.7, -2, -6932.6, -4950.8),
        stop("boat-tanaris-powderfuse", "b", "Powderfuse Port",
            0, -8171, -5745, 174382, 234382, -47.8, 19.7, -8232.3, -5800.8),
    },
}

-- Alliance Skycutter. Voyager's service starts on Zephras Isle, while
-- the path's first timed stop is Dalaran. Use the vessel centers for rides.
ns.Paths["path-11398"] = {
    period = 358813.10, kind = "airship", faction = "Alliance", serverClock = true,
    vyf = {
        period = 358672,
        stops = {
            { arrival = 85102, departure = 145125 },
            { arrival = 252637, departure = 312660 },
        },
    },
    stops = {
        stop("airship-zephras-dalaran", "b", "Dalaran",
            0, 529.1, 422.1, 85155, 145155, -57.2, 134.5, 544.8, 424.2),
        stop("airship-zephras-dalaran", "a", "Zephras Isle",
            2991, 1842.7, 573.9, 252768, 312768, -32.8, 49.2, 1848.3, 569.1),
    },
}

-- Phase zero is arrival in Mulgore. Two dockside cycles took 378s and
-- 379s. Wall-clock flights took 102.80s out and 155.11s back. Split the
-- remaining 120.59s evenly between the two roughly one-minute stops.
-- The last measured Mulgore departure puts phase zero 2.653 s after
-- the server clock origin, modulo this circuit. This is only an estimate
-- until the first sighting. VYF1 still uses Voyager's original offsets.
ns.Paths["path-11457"] = {
    period = 378500, kind = "airship", faction = "Horde", clockOffset = 2653,
    vyf = {
        period = 320417,
        stops = {
            { arrival = 78412, departure = 138436 },
            { arrival = 222196, departure = 252208 },
        },
    },
    stops = {
        stop("airship-zephras-mulgore", "b", "Mulgore",
            1, -786.7, 371.4, 0, 60295, -232.2, 151.8, -802, 366.5),
        stop("airship-zephras-mulgore", "a", "Zephras Isle",
            2991, 1953.2, 1003.3, 163095, 223390, 29.8, 113.1, 1952.5, 1019.1),
    },
}

-- Two Stormwind departures 603 circuits apart agree with Tripview's
-- 246.63489 s loop to within 0.3 s. Keep the original VYF1 timetable
-- for old saves and messages. Both schedules start with Auberdine.
ns.Paths["path-11616"] = {
    period = 246634.89, kind = "boat", faction = "Alliance", serverClock = true,
    vyf = {
        period = 247081,
        stops = {
            { arrival = 34802, departure = 94825 },
            { arrival = 162080, departure = 222103 },
        },
    },
    stops = {
        stop("boat-stormwind-auberdine", "b", "Auberdine",
            1, 6548.3, 942.2, 34394, 94394, -51.5, 29.7),
        stop("boat-stormwind-auberdine", "a", "Stormwind Harbor",
            0, -8654.5, 1344.4, 161662, 221662, 42.8, 28.4),
    },
}

ns.Paths["path-241"] = {
    period = 350822.35, kind = "boat", serverClock = true,
    vyf = {
        period = 350818,
        stops = {
            { arrival = 66861, departure = 126887 },
            { arrival = 233741, departure = 293768 },
        },
    },
    stops = {
        stop("boat-bootybay-ratchet", "b", "Ratchet",
            1, -985.3, -3796.6, 66858, 126858, 49.2, -35.5, -1005.6, -3841.6),
        stop("boat-bootybay-ratchet", "a", "Booty Bay",
            0, -14298.1, 539.4, 233731, 293731, 105.8, -4.5, -14277.7, 582.9),
    },
}

ns.Paths["path-285"] = {
    period = 303466.20, kind = "zeppelin", faction = "Horde", serverClock = true,
    vyf = {
        period = 303463,
        stops = {
            { arrival = 38573, departure = 98603 },
            { arrival = 203559, departure = 263589 },
        },
    },
    stops = {
        stop("zeppelin-orgrimmar-gromgol", "b", "Grom'gol",
            0, -12441.2, 215.2, 38559, 98559, -100.8, -90, -12464, 231.6),
        stop("zeppelin-orgrimmar-gromgol", "a", "Orgrimmar",
            1, 1354, -4642.7, 203577, 263577, 107.7, -124.6, 1360.9, -4631.3),
    },
}

ns.Paths["path-292"] = {
    period = 329314.92, kind = "boat", faction = "Alliance", serverClock = true,
    vyf = {
        period = 329313,
        stops = {
            { arrival = 54297, departure = 114325 },
            { arrival = 217967, departure = 277995 },
        },
    },
    stops = {
        stop("boat-menethil-theramore", "a", "Menethil Harbor",
            0, -3905.2, -585.8, 54307, 114307, 74.4, 57),
        stop("boat-menethil-theramore", "b", "Theramore",
            1, -4016.4, -4740.6, 217990, 277990, 63.9, -73.1),
    },
}

ns.Paths["path-293"] = {
    period = 316102.83, kind = "boat", faction = "Alliance", serverClock = true,
    vyf = {
        period = 316251,
        stops = {
            { arrival = 41862, departure = 101875 },
            { arrival = 206420, departure = 266433 },
        },
    },
    stops = {
        stop("boat-auberdine-ruttheran", "b", "Rut'theran Village",
            1, 8533.7, 1025.1, 42033, 102033, -14.6, -89.8),
        stop("boat-auberdine-ruttheran", "a", "Auberdine",
            1, 6594.4, 759.8, 206286, 266286, 44.3, 80.8),
    },
}

ns.Paths["path-301"] = {
    period = 335297.20, kind = "zeppelin", faction = "Horde", serverClock = true,
    vyf = {
        period = 333044,
        stops = {
            { arrival = 53810, departure = 113840 },
            { arrival = 230877, departure = 290907 },
        },
    },
    stops = {
        stop("zeppelin-undercity-gromgol", "b", "Grom'gol",
            0, -12417.8, 208.2, 53877, 113877, 40.4, -177.6, -12406.9, 211.8),
        stop("zeppelin-undercity-gromgol", "a", "Undercity",
            0, 2054.7, 241.6, 233155, 293155, -63.9, -5.9, 2062.6, 235.3),
    },
}

ns.Paths["path-302"] = {
    period = 356287.20, kind = "zeppelin", faction = "Horde", serverClock = true,
    vyf = {
        period = 356284,
        stops = {
            { arrival = 49775, departure = 109793 },
            { arrival = 240706, departure = 300725 },
        },
    },
    stops = {
        stop("zeppelin-orgrimmar-undercity", "a", "Orgrimmar",
            1, 1331, -4649.6, 49775, 109775, -6.3, 58.6, 1318.1, -4658),
        stop("zeppelin-orgrimmar-undercity", "b", "Undercity",
            0, 2064, 288.6, 240694, 300694, 138.9, -9.3, 2062.4, 293),
    },
}

ns.Paths["path-303"] = {
    period = 317044.20, kind = "boat", faction = "Alliance", serverClock = true,
    vyf = {
        period = 317038,
        stops = {
            { arrival = 287026, departure = 30012 },
            { arrival = 90127, departure = 150150 },
        },
    },
    stops = {
        stop("boat-feathermoon", "a", "Feathermoon Stronghold",
            1, -4197.3, 3286.6, 287040, 30000, 0.8, -219.9),
        stop("boat-feathermoon", "b", "The Forgotten Coast",
            1, -4347.8, 2444.4, 90108, 150108, -100.4, 31.7),
    },
}

-- Select before any stop indexes or server-clock estimates are built. Keep
-- the original VYF1 schedules and stop order for both clients. Only these
-- two ferries changed in 1.60.2.71567 (TaxiPathNode 11616 and 293).
-- Estimated by sampling each Catmull-Rom segment in 160 steps between
-- map transfers, assuming 1 yd/s² acceleration, 30 yd/s max and 60 s stops.
local function revisedFerries()
    if not GetBuildInfo then return false end
    local version, _, _, interface = GetBuildInfo()
    if interface then return tonumber(interface) == 16002 end
    return version == "1.60.2"
end

if revisedFerries() then
    local west = ns.Paths["path-11616"]
    west.revised, west.period = true, 247514.02
    west.stops = {
        stop("boat-stormwind-auberdine", "b", "Auberdine",
            1, 6542.34, 941.60, 34647, 94647, -74.99, 32.57),
        stop("boat-stormwind-auberdine", "a", "Stormwind Harbor",
            0, -8646.77, 1345.70, 162494, 222494, 67.49, 44.72),
    }

    local north = ns.Paths["path-293"]
    north.revised, north.period = true, 317695.15
    north.stops = {
        stop("boat-auberdine-ruttheran", "b", "Rut'theran Village",
            1, 8533.86, 1018.19, 42223, 102223, -32.33, -143.49),
        stop("boat-auberdine-ruttheran", "a", "Auberdine",
            1, 6594.64, 768.43, 207620, 267620, 40.17, 104.77),
    }
end
