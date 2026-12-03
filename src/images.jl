const USER_AGENT = "TermWrapped/0.1 (ListenBrainz year-in-review; Julia)"

img_cache_dir() = joinpath(cache_dir(), "img")

cover_url(release_mbid) = "https://coverartarchive.org/release/$release_mbid/front-500"

function http_bytes(url)
    r = HTTP.get(url, ["User-Agent" => USER_AGENT]; status_exception = false, readtimeout = 30,
                 retry = false, redirect = true)
    r.status == 200 ? r.body : nothing
end

"""URL de la foto del artista en Wikimedia Commons (propiedad P18 de Wikidata), o `nothing`."""
function wikidata_photo_url(qid)
    body = http_bytes("https://www.wikidata.org/wiki/Special:EntityData/$qid.json")
    body === nothing && return nothing
    file = getpath(JSON.parse(String(body)), "entities", qid, "claims", "P18")
    file isa AbstractVector && !isempty(file) || return nothing
    name = getpath(file[1], "mainsnak", "datavalue", "value")
    name isa AbstractString || return nothing
    "https://commons.wikimedia.org/wiki/Special:FilePath/$(HTTP.escapeuri(replace(name, ' ' => '_')))?width=500"
end

"""
    cached_image(key, url_fn) -> Union{Vector{UInt8},Nothing}

Bytes de la imagen `key`, de la caché o descargados con la URL que da `url_fn()`.
Si no existe, deja una marca para no volver a pedirla.
"""
function cached_image(key, url_fn)
    dir = img_cache_dir()
    path = joinpath(dir, key)
    isfile(path) && return read(path)
    isfile(path * ".none") && return nothing
    mkpath(dir)
    bytes = try
        url = url_fn()
        url === nothing ? nothing : http_bytes(url)
    catch
        return nothing
    end
    if bytes === nothing || isempty(bytes)
        touch(path * ".none")
        return nothing
    end
    write(path, bytes)
    bytes
end

function to_argb(c)
    a = c isa ColorTypes.TransparentColor ? ColorTypes.alpha(c) : 1.0
    r, g, b = ColorTypes.red(c), ColorTypes.green(c), ColorTypes.blue(c)
    q(x) = round(UInt32, clamp(Float64(x) * Float64(a), 0, 1) * 255)
    (round(UInt32, Float64(a) * 255) << 24) | (q(r) << 16) | (q(g) << 8) | q(b)
end

"""Convierte JPEG o PNG en una superficie de Cairo."""
function decode_image(bytes)
    img = if length(bytes) > 3 && bytes[1] == 0xff && bytes[2] == 0xd8
        JpegTurbo.jpeg_decode(bytes)
    elseif length(bytes) > 8 && bytes[1:4] == UInt8[0x89, 0x50, 0x4e, 0x47]
        PNGFiles.load(IOBuffer(bytes))
    else
        return nothing
    end
    C.CairoImageSurface(map(to_argb, img), C.FORMAT_ARGB32)
end

function safe_decode(bytes)
    bytes === nothing && return nothing
    try
        decode_image(bytes)
    catch
        nothing
    end
end

"""
    load_images(w; log) -> Dict{String,Any}

Portadas y fotos que usan las imágenes: `"artist:Nombre"`, `"track:título|artista"`,
`"album:título|artista"`. La foto de un artista viene de Wikidata; si no tiene,
se usa la portada de su disco más escuchado.
"""
function load_images(w::Wrapped; log = msg -> nothing)
    imgs = Dict{String,Any}()
    cover(rel) = isempty(rel) ? nothing : safe_decode(cached_image("caa-$rel", () -> cover_url(rel)))
    jobs = Pair{String,Function}[]
    function artist_img(name)
        qid = get(w.artist_wikidata, name, "")
        photo = isempty(qid) ? nothing : safe_decode(cached_image("wd-$qid", () -> wikidata_photo_url(qid)))
        something(photo, cover(get(w.artist_release, name, "")), Some(nothing))
    end
    for (name, _) in first(w.top_artists, 5)
        push!(jobs, "artist:$name" => () -> artist_img(name))
    end
    for t in first(w.top_tracks, 5)
        push!(jobs, "track:$(t[1])|$(t[2])" => () -> something(cover(get(w.track_release, (t[1], t[2]), "")),
                                                              artist_img(t[2]), Some(nothing)))
    end
    for a in first(w.top_albums, 5)
        push!(jobs, "album:$(a[1])|$(a[2])" => () -> cover(get(w.album_release, (a[1], a[2]), "")))
    end
    for (i, (key, job)) in enumerate(jobs)
        log(L("descargando portadas y fotos… ", "downloading covers and photos… ") * "$i/$(length(jobs))")
        imgs[key] = job()
    end
    imgs
end
