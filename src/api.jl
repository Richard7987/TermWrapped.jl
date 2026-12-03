lb_api() = get(ENV, "LISTENBRAINZ_API", "https://api.listenbrainz.org/1")
const FALLBACK_MS = 210_000

struct Listen
    ts::Int
    artist::String
    track::String
    album::String
    recording_mbid::String
    artist_mbids::Vector{String}
    duration_ms::Int
    release_mbid::String
end
Listen(ts, artist, track, album, rec, amb, ms) = Listen(ts, artist, track, album, rec, amb, ms, "")

struct ArtistMeta
    mbid::String
    name::String
    area::String
    wikidata::String
end
ArtistMeta(mbid, name, area) = ArtistMeta(mbid, name, area, "")

const CACHE_VERSION = 2

struct RecordingMeta
    year::Int
    length_ms::Int
    artists::Vector{ArtistMeta}
    genres::Vector{Pair{String,Int}}
end

cache_dir() = joinpath(get(ENV, "XDG_CACHE_HOME", joinpath(homedir(), ".cache")), "termwrapped")

str(x) = x === nothing ? "" : string(x)
getpath(obj, keys...) = foldl((o, k) -> o isa AbstractDict && haskey(o, k) ? o[k] : nothing, keys; init = obj)

function lb_get(url; tries = 5)
    for attempt in 1:tries
        r = HTTP.get(url; status_exception = false, readtimeout = 60, retry = false)
        if r.status == 429 || r.status >= 500
            wait_s = something(tryparse(Int, HTTP.header(r, "X-RateLimit-Reset-In", "")), 2attempt)
            sleep(max(wait_s, 1))
            continue
        end
        r.status == 404 && error(L("ListenBrainz no encontró ese usuario", "ListenBrainz could not find that user"))
        r.status == 200 || error(L("ListenBrainz respondió ", "ListenBrainz answered ") * string(r.status))
        remaining = tryparse(Int, HTTP.header(r, "X-RateLimit-Remaining", ""))
        if remaining !== nothing && remaining <= 1
            sleep(something(tryparse(Int, HTTP.header(r, "X-RateLimit-Reset-In", "")), 1) + 0.2)
        end
        return JSON.parse(String(r.body))
    end
    error(L("ListenBrainz no respondió después de $tries intentos", "ListenBrainz did not answer after $tries tries"))
end

function parse_listen(l)
    tm = l["track_metadata"]
    info = something(getpath(tm, "additional_info"), Dict())
    map = something(getpath(tm, "mbid_mapping"), Dict())
    rec = str(something(getpath(map, "recording_mbid"), getpath(info, "recording_mbid"), ""))
    mbids = something(getpath(map, "artist_mbids"), getpath(info, "artist_mbids"), String[])
    dur = something(getpath(info, "duration_ms"), 0)
    if dur == 0
        secs = getpath(info, "duration")
        dur = secs isa Number ? round(Int, 1000secs) : 0
    end
    rel = str(something(getpath(map, "caa_release_mbid"), getpath(map, "release_mbid"), getpath(info, "release_mbid"), ""))
    Listen(Int(l["listened_at"]), str(tm["artist_name"]), str(tm["track_name"]),
           str(something(getpath(tm, "release_name"), "")), rec, String.(collect(mbids)),
           dur isa Number ? Int(dur) : 0, rel)
end

function fetch_listens(user, min_ts, max_ts; progress = (n) -> nothing)
    listens = Listen[]
    cursor = max_ts
    while true
        url = "$(lb_api())/user/$(HTTP.escapeuri(user))/listens?count=1000&max_ts=$cursor"
        page = lb_get(url)["payload"]["listens"]
        isempty(page) && break
        for l in page
            ts = Int(l["listened_at"])
            ts < min_ts && return listens
            push!(listens, parse_listen(l))
        end
        progress(length(listens))
        next = Int(page[end]["listened_at"])
        next >= cursor && break
        cursor = next
    end
    listens
end

has_listens_before(user, ts) =
    !isempty(lb_get("$(lb_api())/user/$(HTTP.escapeuri(user))/listens?count=1&max_ts=$ts")["payload"]["listens"])

wikidata_id(url) = (m = match(r"(Q\d+)$", str(url))) === nothing ? "" : m.captures[1]

function parse_recording_meta(m)
    year = something(getpath(m, "release", "year"), 0)
    if year == 0
        date = str(getpath(m, "recording", "first_release_date"))
        year = something(tryparse(Int, first(date, 4)), 0)
    end
    len = something(getpath(m, "recording", "length"), 0)
    artists = ArtistMeta[ArtistMeta(str(a["artist_mbid"]), str(a["name"]), str(get(a, "area", "")), wikidata_id(getpath(a, "rels", "wikidata")))
                         for a in something(getpath(m, "artist", "artists"), [])]
    genres = Dict{String,Int}()
    for kind in ("recording", "release_group", "artist"), t in something(getpath(m, "tag", kind), [])
        haskey(t, "genre_mbid") || continue
        genres[str(t["tag"])] = get(genres, str(t["tag"]), 0) + Int(t["count"])
    end
    RecordingMeta(Int(year), len isa Number ? Int(len) : 0, artists,
                  sort!(collect(genres); by = p -> (-p.second, p.first)))
end

function fetch_metadata!(cache::Dict{String,RecordingMeta}, mbids; progress = (done, total) -> nothing)
    todo = unique(filter(m -> !isempty(m) && !haskey(cache, m), mbids))
    for (i, chunk) in enumerate(Iterators.partition(todo, 40))
        url = "$(lb_api())/metadata/recording/?recording_mbids=$(join(chunk, ','))&inc=artist%20tag%20release"
        resp = lb_get(url)
        for mbid in chunk
            m = get(resp, mbid, nothing)
            cache[mbid] = m === nothing ? RecordingMeta(0, 0, ArtistMeta[], Pair{String,Int}[]) :
                          parse_recording_meta(m)
        end
        progress(min(i * 40, length(todo)), length(todo))
    end
    cache
end

# --- caché en disco ---------------------------------------------------------

listen_dict(l::Listen) = Dict("ts" => l.ts, "artist" => l.artist, "track" => l.track, "album" => l.album,
                              "rec" => l.recording_mbid, "amb" => l.artist_mbids, "ms" => l.duration_ms,
                              "rel" => l.release_mbid)
listen_from(d) = Listen(d["ts"], d["artist"], d["track"], d["album"], d["rec"], String.(collect(d["amb"])), d["ms"],
                         String(get(d, "rel", "")))

meta_dict(m::RecordingMeta) = Dict("y" => m.year, "len" => m.length_ms,
                                   "a" => [[a.mbid, a.name, a.area, a.wikidata] for a in m.artists],
                                   "g" => [[g.first, g.second] for g in m.genres])
meta_from(d) = RecordingMeta(d["y"], d["len"], [ArtistMeta(a[1], a[2], a[3], length(a) >= 4 ? a[4] : "") for a in d["a"]],
                             [String(g[1]) => Int(g[2]) for g in d["g"]])

function write_json(path, obj)
    mkpath(dirname(path))
    tmp = path * ".tmp"
    open(io -> JSON.json(io, obj), tmp, "w")
    mv(tmp, path; force = true)
end

function load_listens_cache(path)
    isfile(path) || return nothing
    d = JSON.parse(read(path, String))
    get(d, "version", 1) < CACHE_VERSION && return nothing
    (fetched_at = Int(d["fetched_at"]), listens = [listen_from(x) for x in d["listens"]])
end

function load_meta_cache(path)
    isfile(path) || return Dict{String,RecordingMeta}()
    d = JSON.parse(read(path, String))
    get(d, "version", 1) < CACHE_VERSION && return Dict{String,RecordingMeta}()
    Dict{String,RecordingMeta}(String(k) => meta_from(v) for (k, v) in d["recordings"])
end

"""
    load_year(user, year; tz=0, refresh=false, metadata=true, log=println)

Descarga (o lee de la caché) las escuchas de `user` en `year` y los metadatos
de cada grabación. Un año ya cerrado se guarda y no se vuelve a pedir.
"""
function load_year(user, year; tz = 0, refresh = false, metadata = true, log = (msg) -> nothing)
    dir = cache_dir()
    lpath = joinpath(dir, "$(user)-$(year).json")
    mpath = joinpath(dir, "metadata.json")
    t0 = round(Int, datetime2unix(DateTime(year, 1, 1))) - 3600tz
    t1 = round(Int, datetime2unix(DateTime(year + 1, 1, 1))) - 3600tz
    now_ts = round(Int, time())

    cached = refresh ? nothing : load_listens_cache(lpath)
    listens = if cached !== nothing && (cached.fetched_at >= t1 || now_ts - cached.fetched_at < 3600)
        log(L("usando caché de ", "using cache of ") * string(length(cached.listens)))
        cached.listens
    else
        log(L("conectando con ", "connecting to ") * lb_api())
        ls = fetch_listens(user, t0, min(t1, now_ts + 60); progress = n -> log(L("leyendo escuchas… ", "reading listens… ") * string(n)))
        write_json(lpath, Dict("version" => CACHE_VERSION, "fetched_at" => now_ts, "listens" => [listen_dict(l) for l in ls]))
        ls
    end

    metadata || return listens, Dict{String,RecordingMeta}()
    meta = load_meta_cache(mpath)
    before = length(meta)
    fetch_metadata!(meta, [l.recording_mbid for l in listens];
                    progress = (d, t) -> log(L("cruzando metadatos con MusicBrainz… ", "matching metadata with MusicBrainz… ") * "$d/$t"))
    length(meta) > before && write_json(mpath, Dict("version" => CACHE_VERSION,
                                                     "recordings" => Dict(k => meta_dict(v) for (k, v) in meta)))
    listens, meta
end
