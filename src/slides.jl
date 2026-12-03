struct Slide
    key::String
    cmd::String
    accent::RGB
    render::Function
end

const MESES_CORTOS = ["ENE", "FEB", "MAR", "ABR", "MAY", "JUN", "JUL", "AGO", "SEP", "OCT", "NOV", "DIC"]
const MESES_CORTOS_EN = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]

meses_cortos() = L(lowercase.(MESES_CORTOS), titlecase.(lowercase.(MESES_CORTOS_EN)))
fecha(d) = L("$(day(d)) $(meses_cortos()[month(d)])", "$(meses_cortos()[month(d)]) $(day(d))")
hora(t) = Dates.format(t, "HH:MM")
plural_dia(d) = endswith(d, "s") ? d : d * "s"

"""Texto gigante si cabe; si no, en medios bloques; si tampoco, en negritas."""
function headline(text, color, cw)
    big_width(text) <= cw && return bigtext(text, color)
    big_width(text; half = true) <= cw && return bigtext(text, color; half = true)
    [bold(text, color)]
end

const TRAILING = r"(\s|\e\[[0-9;]*m)+$"

"""
Barras horizontales con UnicodePlots. `unit` va pegado al número de cada
barra; `extra` es una columna alineada a la derecha de todas.
"""
function ranked_bars(labels, values, accent, cw; highlight = 1, unit = "", extra = nothing)
    extra_w = extra === nothing ? 0 : maximum(vwidth, extra; init = 0) + 2
    labels = [truncate(l, min(28, cw ÷ 3)) for l in labels]
    lw = maximum(textwidth, labels; init = 0)
    width = max(8, cw - lw - 12 - extra_w)
    colors = [i == highlight ? accent : MUTED for i in eachindex(values)]
    p = barplot(labels, values; color = colors, border = :none, width, symbols = ['█'])
    lines = [replace(l, TRAILING => "") * (USE_COLOR[] ? "\e[0m" : "") for l in plot_lines(p)]
    length(lines) == length(values) || return lines
    lines = [l * (values[i] == 0 ? "" : dim(unit)) for (i, l) in enumerate(lines)]
    if extra !== nothing
        col = maximum(vwidth, lines)
        lines = [rpad_v(l, col) * "  " * extra[i] for (i, l) in enumerate(lines)]
    end
    lines
end

"""Salida estilo `uniq -c`: el conteo alineado a la derecha y luego el nombre."""
function uniq_lines(rows, accent, cw)
    nw = maximum(r -> length(fmt(r[2])), rows; init = 1)
    [(i == 1 ? bold(lpad(fmt(n), nw), accent) : dim(lpad(fmt(n), nw))) * "  " *
     (i == 1 ? bold(truncate(name, cw - nw - 2)) : truncate(name, cw - nw - 2))
     for (i, (name, n)) in enumerate(rows)]
end

function slide_boot(w::Wrapped, cw)
    a = SLIDES[1].accent
    rows = [(L("escuchas", "listens"), fmt(w.listens)), (L("artistas", "artists"), fmt(w.n_artists)),
            (L("canciones", "tracks"), fmt(w.n_tracks))]
    w.first_listen[2] == "" || push!(rows, (L("desde", "from"), fecha(Date(w.first_listen[1]))))
    push!(rows, (L("hasta", "to"), fecha(w.until)))
    vw = maximum(r -> length(r[2]), rows)
    lines = [dim(rpad(k, 11)) * lpad(v, vw) for (k, v) in rows]
    push!(lines, "")
    append!(lines, headline(string(w.year), a, cw))
    push!(lines, "", L("wrapped de ", "wrapped for ") * bold(w.user, a), dim(L("→ para seguir", "→ to continue")))
end

function slide_minutes(w::Wrapped, cw)
    a = SLIDES[2].accent
    hours = w.minutes / 60
    lines = headline(fmt(w.minutes), a, cw)
    push!(lines, bold(L("minutos.", "minutes.")), "", L("$(fmt(round(Int, hours))) horas.", "$(fmt(round(Int, hours))) hours."),
          L("$(round(hours / 24; digits = 1)) días sin pausa.", "$(round(hours / 24; digits = 1)) days nonstop."))
    measured = round(Int, 100w.measured_share)
    measured < 100 && push!(lines, dim(L("duración real en el $measured% de las escuchas; el resto cuenta 3.5 min",
                                         "real length for $measured% of listens; the rest count as 3.5 min")))
    t, track, artist = w.first_listen
    if !isempty(track)
        push!(lines, "", dim("\$ head -1"), bold("$(fecha(Date(t))), $(hora(t))", a),
              truncate("$track — $artist", cw), dim(L("tu primera canción del año", "your first song of the year")))
    end
    lines
end

function slide_top(w::Wrapped, cw, i; items, total, noun)
    isempty(items) && return [dim("—")]
    a = SLIDES[i].accent
    n1 = items[1][2]
    lines = uniq_lines(first(items, 5), a, cw)
    push!(lines, "", bold(fmt(n1), a) * L(" escuchas, ", " listens, ") * bold("$(pct(n1, w.listens))%") * L(" de tu año.", " of your year."),
          dim(L("$(fmt(total)) $noun en total.", "$(fmt(total)) $noun in total.")))
end

slide_artists(w, cw) = slide_top(w, cw, 3; items = [(n, v) for (n, v) in w.top_artists], total = w.n_artists,
                                 noun = L("artistas", "artists"))
slide_tracks(w, cw) = slide_top(w, cw, 4; items = [("$(t[1]) — $(t[2])", t[3]) for t in w.top_tracks],
                                total = w.n_tracks, noun = L("canciones", "tracks"))
slide_albums(w, cw) = slide_top(w, cw, 5; items = [("$(x[1]) — $(x[2])", x[3]) for x in w.top_albums],
                                total = w.n_albums, noun = L("álbumes", "albums"))

function slide_genres(w::Wrapped, cw)
    isempty(w.genres) && return [dim(L("MusicBrainz no tiene géneros para tus canciones.", "MusicBrainz has no genres for your tracks."))]
    a = SLIDES[6].accent
    g1, n1 = w.genres[1]
    lines = headline(uppercase(g1), a, cw)
    push!(lines, bold("$(pct(n1, w.genre_listens))%") * L(" de lo que tiene género.", " of everything with a genre."), "")
    top6 = first(w.genres, 6)
    append!(lines, ranked_bars(first.(top6), [pct(n, w.genre_listens) for n in last.(top6)], a, cw; unit = "%"))
    push!(lines, "", dim(L("$(pct(w.genre_listens, w.listens))% de tus escuchas tiene género en MusicBrainz.",
                           "$(pct(w.genre_listens, w.listens))% of your listens have a genre in MusicBrainz.")))
end

function slide_age(w::Wrapped, cw)
    w.median_year == 0 && return [dim(L("No encontré años de lanzamiento para tus canciones.", "No release years found for your tracks."))]
    a = SLIDES[7].accent
    lines = headline(string(musical_age(w)), a, cw)
    push!(lines, L("Escuchas como alguien que tenía 17 en ", "You listen like someone who was 17 in ") *
                 bold(string(w.median_year), a) * ".", "")
    decs = filter(p -> pct(p.second, w.dated_listens) > 0, w.decades)
    vals = [pct(n, w.dated_listens) for n in last.(decs)]
    append!(lines, ranked_bars(["$(d)s" for d in first.(decs)], vals, a, cw; highlight = argmax(vals), unit = "%"))
    y, n = w.top_year
    push!(lines, "", dim(L("año más escuchado: ", "most played year: ")) * bold(string(y)) * dim(L(" ($(fmt(n)) escuchas)", " ($(fmt(n)) listens)")))
end

const SHADES = ['·', '░', '▒', '▓', '█']

function clock_levels(w::Wrapped)
    nz = sort!(filter(>(0), vec(w.clock)))
    cuts = isempty(nz) ? [0, 0, 0] : [nz[clamp(round(Int, q * length(nz)), 1, length(nz))] for q in (0.5, 0.8, 0.95)]
    v -> v == 0 ? 0 : 1 + count(c -> v > c, cuts)
end

function clock_grid(w::Wrapped, cw, a)
    cell = cw >= 51 ? 2 : 1
    level = clock_levels(w)
    header = "   "
    for hh in 0:4:20
        header *= rpad(string(hh), 4cell)
    end
    lines = [dim(header)]
    for (d, name) in enumerate(L(["L", "M", "X", "J", "V", "S", "D"], ["M", "T", "W", "T", "F", "S", "S"]))
        row = dim(" $name ")
        for hh in 1:24
            l = level(w.clock[d, hh])
            ch = string(SHADES[l+1])^cell
            row *= l == 0 ? paint(ch, MUTED) : paint(ch, a)
        end
        push!(lines, row)
    end
    push!(lines, "", "   " * join((paint(string(c)^cell, a) for c in SHADES[2:end]), " ") * dim(L("  menos → más", "  less → more")))
end

function slide_clock(w::Wrapped, cw)
    a = SLIDES[8].accent
    pk = peak(w)
    lines = headline(lpad(pk.hour, 2, '0') * ":00", a, cw)
    push!(lines, L("los ", "mostly on ") * bold(plural_dia(pk.day), a) * L(", sobre todo.", "."), "")
    append!(lines, clock_grid(w, cw, a))
    push!(lines, "", bold("$(round(Int, 100night_share(w)))%") * L(" entre 22:00 y 05:00.", " between 22:00 and 05:00."))
end

function slide_months(w::Wrapped, cw)
    a = SLIDES[9].accent
    rec = record_month(w)
    act = active_months(w)
    extra = [dim(truncate(x, max(8, cw ÷ 3))) for x in w.month_artist[act]]
    lines = ranked_bars(meses_cortos()[act], w.months[act], a, cw; highlight = rec.index - first(act) + 1, extra)
    push!(lines, "", bold(rec.name, a) * L(", con $(fmt(rec.listens)) escuchas.", ", with $(fmt(rec.listens)) listens."))
end

function slide_map(w::Wrapped, cw)
    isempty(w.countries) && return [dim(L("MusicBrainz no tiene el país de tus artistas.", "MusicBrainz has no country for your artists."))]
    a = SLIDES[10].accent
    total = sum(c[2] for c in w.countries)
    rows = first(w.countries, 8)
    lw = min(maximum(c -> textwidth(c[1]), rows), cw - 20)
    lines = [(i == 1 ? bold(lpad("$(pct(c[2], total))%", 4), a) : dim(lpad("$(pct(c[2], total))%", 4))) * "  " *
             rpad(truncate(c[1], lw), lw) * dim("  $(c[3]) art.") for (i, c) in enumerate(rows)]
    push!(lines, "", bold(L("$(length(w.countries)) países.", "$(length(w.countries)) countries."), a))
    w.home_listens > 0 && push!(lines, dim(L("hecho en $(w.home): ", "made in $(w.home): ")) * bold(fmt(w.home_listens)) *
                                       dim(L(" escuchas de $(w.home_artists) artistas", " listens from $(w.home_artists) artists")))
    lines
end

function slide_dates(w::Wrapped, cw)
    a = SLIDES[11].accent
    n, d1, d2 = w.streak
    lines = [dim(L("racha más larga", "longest streak")), bold(L("$n días seguidos", "$n days in a row"), a),
             "$(fecha(d1)) → $(fecha(d2))", ""]
    t, ar, d, k = w.obsession
    if k > 1
        push!(lines, dim(L("un solo día", "a single day")), bold(L("$(truncate(t, cw - 12)), $k veces", "$(truncate(t, cw - 12)), $k times"), a),
              "$(fecha(d)), $(truncate(ar, cw - 8))", "")
    end
    if !isempty(w.discoveries)
        push!(lines, dim(L("llegaron este año y se quedaron", "arrived this year and stayed")))
        nw = maximum(x -> length(fmt(x[3])), w.discoveries)
        aw = min(maximum(x -> textwidth(x[1]), w.discoveries), cw - nw - 16)
        for (ar, d, k) in w.discoveries
            push!(lines, dim(lpad(fmt(k), nw)) * "  " * rpad(truncate(ar, aw), aw) * dim(L("  desde ", "  since ") * fecha(d)))
        end
    end
    lines
end

function slide_whoami(w::Wrapped, cw)
    a = SLIDES[12].accent
    title, detail, badges = personality(w)
    lines = [bold(lowercase(title), a), detail, ""]
    for b in badges
        push!(lines, bold(lowercase(b.title)), dim(b.detail), "")
    end
    lines
end

function slide_neofetch(w::Wrapped, cw)
    a = SLIDES[13].accent
    pk = peak(w)
    head = "$(w.user)@listenbrainz"
    lines = [bold(head, a), dim("─"^min(textwidth(head), cw))]
    info = summary_info(w)
    for (k, v) in info
        push!(lines, bold(rpad(k, 9), a) * truncate(v, cw - 9))
    end
    push!(lines, "")
    half = cw ÷ 2 - 1
    arts = ["$(i) $(x.first)" for (i, x) in enumerate(first(w.top_artists, 5))]
    trks = ["$(i) $(t[1])" for (i, t) in enumerate(first(w.top_tracks, 5))]
    push!(lines, rpad_v(bold(L("artistas", "artists"), a), half) * "  " * bold(L("canciones", "tracks"), a))
    for i in 1:5
        x = i <= length(arts) ? truncate(arts[i], half) : ""
        t = i <= length(trks) ? truncate(trks[i], half) : ""
        push!(lines, rpad_v(x, half) * "  " * t)
    end
    push!(lines, "", dim("listenbrainz.org/user/$(w.user)"))
end

function summary_info(w::Wrapped)
    pk = peak(w)
    [(L("minutos", "minutes"), fmt(w.minutes)), (L("artistas", "artists"), fmt(w.n_artists)),
     ("top", isempty(w.top_artists) ? "—" : w.top_artists[1].first),
     (L("género", "genre"), isempty(w.genres) ? "—" : w.genres[1].first), (L("edad", "age"), string(musical_age(w))),
     (L("pico", "peak"), "$(lpad(pk.hour, 2, '0')):00, $(pk.day)"), (L("racha", "streak"), L("$(w.streak[1]) días", "$(w.streak[1]) days"))]
end

truncate_v(s, n) = vwidth(s) <= n ? s : truncate(replace(s, ANSI_RE => ""), n)

const TSV = "escuchas-{year}.tsv"
cuenta(campo, n) = "cut -f $campo $TSV | sort | uniq -c | sort -rn | head -$n"

const SLIDES = [
    Slide("inicio", "wrapped {user} {year}", GREEN, slide_boot),
    Slide("minutos", "awk '{ms += \$duracion} END {print ms / 60000}' $TSV", CYAN, slide_minutes),
    Slide("artistas", cuenta("artista", 5), PURPLE, slide_artists),
    Slide("canciones", cuenta("cancion", 5), GREEN, slide_tracks),
    Slide("álbumes", cuenta("album", 5), ORANGE, slide_albums),
    Slide("géneros", cuenta("genero", 6), YELLOW, slide_genres),
    Slide("edad", "echo \$(( {year} - {median} + 17 ))", BLUE, slide_age),
    Slide("reloj", cuenta("hora", 1), PURPLE, slide_clock),
    Slide("meses", "cut -f mes $TSV | uniq -c", CYAN, slide_months),
    Slide("países", cuenta("pais", 8), GREEN, slide_map),
    Slide("fechas", "wrapped {user} {year} --fechas", YELLOW, slide_dates),
    Slide("whoami", "whoami", RED, slide_whoami),
    Slide("resumen", "neofetch", CYAN, slide_neofetch),
]

const CMD_EN = ["escuchas-" => "listens-", "-f artista" => "-f artist", "-f cancion" => "-f track", "-f genero" => "-f genre",
                "-f hora" => "-f hour", "-f mes" => "-f month", "-f pais" => "-f country", "\$duracion" => "\$duration",
                "--fechas" => "--dates"]

function slide_command(w::Wrapped, s::Slide)
    c = replace(s.cmd, "{user}" => lowercase(w.user), "{year}" => w.year, "{median}" => w.median_year,
                "{tz}" => (w.tz >= 0 ? "+$(w.tz)" : string(w.tz)))
    IDIOMA[] == :en ? replace(c, CMD_EN...) : c
end

"""Parte `s` en renglones de a lo más `n` columnas, cortando en espacios."""
function wrap_words(s, n; indent = "  ")
    lines = String[]
    cur = ""
    for wd in split(replace(s, " | " => " |\0", "head -" => "head\0-", "sort -rn" => "sort\0-rn", "uniq -c" => "uniq\0-c"), ' ')
        wd = replace(wd, '\0' => ' ')
        cand = isempty(cur) ? wd : cur * " " * wd
        if textwidth(cand) > n && !isempty(cur)
            push!(lines, cur)
            cur = indent * wd
        else
            cur = cand
        end
    end
    push!(lines, cur)
    [truncate(l, n) for l in lines]
end

"""Renglones de la diapositiva `i`: el comando y su salida, con ancho `cw`."""
function slide_body(w::Wrapped, i, cw)
    s = SLIDES[i]
    cmd = wrap_words(slide_command(w, s), cw - 2)
    head = [(j == 1 ? dim("\$ ") : "  ") * l for (j, l) in enumerate(cmd)]
    push!(head, "")
    head, [truncate_v(l, cw) for l in s.render(w, cw)]
end

"""
    render_slide(w, i; width, height) -> String

Dibuja la diapositiva `i`: el comando, su salida y un pie con usuario y número.
"""
function render_slide(w::Wrapped, i; width = 80, height = 0)
    cw = width - 4
    head, content = slide_body(w, i, cw)
    body = vcat([""], head, content, [""])
    pad = height > 0 ? max(0, height - length(body) - 1) : 0
    append!(body, fill("", pad))
    left = dim("$(lowercase(w.user)) · $(w.year)")
    right = dim(lpad(i, 2, '0') * "/" * lpad(length(SLIDES), 2, '0'))
    foot = left * " "^max(1, cw - vwidth(left) - vwidth(right)) * right
    vwidth(foot) > cw && (foot = right)
    push!(body, foot)
    join(("  " * rpad_v(l, cw) * "  " for l in body), '\n')
end
