-- NauticusClassicResurrected 1.5.5 (psynct, MIT), Forever timetable.
-- Platform N arrives at the cumulative offset before its platN sample
-- and departs at the end of that sample. All values below use milliseconds.
-- Keep the source period precision and cycle origin separate from Voyager's.
local _, ns = ...
ns.NauticRoutes = {
    [1] = {
        path = "path-302", period = 356.28836360078276 * 1000,
        stops = {
            ["zeppelin-orgrimmar-undercity:a"] = { arrival = 0, departure = 60000 },
            ["zeppelin-orgrimmar-undercity:b"] = { arrival = 191139, departure = 251139 },
        },
    },
    [2] = {
        path = "path-285", period = 303.4671353784595 * 1000,
        stops = {
            ["zeppelin-orgrimmar-gromgol:a"] = { arrival = 0, departure = 60000 },
            ["zeppelin-orgrimmar-gromgol:b"] = { arrival = 138314, departure = 198314 },
        },
    },
    [3] = {
        path = "path-301", period = 335.2982692023634 * 1000,
        stops = {
            ["zeppelin-undercity-gromgol:a"] = { arrival = 0, departure = 60000 },
            ["zeppelin-undercity-gromgol:b"] = { arrival = 155978, departure = 215978 },
        },
    },
    [4] = {
        path = "path-241", period = 350.8233330757341 * 1000,
        stops = {
            ["boat-bootybay-ratchet:b"] = { arrival = 0, departure = 60000 },
            ["boat-bootybay-ratchet:a"] = { arrival = 166808, departure = 226808 },
        },
    },
    -- The Forever override replaces the two-stop Era crossing.
    [5] = {
        path = "path-11167", period = 486226,
        stops = {
            ["boat-menethil-southshore:a"] = { arrival = 0, departure = 60000 },
            ["boat-southshore-auberdine:a"] = { arrival = 202265, departure = 262276 },
            ["boat-auberdine-menethil:a"] = { arrival = 345796, departure = 404997 },
        },
    },
    [6] = {
        path = "path-292", period = 329.3162968069666 * 1000,
        stops = {
            ["boat-menethil-theramore:a"] = { arrival = 0, departure = 60000 },
            ["boat-menethil-theramore:b"] = { arrival = 164003, departure = 224003 },
        },
    },
    [7] = {
        path = "path-293", period = 316.254198816156 * 1000,
        stops = {
            ["boat-auberdine-ruttheran:b"] = { arrival = 0, departure = 60000 },
            ["boat-auberdine-ruttheran:a"] = { arrival = 164465, departure = 224465 },
        },
    },
    [8] = {
        path = "path-303", period = 317.0452004189944 * 1000,
        stops = {
            ["boat-feathermoon:a"] = { arrival = 0, departure = 60000 },
            ["boat-feathermoon:b"] = { arrival = 119881, departure = 179881 },
        },
    },
    -- 9 and 10 are Deeprun Trams. Stormwind's first platform is sample 20.
    [11] = {
        path = "path-11616", period = 246500,
        stops = {
            ["boat-stormwind-auberdine:a"] = { arrival = 17469, departure = 77105 },
            ["boat-stormwind-auberdine:b"] = { arrival = 135092, departure = 195091 },
        },
    },
    [12] = {
        path = "path-11457", period = 347000,
        stops = {
            ["airship-zephras-mulgore:a"] = { arrival = 0, departure = 29597 },
            ["airship-zephras-mulgore:b"] = { arrival = 182432, departure = 242436 },
        },
    },
    [13] = {
        path = "path-11398", period = 353000,
        stops = {
            ["airship-zephras-dalaran:a"] = { arrival = 0, departure = 59200 },
            ["airship-zephras-dalaran:b"] = { arrival = 183953, departure = 243972 },
        },
    },
    [14] = {
        path = "path-11391", period = 271412.5,
        stops = {
            ["boat-tanaris-powderfuse:b"] = { arrival = 0, departure = 60000 },
            ["boat-tanaris-powderfuse:a"] = { arrival = 133442, departure = 193442 },
        },
    },
}
