local ns = ...
local decode = ns.NauticWire.Decode

-- NauticusClassicResurrected 1.5.5 KWN4 packets, exactly as carried by
-- NauticSync or, after the NST1 tag, the realm-wide chat channel.
local direct = "KWN4 4 C:^a7:0 xb5rM"
local sighting = assert(decode(direct))[12]
assert(sighting.elapsed == 100000 and sighting.swaps == 0 and sighting.boots == 0)
assert(not decode(direct, true), "different alphabet bases cannot share a checksum")
local binary = "KWN4 4 1,4:=\0028,5:ne3:0,B:H'2::1,C:\011j4:0 Q\002ydD"
local printable = "KWN4 4 1,4:wiF,5:6[5:0,B:&k4::1,C:/'7:0 vw#vl"
for _, reports in ipairs({ assert(decode(binary)), assert(decode(printable, true)) }) do
    assert(not reports[1], "a request is not a sighting")
    assert(reports[4].elapsed == 120000 and reports[4].swaps == 1 and reports[4].boots == 0)
    assert(reports[5].elapsed == 45678 and reports[5].swaps == 0)
    assert(reports[11].elapsed == 35000 and reports[11].swaps == 1 and reports[11].boots == 1)
    assert(reports[12].elapsed == 60000)
end
assert(decode("KWN4 4 D:0:0 \0200>4C")[13].elapsed == 0)
local limit = assert(decode("KWN4 4 4:waFt56:wP1:wP1 BQjYK", true))[4]
assert(limit.elapsed == 3.2e10 and limit.swaps == 10000 and limit.boots == 10000)
assert(not decode("KWN4 4 4,C 09L38"), "requests alone have no times")

assert(not decode(nil) and not decode(false) and not decode({}))
local saved = issecretvalue
issecretvalue = function(value) return value == direct end
assert(not decode(direct), "restricted message")
issecretvalue = saved
assert(not decode("KWN4 3 C:^a7:0 xb5rM") and not decode("KWN3 4 C:^a7:0 xb5rM"))
assert(not decode("KWN4 4 C:^a7:0") and not decode(direct .. " extra"))
assert(not decode("KWN4 4 C:^a7:0 xb5rm"), "corrupted checksum")
assert(not decode("KWN4 4 C:^b7:0 xb5rM"), "tampered payload")
assert(not decode(string.rep("a", 254)))
assert(not decode(binary, true))

-- Valid WIDE hashes over invalid lists. Reject the entire packet, including
-- any otherwise valid entries, before presenting it to the timing adapter.
for _, msg in ipairs({
    "KWN4 4 4:xaFt56 4vE<p",             -- elapsed > 32 billion milliseconds
    "KWN4 4 4:Xn1:xP1 a\\W0m",           -- too many swaps
    "KWN4 4 4:Xn1:0:xP1 B4e)8",          -- too many boots
    "KWN4 4 4:1s eKieh",                 -- reserved byte
    "KWN4 4 4:\001:0 )H+eN",             -- valid in binary only
    "KWN4 4 4:XB,4:YB y995a",            -- duplicate id
    "KWN4 4 4:2:0,,C:4 q>BB6",           -- empty entry
    "KWN4 4 4:1: #dPjQ",                 -- truncated swaps
    "KWN4 4 4:2:1: zHBaI",               -- truncated boots
    "KWN4 4 4:2::1:2 Gf;W5",             -- extra field
    "KWN4 4 4:20 ~$lhx",                 -- redundant high digit
    "KWN4 4 0:1:1 /~$\\X",               -- invalid id
    "KWN4 4 F:1:2 H}'4u",                -- unknown transit
}) do
    assert(not decode(msg, true), msg)
end
