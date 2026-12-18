-- Boat, zeppelin and Skycutter measurements adapted for VYF1 compatibility from
-- Voyager: Forever 1.0.3 (HachiDog, CMaNGOS / Polestar), GPL-3.0.
-- Dock O'Clock changes, 2026-12-18: omit trajectories, derive initial headings,
-- organize stops by path and retime the Horde Skycutter. See COPYING.txt and README.md.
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
    period = 486155, kind = "boat", faction = "Alliance",
    stops = {
        stop("boat-menethil-southshore", "a", "Menethil Harbor",
            0, -3709.5, -575.1, 43530, 103554, -30.4, 80.3),
        stop("boat-southshore-auberdine", "a", "Southshore",
            0, -1102.6, -554.7, 245597, 305621, -57, 213.3),
        stop("boat-auberdine-menethil", "a", "Auberdine",
            1, 6406.2, 823.1, 390196, 450219, 10.9, 70.3),
    },
}

ns.Paths["path-11391"] = {
    period = 271091, kind = "boat",
    stops = {
        stop("boat-tanaris-powderfuse", "a", "Steamwheedle Port",
            1, -6939.9, -4883.1, 37913, 97936, -58.7, -2, -6932.6, -4950.8),
        stop("boat-tanaris-powderfuse", "b", "Powderfuse Port",
            0, -8171, -5745, 174415, 234438, -47.8, 19.7, -8232.3, -5800.8),
    },
}

-- Alliance Skycutter. Voyager's service starts on Zephras Isle, while
-- the path's first timed stop is Dalaran. Use the vessel centers for rides.
ns.Paths["path-11398"] = {
    period = 358672, kind = "airship", faction = "Alliance",
    stops = {
        stop("airship-zephras-dalaran", "b", "Dalaran",
            0, 529.1, 422.1, 85102, 145125, -57.2, 134.5, 544.8, 424.2),
        stop("airship-zephras-dalaran", "a", "Zephras Isle",
            2991, 1842.7, 573.9, 252637, 312660, -32.8, 49.2, 1848.3, 569.1),
    },
}

-- Phase zero is arrival in Mulgore. Two dockside cycles took 378s and
-- 379s. Wall-clock flights took 102.80s out and 155.11s back. Split the
-- remaining 120.59s evenly between the two roughly one-minute stops.
-- VYF1 still uses Voyager's original offsets.
ns.Paths["path-11457"] = {
    period = 378500, kind = "airship", faction = "Horde",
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

ns.Paths["path-11616"] = {
    period = 247081, kind = "boat", faction = "Alliance",
    stops = {
        stop("boat-stormwind-auberdine", "b", "Auberdine",
            1, 6548.3, 942.2, 34802, 94825, -51.5, 29.7),
        stop("boat-stormwind-auberdine", "a", "Stormwind Harbor",
            0, -8654.5, 1344.4, 162080, 222103, 42.8, 28.4),
    },
}

ns.Paths["path-241"] = {
    period = 350818, kind = "boat",
    stops = {
        stop("boat-bootybay-ratchet", "b", "Ratchet",
            1, -985.3, -3796.6, 66861, 126887, 49.2, -35.5, -1005.6, -3841.6),
        stop("boat-bootybay-ratchet", "a", "Booty Bay",
            0, -14298.1, 539.4, 233741, 293768, 105.8, -4.5, -14277.7, 582.9),
    },
}

ns.Paths["path-285"] = {
    period = 303463, kind = "zeppelin", faction = "Horde",
    stops = {
        stop("zeppelin-orgrimmar-gromgol", "b", "Grom'gol",
            0, -12441.2, 215.2, 38573, 98603, -100.8, -90, -12464, 231.6),
        stop("zeppelin-orgrimmar-gromgol", "a", "Orgrimmar",
            1, 1354, -4642.7, 203559, 263589, 107.7, -124.6, 1360.9, -4631.3),
    },
}

ns.Paths["path-292"] = {
    period = 329313, kind = "boat", faction = "Alliance",
    stops = {
        stop("boat-menethil-theramore", "a", "Menethil Harbor",
            0, -3905.2, -585.8, 54297, 114325, 74.4, 57),
        stop("boat-menethil-theramore", "b", "Theramore",
            1, -4016.4, -4740.6, 217967, 277995, 63.9, -73.1),
    },
}

ns.Paths["path-293"] = {
    period = 316251, kind = "boat", faction = "Alliance",
    stops = {
        stop("boat-auberdine-ruttheran", "b", "Rut'theran Village",
            1, 8533.7, 1025.1, 41862, 101875, -14.6, -89.8),
        stop("boat-auberdine-ruttheran", "a", "Auberdine",
            1, 6594.4, 759.8, 206420, 266433, 44.3, 80.8),
    },
}

ns.Paths["path-301"] = {
    period = 333044, kind = "zeppelin", faction = "Horde",
    stops = {
        stop("zeppelin-undercity-gromgol", "b", "Grom'gol",
            0, -12417.8, 208.2, 53810, 113840, 40.4, -177.6, -12406.9, 211.8),
        stop("zeppelin-undercity-gromgol", "a", "Undercity",
            0, 2054.7, 241.6, 230877, 290907, -63.9, -5.9, 2062.6, 235.3),
    },
}

ns.Paths["path-302"] = {
    period = 356284, kind = "zeppelin", faction = "Horde",
    stops = {
        stop("zeppelin-orgrimmar-undercity", "a", "Orgrimmar",
            1, 1331, -4649.6, 49775, 109793, -6.3, 58.6, 1318.1, -4658),
        stop("zeppelin-orgrimmar-undercity", "b", "Undercity",
            0, 2064, 288.6, 240706, 300725, 138.9, -9.3, 2062.4, 293),
    },
}

ns.Paths["path-303"] = {
    period = 317038, kind = "boat", faction = "Alliance",
    stops = {
        stop("boat-feathermoon", "a", "Feathermoon Stronghold",
            1, -4197.3, 3286.6, 287026, 30012, 0.8, -219.9),
        stop("boat-feathermoon", "b", "The Forgotten Coast",
            1, -4347.8, 2444.4, 90127, 150150, -100.4, 31.7),
    },
}
