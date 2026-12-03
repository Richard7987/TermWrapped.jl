using Random: MersenneTwister, randexp

const DEMO_ARTISTS = [
    ("Los Atardeceres", "Mexico", 1998, ["rock", "alternative rock"]),
    ("Nébula Norte", "Norway", 2015, ["electronic", "synth-pop"]),
    ("The Paper Kites Club", "United Kingdom", 2012, ["indie rock"]),
    ("Kana Hoshino", "Japan", 2019, ["j-pop", "pop"]),
    ("Orquesta del Valle", "Colombia", 1975, ["cumbia"]),
    ("Brass Avenue", "United States", 1969, ["soul", "funk"]),
    ("Glasriff", "Germany", 1984, ["new wave", "synth-pop"]),
    ("Marea Baja", "Spain", 2021, ["pop", "indie pop"]),
    ("Quiet Satellites", "Canada", 2008, ["post-rock"]),
    ("DJ Cenzontle", "Mexico", 2023, ["electronic", "house"]),
    ("Low Tide Choir", "Australia", 2017, ["indie folk"]),
    ("Static Orchard", "United States", 1993, ["grunge", "rock"]),
]

const DEMO_ALBUMS = ["Horizonte", "Second Light", "Tarde larga", "Paper Planes", "Kaze", "Nocturno", "Ruido blanco"]
const DEMO_TITLES = ["Luz de neón", "Northbound", "Paper Moon", "Hikari", "La pollera", "Slow Burn",
                     "Kalt", "Marea", "Orbit Decay", "Cenzontle", "Driftwood", "Static", "Verano 98",
                     "Glass House", "Hoshi", "Río abajo", "Afterglow", "Monochrome", "Cumbia del sur", "Low Light"]

"""
    demo_data(year; seed=2026) -> (listens, meta)

Escuchas inventadas para probar el programa sin internet.
"""
function demo_data(year; seed = 2026, n = 2400)
    rng = MersenneTwister(seed)
    listens = Listen[]
    meta = Dict{String,RecordingMeta}()
    weights = [1 / i^0.9 for i in eachindex(DEMO_ARTISTS)]
    cum = cumsum(weights) ./ sum(weights)
    t0 = datetime2unix(DateTime(year, 3, 1))
    span = datetime2unix(DateTime(year, 10, 1)) - t0
    for k in 1:n
        ai = searchsortedfirst(cum, rand(rng))
        name, area, debut, genres = DEMO_ARTISTS[ai]
        song = 1 + floor(Int, randexp(rng) * 2.5)
        rec = "demo-$ai-$song"
        hour_bias = rand(rng) < 0.7 ? 17 + rand(rng, 0:5) : rand(rng, 0:23)
        start = ai > 8 ? 30 * (ai - 8) : 0
day = start + floor(Int, rand(rng) * (span / 86400 - start))
        ts = round(Int, t0 + 86400day + 3600(hour_bias + 6) + rand(rng, 0:3599))
        album = DEMO_ALBUMS[(2ai + song % 3) % length(DEMO_ALBUMS) + 1]
        push!(listens, Listen(ts, name, DEMO_TITLES[(3ai + song) % length(DEMO_TITLES) + 1], album, rec, ["demo-artist-$ai"],
                              rand(rng) < 0.85 ? 150_000 + rand(rng, 0:120_000) : 0))
        get!(meta, rec) do
            RecordingMeta(debut + song % 6, 200_000, [ArtistMeta("demo-artist-$ai", name, area)],
                          [g => length(genres) - j + 1 for (j, g) in enumerate(genres)])
        end
    end
    sort!(listens; by = l -> -l.ts), meta
end
