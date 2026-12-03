using Test
using Dates
using JSON
using TermWrapped
using TermWrapped: Listen, RecordingMeta, ArtistMeta, SLIDES, USE_COLOR, vwidth, fmt, bitmap,
                   parse_listen, parse_recording_meta, parse_args, read_key, musical_age, peak,
                   personality, pais, listen_dict, listen_from, meta_dict, meta_from

const LISTEN_JSON = """
{"listened_at": 1771414109, "track_metadata": {
  "artist_name": "Röyksopp", "track_name": "Some Resolve", "release_name": "Profound Mysteries II",
  "additional_info": {"duration_ms": 402390, "artist_mbids": ["1c70a3fc"]},
  "mbid_mapping": {"recording_mbid": "30d08f4c", "artist_mbids": ["1c70a3fc"]}}}
"""

const META_JSON = """
{"artist": {"artists": [{"area": "Norway", "artist_mbid": "1c70a3fc", "name": "Röyksopp"}]},
 "recording": {"first_release_date": "2022-08-19", "length": 402053},
 "release": {"year": 2022},
 "tag": {"artist": [{"count": 2, "genre_mbid": "x", "tag": "electropop"}],
         "recording": [{"count": 1, "genre_mbid": "y", "tag": "trip hop"}],
         "release_group": [{"count": 4, "genre_mbid": "z", "tag": "electronic"}, {"count": 9, "tag": "english"}]}}
"""

@testset "TermWrapped" begin
    @testset "formato" begin
        @test fmt(1234567) == "1,234,567"
        @test fmt(999) == "999"
        @test size(bitmap("27")) == (7, 11)
        @test pais("Scotland") == "Reino Unido"
        @test pais("Mexico") == "México"
        @test pais("Atlantis") == "Atlantis"
    end

    @testset "JSON de ListenBrainz" begin
        l = parse_listen(JSON.parse(LISTEN_JSON))
        @test l.artist == "Röyksopp"
        @test l.recording_mbid == "30d08f4c"
        @test l.duration_ms == 402390
        @test listen_dict(listen_from(JSON.parse(JSON.json(listen_dict(l))))) == listen_dict(l)

        m = parse_recording_meta(JSON.parse(META_JSON))
        @test m.year == 2022
        @test m.artists[1].area == "Norway"
        @test first.(m.genres) == ["electronic", "electropop", "trip hop"]
        @test "english" ∉ first.(m.genres)
        back = meta_from(JSON.parse(JSON.json(meta_dict(m))))
        @test back.genres == m.genres && back.year == m.year
    end

    @testset "estadísticas" begin
        meta = Dict("r1" => RecordingMeta(2016, 180_000, [ArtistMeta("a", "A", "Mexico")], ["rock" => 3]),
                    "r2" => RecordingMeta(1975, 0, [ArtistMeta("b", "B", "United Kingdom")], ["soul" => 1]))
        wed19 = round(Int, datetime2unix(DateTime(2026, 4, 1, 19, 30)))
        listens = vcat([Listen(wed19 + 6 * 3600 + i, "A", "Uno", "Disco", "r1", ["a"], 0) for i in 1:3],
                       [Listen(wed19 + 6 * 3600 + 86400, "B", "Dos", "", "r2", ["b"], 0)])
        w = compute(listens, meta; user = "x", year = 2026, tz = -6, home = "Mexico")
        @test w.listens == 4
        @test w.top_artists[1] == ("A" => 3)
        @test w.n_albums == 1
        @test w.minutes == round(Int, (3 * 180_000 + 210_000) / 60_000)
        @test w.measured_share == 0.75
        @test w.countries[1] == ("México", 3, 1)
        @test w.home_listens == 3
        @test w.months[4] == 4
        @test peak(w) == (hour = 19, day = "miércoles")
        @test w.median_year == 2016
        @test musical_age(w) == 27
        @test w.new_artists == 2
        w2 = compute(listens, meta; user = "x", year = 2026, tz = -6, previous = Set(["A"]))
        @test w2.new_artists == 1
        title, _, _ = personality(w)
        @test title == "FAN DE HUESO"
    end

    @testset "pantallas" begin
        listens, meta = demo_data(2026)
        w = compute(listens, meta; user = "Ale.lili", year = 2026, tz = -6)
        for color in (true, false), width in (40, 60, 80, 100), i in eachindex(SLIDES)
            USE_COLOR[] = color
            lines = split(render_slide(w, i; width, height = 40), '\n')
            @test all(l -> vwidth(l) == width, lines)
            @test length(lines) >= 40
        end
        USE_COLOR[] = true
    end

    @testset "línea de comandos" begin
        o = parse_args(["Ale.lili", "2025", "--tz", "-6", "--todo"])
        @test o["user"] == "Ale.lili" && o["year"] == 2025 && o["tz"] == -6 && o["todo"]
        @test_throws ErrorException parse_args(["--nada"])
        @test read_key(IOBuffer("\e[C")) == :right
        @test read_key(IOBuffer("\e[D")) == :left
        @test read_key(IOBuffer("q")) == 'q'
        @test read_key(IOBuffer("\e")) == :esc
    end
end

@testset "imágenes PNG" begin
    listens, meta = demo_data(2026)
    w = compute(listens, meta; user = "demo", year = 2026, tz = -6)
    dir = mktempdir()
    pngsize(f) = open(io -> (skip(io, 16); (Int(ntoh(read(io, UInt32))), Int(ntoh(read(io, UInt32))))), f)
    for (formato, tamaño) in TermWrapped.FORMATOS
        files = export_png(w, joinpath(dir, formato); formato, imgs = Dict{String,Any}())
        @test length(files) == 13
        @test all(f -> pngsize(f) == tamaño, files)
    end
    f = render_png(w, 1, joinpath(dir, "x2.png"); escala = 2)
    @test pngsize(f) == (2160, 3840)
    @test_throws ErrorException render_png(w, 1, joinpath(dir, "y.png"); formato = "panorama")
    vids = export_video(w, joinpath(dir, "video"); duracion = 0.2, imgs = Dict{String,Any}())
    @test length(vids) == 14 && all(f -> filesize(f) > 1000, vids)
    @test TermWrapped.initials("Electric Light Orchestra") == "EL"
end

@testset "inglés" begin
    TermWrapped.IDIOMA[] = :en
    try
        w = compute(demo_data(2026)...; user = "demo", year = 2026, tz = -6, home = "México")
        @test w.home == "Mexico" && w.home_listens > 0
        @test peak(w).day in TermWrapped.DIAS_EN
        USE_COLOR[] = false
        txt = join((render_slide(w, i; width = 80) for i in eachindex(SLIDES)), '\n')
        @test occursin("listens-2026.tsv", txt) && occursin("days in a row", txt)
        @test !occursin("escuchas", txt)
        o = parse_args(["demo", "--lang", "en", "--format", "story", "--country", "Mexico"])
        @test o["idioma"] == "en" && o["formato"] == "historia" && o["pais"] == "Mexico"
    finally
        TermWrapped.IDIOMA[] = :es
        USE_COLOR[] = true
    end
end

include("api_falsa.jl")
