using HTTP, Sockets

"""Servidor local que imita las rutas de ListenBrainz que usa el programa."""
function servidor_falso(; n = 2500, year = 2026)
    t0 = round(Int, datetime2unix(DateTime(year, 2, 1)))
    listens = [Dict("listened_at" => t0 + 3600i,
                    "track_metadata" => Dict("artist_name" => "Artista $(i % 7)", "track_name" => "Canción $(i % 23)",
                                             "release_name" => "Disco $(i % 5)",
                                             "additional_info" => Dict("duration_ms" => 200_000),
                                             "mbid_mapping" => Dict("recording_mbid" => "rec-$(i % 23)",
                                                                    "artist_mbids" => ["art-$(i % 7)"])))
               for i in n:-1:1]
    hits = Dict("listens" => 0, "metadata" => 0, "429" => 0)
    router = HTTP.Router()
    HTTP.register!(router, "GET", "/1/user/{user}/listens", req -> begin
        user = HTTP.getparams(req)["user"]
        user == "nadie" && return HTTP.Response(404, "{}")
        q = HTTP.queryparampairs(HTTP.URI(req.target))
        d = Dict(q)
        if hits["429"] == 0
            hits["429"] += 1
            return HTTP.Response(429, ["X-RateLimit-Reset-In" => "0"], "{}")
        end
        hits["listens"] += 1
        max_ts = parse(Int, d["max_ts"])
        page = first(filter(l -> l["listened_at"] < max_ts, listens), parse(Int, d["count"]))
        HTTP.Response(200, JSON.json(Dict("payload" => Dict("listens" => page))))
    end)
    HTTP.register!(router, "GET", "/1/metadata/recording", req -> begin
        hits["metadata"] += 1
        d = Dict(HTTP.queryparampairs(HTTP.URI(req.target)))
        out = Dict(m => Dict("artist" => Dict("artists" => [Dict("artist_mbid" => "art-1", "name" => "x", "area" => "Mexico")]),
                             "release" => Dict("year" => 2001),
                             "tag" => Dict("recording" => [Dict("count" => 1, "genre_mbid" => "g", "tag" => "rock")]))
                   for m in split(d["recording_mbids"], ','))
        HTTP.Response(200, JSON.json(out))
    end)
    port, sock = Sockets.listenany(Sockets.localhost, 18_000)
    server = HTTP.serve!(router, "127.0.0.1", Int(port); server = sock, verbose = false)
    server, "http://127.0.0.1:$port/1", hits
end

@testset "API simulada" begin
    server, url, hits = servidor_falso()
    cache = mktempdir()
    try
        withenv("LISTENBRAINZ_API" => url, "XDG_CACHE_HOME" => cache) do
            w = build("tester", 2026; tz = 0)
            @test w.listens == 2500
            @test hits["429"] == 1
            @test hits["listens"] >= 3
            @test w.n_artists == 7
            @test w.median_year == 2001
            @test w.genres[1].first == "rock"
            @test w.countries[1][1] == "México"
            @test w.streak[1] > 1
            pages, metas = hits["listens"], hits["metadata"]
            build("tester", 2026; tz = 0)
            @test hits["metadata"] == metas
            @test hits["listens"] == pages + 1
            err = try
                build("nadie", 2026; tz = 0)
                nothing
            catch e
                e
            end
            @test err isa ErrorException && occursin("ListenBrainz", err.msg)
        end
    finally
        close(server)
    end
end
