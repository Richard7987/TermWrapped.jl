const MESES = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio",
               "agosto", "septiembre", "octubre", "noviembre", "diciembre"]
const DIAS = ["lunes", "martes", "miércoles", "jueves", "viernes", "sábado", "domingo"]

const PAISES = Dict(
    "United States" => "Estados Unidos", "United Kingdom" => "Reino Unido", "Mexico" => "México",
    "Germany" => "Alemania", "Canada" => "Canadá", "Japan" => "Japón", "France" => "Francia",
    "Spain" => "España", "Sweden" => "Suecia", "Norway" => "Noruega", "Brazil" => "Brasil",
    "Netherlands" => "Países Bajos", "Italy" => "Italia", "Ireland" => "Irlanda",
    "South Korea" => "Corea del Sur", "Belgium" => "Bélgica", "Denmark" => "Dinamarca",
    "Finland" => "Finlandia", "Iceland" => "Islandia", "Switzerland" => "Suiza", "Poland" => "Polonia",
    "Russia" => "Rusia", "Puerto Rico" => "Puerto Rico", "New Zealand" => "Nueva Zelanda",
    "Peru" => "Perú", "Austria" => "Austria", "Turkey" => "Turquía", "Greece" => "Grecia",
    "Ukraine" => "Ucrania", "Czechia" => "Chequia", "Hungary" => "Hungría", "Portugal" => "Portugal",
    "South Africa" => "Sudáfrica", "Jamaica" => "Jamaica", "Cuba" => "Cuba", "Chile" => "Chile",
    "Argentina" => "Argentina", "Colombia" => "Colombia", "Venezuela" => "Venezuela",
    "Uruguay" => "Uruguay", "Australia" => "Australia", "Israel" => "Israel", "China" => "China",
    "Taiwan" => "Taiwán", "India" => "India", "Nigeria" => "Nigeria", "Estonia" => "Estonia",
    "Scotland" => "Escocia", "England" => "Inglaterra", "Wales" => "Gales",
    "Northern Ireland" => "Irlanda del Norte", "Romania" => "Rumania", "Philippines" => "Filipinas",
    "Indonesia" => "Indonesia", "Thailand" => "Tailandia", "Ecuador" => "Ecuador",
    "Guatemala" => "Guatemala", "Dominican Republic" => "República Dominicana",
)
const UK_PARTES = ("England", "Scotland", "Wales", "Northern Ireland")

pais(area) = area in UK_PARTES ? "Reino Unido" : get(PAISES, area, area)

Base.@kwdef struct Wrapped
    user::String
    year::Int
    tz::Int
    until::Date
    listens::Int
    minutes::Int
    measured_share::Float64
    top_artists::Vector{Pair{String,Int}}
    n_artists::Int
    top_tracks::Vector{Tuple{String,String,Int}}
    n_tracks::Int
    top_albums::Vector{Tuple{String,String,Int}}
    n_albums::Int
    genres::Vector{Pair{String,Int}}
    genre_listens::Int
    decades::Vector{Pair{Int,Int}}
    dated_listens::Int
    median_year::Int
    top_year::Pair{Int,Int}
    clock::Matrix{Int}
    months::Vector{Int}
    month_artist::Vector{String}
    countries::Vector{Tuple{String,Int,Int}}
    home::String
    home_listens::Int
    home_artists::Int
    previous::Union{Nothing,Set{String}}
    new_artists::Int
    artist_release::Dict{String,String} = Dict{String,String}()
    artist_wikidata::Dict{String,String} = Dict{String,String}()
    track_release::Dict{Tuple{String,String},String} = Dict{Tuple{String,String},String}()
    album_release::Dict{Tuple{String,String},String} = Dict{Tuple{String,String},String}()
end

top(d::Dict, n) = first(sort!(collect(d); by = p -> (-p.second, p.first)), n)
share(a, b) = b == 0 ? 0.0 : a / b
pct(a, b) = round(Int, 100share(a, b))

localtime(ts, tz) = unix2datetime(ts) + Hour(tz)

function primary_country(meta, l)
    meta === nothing && return ""
    for a in meta.artists
        (isempty(l.artist_mbids) || a.mbid in l.artist_mbids) && !isempty(a.area) && return pais(a.area)
    end
    ""
end

"""
    compute(listens, meta; user, year, tz, home="", previous=nothing)

Calcula todas las cifras del wrapped. `previous` es el conjunto de artistas
del año anterior (o `nothing` si no hay historial).
"""
function compute(listens::Vector{Listen}, meta::Dict{String,RecordingMeta};
                 user, year, tz = 0, home = "", previous = nothing)
    home = pais(String(strip(home)))
    artists = Dict{String,Int}()
    tracks = Dict{Tuple{String,String},Int}()
    albums = Dict{Tuple{String,String},Int}()
    genres = Dict{String,Int}()
    years = Dict{Int,Int}()
    clock = zeros(Int, 7, 24)
    months = zeros(Int, 12)
    month_artists = [Dict{String,Int}() for _ in 1:12]
    country_listens = Dict{String,Int}()
    country_artists = Dict{String,Set{String}}()
    ms = 0
    measured = 0
    genre_listens = 0
    artist_releases = Dict{String,Dict{String,Int}}()
    artist_wikidata = Dict{String,String}()
    track_release = Dict{Tuple{String,String},String}()
    album_release = Dict{Tuple{String,String},String}()

    for l in listens
        m = get(meta, l.recording_mbid, nothing)
        artists[l.artist] = get(artists, l.artist, 0) + 1
        key = (l.track, l.artist)
        tracks[key] = get(tracks, key, 0) + 1
        if !isempty(l.release_mbid)
            get!(track_release, key, l.release_mbid)
            rels = get!(Dict{String,Int}, artist_releases, l.artist)
            rels[l.release_mbid] = get(rels, l.release_mbid, 0) + 1
        end
        if !isempty(l.album)
            akey = (l.album, l.artist)
            albums[akey] = get(albums, akey, 0) + 1
            isempty(l.release_mbid) || get!(album_release, akey, l.release_mbid)
        end

        dur = l.duration_ms > 0 ? l.duration_ms : m !== nothing && m.length_ms > 0 ? m.length_ms : 0
        if dur > 0
            ms += min(dur, 30 * 60_000)
            measured += 1
        else
            ms += FALLBACK_MS
        end

        t = localtime(l.ts, tz)
        clock[dayofweek(t), hour(t)+1] += 1
        months[month(t)] += 1
        month_artists[month(t)][l.artist] = get(month_artists[month(t)], l.artist, 0) + 1

        m === nothing && continue
        if !haskey(artist_wikidata, l.artist)
            for a in m.artists
                if !isempty(a.wikidata) && (isempty(l.artist_mbids) || a.mbid == l.artist_mbids[1])
                    artist_wikidata[l.artist] = a.wikidata
                    break
                end
            end
        end
        if !isempty(m.genres)
            g = m.genres[1].first
            genres[g] = get(genres, g, 0) + 1
            genre_listens += 1
        end
        m.year > 1900 && (years[m.year] = get(years, m.year, 0) + 1)
        c = primary_country(m, l)
        if !isempty(c)
            country_listens[c] = get(country_listens, c, 0) + 1
            push!(get!(Set{String}, country_artists, c), l.artist)
        end
    end

    decades = Dict{Int,Int}()
    for (y, n) in years
        decades[10div(y, 10)] = get(decades, 10div(y, 10), 0) + n
    end
    dated = sum(values(years); init = 0)
    median_year = 0
    if dated > 0
        acc = 0
        for y in sort!(collect(keys(years)))
            acc += years[y]
            if acc >= dated / 2
                median_year = y
                break
            end
        end
    end

    countries = sort!([(c, n, length(country_artists[c])) for (c, n) in country_listens];
                      by = x -> (-x[2], x[1]))
    until = isempty(listens) ? Date(year, 1, 1) : Date(localtime(maximum(l.ts for l in listens), tz))
    new_artists = previous === nothing ? length(artists) : count(a -> a ∉ previous, keys(artists))

    Wrapped(; user, year, tz, until,
            listens = length(listens),
            minutes = round(Int, ms / 60_000),
            measured_share = share(measured, length(listens)),
            top_artists = top(artists, 10), n_artists = length(artists),
            top_tracks = [(k[1], k[2], v) for (k, v) in top(tracks, 10)], n_tracks = length(tracks),
            top_albums = [(k[1], k[2], v) for (k, v) in top(albums, 10)], n_albums = length(albums),
            genres = top(genres, length(genres)), genre_listens,
            decades = sort!(collect(decades)), dated_listens = dated, median_year,
            top_year = isempty(years) ? (0 => 0) : first(top(years, 1)),
            clock, months,
            month_artist = [isempty(d) ? "" : first(top(d, 1)).first for d in month_artists],
            countries, home,
            home_listens = get(country_listens, home, 0),
            home_artists = length(get(country_artists, home, Set{String}())),
            previous, new_artists, artist_wikidata, track_release, album_release,
            artist_release = Dict(a => first(top(r, 1)).first for (a, r) in artist_releases))
end

# --- cifras derivadas -------------------------------------------------------

musical_age(w::Wrapped) = w.median_year == 0 ? 0 : w.year - w.median_year + 17

function peak(w::Wrapped)
    hours = vec(sum(w.clock; dims = 1))
    days = vec(sum(w.clock; dims = 2))
    (hour = argmax(hours) - 1, day = DIAS[argmax(days)])
end

night_share(w::Wrapped) = share(sum(w.clock[:, [23, 24, 1, 2, 3, 4, 5]]), w.listens)
morning_share(w::Wrapped) = share(sum(w.clock[:, 6:9]), w.listens)
top10_share(w::Wrapped) = share(sum(last.(w.top_artists); init = 0), w.listens)

function record_month(w::Wrapped)
    i = argmax(w.months)
    (index = i, name = MESES[i], listens = w.months[i])
end

share_before(w::Wrapped, y) = share(sum((n for (d, n) in w.decades if d < y); init = 0), w.dated_listens)
share_recent(w::Wrapped) = share(sum((n for (d, n) in w.decades if d >= 10div(w.year - 1, 10)); init = 0), w.dated_listens)

struct Badge
    title::String
    detail::String
end

"""
    personality(w) -> (title, detail, badges)

Reglas fijas y visibles: cada etiqueta dice qué número la activó.
"""
function personality(w::Wrapped)
    s1 = isempty(w.top_artists) ? 0.0 : share(w.top_artists[1].second, w.listens)
    ratio = share(w.n_artists, w.listens)
    title, detail = if s1 >= 0.15
        "FAN DE HUESO", "$(w.top_artists[1].first) se llevó el $(round(Int, 100s1))% de tu año"
    elseif ratio >= 0.12
        "EXPLORADOR/A", "$(fmt(w.n_artists)) artistas distintos: uno nuevo cada $(round(1 / ratio; digits = 1)) escuchas"
    elseif top10_share(w) >= 0.5
        "FIEL", "tu top 10 se llevó el $(round(Int, 100top10_share(w)))% de tus escuchas"
    else
        "EQUILIBRADO/A", "$(fmt(w.n_artists)) artistas, ninguno domina tu año"
    end

    badges = Badge[]
    if !isempty(w.top_tracks) && w.top_tracks[1][3] >= 20
        push!(badges, Badge("EN BUCLE", "\"$(w.top_tracks[1][1])\" sonó $(w.top_tracks[1][3]) veces"))
    end
    old = share_before(w, 1990)
    old >= 0.05 && push!(badges, Badge("ARQUEÓLOGO/A", "$(round(Int, 100old))% de lo que escuchaste salió antes de 1990"))
    night_share(w) >= 0.2 && push!(badges, Badge("NOCTÁMBULO/A", "$(round(Int, 100night_share(w)))% de tus escuchas entre 22:00 y 05:00"))
    morning_share(w) >= 0.15 && push!(badges, Badge("MADRUGADOR/A", "$(round(Int, 100morning_share(w)))% de tus escuchas entre 05:00 y 09:00"))
    share_recent(w) >= 0.5 && push!(badges, Badge("AL DÍA", "$(round(Int, 100share_recent(w)))% de tu música es de esta década"))
    title, detail, badges
end

fmt(n::Integer) = replace(string(n), r"(?<=\d)(?=(\d{3})+$)" => ",")
fmt(x::AbstractFloat) = string(round(x; digits = 1))
