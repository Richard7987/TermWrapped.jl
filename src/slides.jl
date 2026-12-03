struct Slide
    key::String
    cmd::String
    accent::RGB
    render::Function
end

const MESES_CORTOS = ["ENE", "FEB", "MAR", "ABR", "MAY", "JUN", "JUL", "AGO", "SEP", "OCT", "NOV", "DIC"]

"""Texto gigante si cabe; si no, en medios bloques; si tampoco, en negritas."""
function headline(text, color, cw)
    shadow = USE_COLOR[] ? SHADOW : nothing
    big_width(text) <= cw && return bigtext(text, color; shadow)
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

function prompt(w::Wrapped)
    parts = split(w.user, r"[^A-Za-z0-9]"; keepempty = false)
    short = lowercase(isempty(parts) ? w.user : parts[1])
    string(bold(short, GREEN),
                            dim("@"), bold("lb", GREEN), dim(":"), bold("~/wrapped", BLUE), "\$ ")
end

function slide_boot(w::Wrapped, cw)
    ok = paint("[", DIM) * bold(" OK ", GREEN) * paint("]", DIM)
    lines = [
        "$ok conectando con api.listenbrainz.org",
        "$ok leyendo $(fmt(w.listens)) escuchas",
        "$ok cruzando metadatos con MusicBrainz",
        "$ok calculando tu año",
        "$ok sin Spotify, sin rastreadores",
        "",
    ]
    if big_width("WRAPPED") <= cw
        append!(lines, bigtext("WRAPPED", GREEN; shadow = MUTED))
    else
        append!(lines, headline("WRAP", GREEN, cw))
        append!(lines, headline("PED", GREEN, cw))
    end
    append!(lines, headline(string(w.year), PURPLE, cw))
    append!(lines, ["", center_v(dim("tu año en música, en tu terminal"), cw),
                    center_v(dim("presiona ") * bold("[ENTER]", YELLOW) * dim(" para continuar"), cw)])
end

function slide_minutes(w::Wrapped, cw)
    hours = w.minutes / 60
    lines = [paint("Este año escuchaste", FG)]
    append!(lines, headline("~" * fmt(w.minutes), CYAN, cw))
    push!(lines, bold("minutos de música", CYAN), "")
    push!(lines, dim("≈ ") * bold("$(fmt(round(Int, hours))) horas") * dim(" · ") * bold("$(round(hours / 24; digits = 1)) días seguidos"))
    push!(lines, dim("≈ $(round(w.minutes / 120; digits = 1)) películas de dos horas"))
    push!(lines, "")
    box = cw - 2
    push!(lines, paint("┌" * "─"^box * "┐", DIM))
    push!(lines, paint("│", DIM) * rpad_v("  " * dim("escuchas") * "    " * bold(fmt(w.listens)), box) * paint("│", DIM))
    push!(lines, paint("└" * "─"^box * "┘", DIM), "")
    measured = round(Int, 100w.measured_share)
    push!(lines, dim(measured == 100 ? "# con la duración real de cada canción" :
                     "# duración real en el $measured% de las escuchas; el resto cuenta ~3.5 min"))
end

function slide_top(w::Wrapped, cw; what, items, total_distinct, accent, noun, adj = "distintos")
    isempty(items) && return [dim("sin datos de $noun")]
    name, count = items[1]
    lines = [dim("Tu $what #1"), bold(name, accent), "",
             bold(string(count)) * dim(" escuchas · ") * bold("$(pct(count, w.listens))%") * dim(" de tu año"), ""]
    top5 = first(items, 5)
    append!(lines, ranked_bars(["$i $(it[1])" for (i, it) in enumerate(top5)], last.(top5), accent, cw))
    push!(lines, "", dim("# ") * bold(fmt(total_distinct)) * dim(" $noun $adj este año"))
end

slide_artists(w, cw) = slide_top(w, cw; what = "artista", items = w.top_artists,
                                 total_distinct = w.n_artists, accent = PURPLE, noun = "artistas")
slide_tracks(w, cw) = slide_top(w, cw; what = "canción", accent = GREEN, noun = "canciones", adj = "distintas",
                                items = ["$(t[1]) — $(t[2])" => t[3] for t in w.top_tracks],
                                total_distinct = w.n_tracks)
slide_albums(w, cw) = slide_top(w, cw; what = "álbum", accent = ORANGE, noun = "álbumes",
                                items = ["$(a[1]) — $(a[2])" => a[3] for a in w.top_albums],
                                total_distinct = w.n_albums)

function slide_genres(w::Wrapped, cw)
    isempty(w.genres) && return [dim("Tus canciones no tienen géneros en MusicBrainz todavía.")]
    g1, n1 = w.genres[1]
    lines = [dim("Tu género #1")]
    append!(lines, headline(uppercase(g1), YELLOW, cw))
    push!(lines, "", bold("$(pct(n1, w.genre_listens))%") * dim(" de lo que escuchas con etiqueta de género"), "")
    top6 = first(w.genres, 6)
    append!(lines, ranked_bars(first.(top6), [round(Int, 100share(n, w.genre_listens)) for n in last.(top6)], YELLOW, cw;
                               unit = "%"))
    push!(lines, "", dim("# géneros: etiquetas de MusicBrainz · $(pct(w.genre_listens, w.listens))% de tus escuchas tiene una"))
end

function slide_age(w::Wrapped, cw)
    w.median_year == 0 && return [dim("No encontré años de lanzamiento para tus canciones.")]
    lines = [paint("Tu edad musical es", FG)]
    for l in headline(string(musical_age(w)), BLUE, cw)
        push!(lines, center_v(l, cw))
    end
    push!(lines, dim("Escuchas como alguien que tenía 17 en ") * bold(string(w.median_year), BLUE), "")
    decs = filter(p -> p.second > 0, w.decades)
    best = argmax(last.(decs))
    append!(lines, ranked_bars(["$(d)s" for d in first.(decs)], [round(Int, 100share(n, w.dated_listens)) for n in last.(decs)],
                               BLUE, cw; highlight = best, unit = "%"))
    y, n = w.top_year
    push!(lines, "", dim("# año más escuchado: ") * bold(string(y)) * dim(" ($(fmt(n)) escuchas)"))
end

function clock_grid(w::Wrapped, cw)
    cell = cw >= 51 ? 2 : 1
    scale = [BG_CELL, MUTED, BLUE, PURPLE, RED]
    nz = sort!(filter(>(0), vec(w.clock)))
    cuts = isempty(nz) ? [0, 0, 0] : [nz[clamp(round(Int, q * length(nz)), 1, length(nz))] for q in (0.5, 0.8, 0.95)]
    level(v) = v == 0 ? 0 : 1 + count(c -> v > c, cuts)
    header = "   "
    for hh in 0:4:20
        header *= rpad(string(hh), 4cell)
    end
    lines = [dim(header)]
    for (d, name) in enumerate(["L", "M", "X", "J", "V", "S", "D"])
        row = dim(" $name ")
        for hh in 1:24
            v = w.clock[d, hh]
            row *= v == 0 ? dim(cell == 2 ? "··" : "·") : block(scale[level(v)+1], cell)
        end
        push!(lines, row)
    end
    push!(lines, "", "   " * join((block(c, cell) for c in scale[2:end]), " ") * dim("  menos → más"))
end

function slide_clock(w::Wrapped, cw)
    pk = peak(w)
    lines = [dim("Tu hora pico")]
    append!(lines, headline(lpad(pk.hour, 2, '0') * ":00", PURPLE, cw))
    push!(lines, dim("y tu día favorito: ") * bold(pk.day, PURPLE), "")
    append!(lines, clock_grid(w, cw))
    kind = pk.hour < 12 ? "DE MAÑANA" : pk.hour < 19 ? "DE TARDE" : "DE NOCHE"
    push!(lines, "", dim("> tipo: ") * bold(kind, PURPLE),
          dim("> ") * bold("$(round(Int, 100night_share(w)))%") * dim(" de tus escuchas: 22:00–05:00"))
end

function slide_months(w::Wrapped, cw)
    lines = [paint("Tu año, mes a mes", FG), ""]
    rec = record_month(w)
    extra = [dim(truncate(a, max(8, cw ÷ 3))) for a in w.month_artist]
    append!(lines, ranked_bars(MESES_CORTOS, w.months, CYAN, cw; highlight = rec.index, extra))
    push!(lines, "", dim("> mes más intenso: ") * bold(rec.name, CYAN) * dim(" ($(fmt(rec.listens)) escuchas)"))
end

function slide_map(w::Wrapped, cw)
    isempty(w.countries) && return [dim("MusicBrainz no tiene el país de tus artistas.")]
    lines = [paint("Tu música viajó desde", FG), bold("$(length(w.countries)) ", GREEN) * bold("países"), ""]
    total = sum(c[2] for c in w.countries)
    top10 = first(w.countries, 10)
    append!(lines, ranked_bars([c[1] for c in top10], [round(Int, 100share(c[2], total)) for c in top10], GREEN, cw;
                               unit = "%", extra = [dim("$(c[3]) art.") for c in top10]))
    c1 = w.countries[1]
    push!(lines, "", dim("# país #1: ") * bold(c1[1], GREEN) * dim(" con $(c1[3]) artistas"))
    w.home_listens > 0 && push!(lines, dim("# hecho en $(w.home): ") * bold("$(fmt(w.home_listens)) escuchas") *
                                       dim(" de $(w.home_artists) artistas"))
    lines
end

function slide_milestones(w::Wrapped, cw)
    rows = [(w.listens, "escuchas", YELLOW), (w.n_artists, "artistas", PURPLE), (w.n_tracks, "canciones", GREEN),
            (w.n_albums, "álbumes", ORANGE), (length(w.countries), "países", CYAN), (length(w.genres), "géneros", BLUE)]
    nw = maximum(r -> length(fmt(r[1])), rows)
    lines = [bold("Hitos del año"), ""]
    for (n, label, c) in rows
        push!(lines, "  " * lpad_v(bold(fmt(n), c), nw) * "   " * paint(label, FG), "")
    end
    if w.previous === nothing
        push!(lines, dim("> sin historial de $(w.year - 1): ") * bold("todo fue nuevo", YELLOW))
    else
        push!(lines, dim("> artistas nuevos respecto a $(w.year - 1): ") * bold(fmt(w.new_artists), YELLOW))
    end
    push!(lines, dim("> tu top 10 de artistas = ") * bold("$(round(Int, 100top10_share(w)))%") * dim(" de tu año"),
          dim("> mes récord: ") * bold(record_month(w).name))
end

function slide_whoami(w::Wrapped, cw)
    title, detail, badges = personality(w)
    lines = [dim("Eres…")]
    append!(lines, headline(title, RED, cw))
    push!(lines, paint(detail, FG), "")
    if !isempty(badges)
        push!(lines, dim("y además:"))
        for b in badges
            push!(lines, paint("✓ ", GREEN) * bold(b.title), "  " * dim(b.detail))
        end
        push!(lines, "")
    end
    push!(lines, dim("# reglas transparentes, no una caja negra (src/stats.jl)"))
end

function slide_neofetch(w::Wrapped, cw)
    c = CYAN
    logo = paint.([
        "┌──────────────────┐",
        "│ ┌──────────────┐ │",
        "│ │   WRAPPED    │ │",
        "│ │     $(w.year)     │ │",
        "│ └──────────────┘ │",
        "│  (◉)───────(◉)   │",
        "│ ╱─────────────╲  │",
        "└──────────────────┘",
    ], Ref(c))
    pk = peak(w)
    head = "$(w.user)@listenbrainz"
    info = [
        bold(head, c),
        paint("─"^textwidth(head), DIM),
        bold("Uptime: ", c) * "$(fmt(w.minutes)) min",
        bold("Packages: ", c) * "$(fmt(w.n_artists)) artistas",
        bold("Shell: ", c) * (isempty(w.top_artists) ? "—" : w.top_artists[1].first),
        bold("DE: ", c) * (isempty(w.genres) ? "—" : w.genres[1].first),
        bold("Kernel: ", c) * "edad musical $(musical_age(w))",
        bold("Peak: ", c) * "$(lpad(pk.hour, 2, '0')):00, $(pk.day)",
        "",
        join(block(p, 3) for p in PALETTE),
    ]
    lines = String[]
    side = cw >= 56
    if side
        for i in 1:max(length(logo), length(info))
            l = i <= length(logo) ? logo[i] : " "^20
            r = i <= length(info) ? info[i] : ""
            push!(lines, l * "  " * truncate_v(r, cw - 22))
        end
    else
        append!(lines, logo, [""], info)
    end
    push!(lines, "")
    half = cw ÷ 2 - 1
    arts = ["$(i) $(a.first)" for (i, a) in enumerate(first(w.top_artists, 5))]
    trks = ["$(i) $(t[1])" for (i, t) in enumerate(first(w.top_tracks, 5))]
    push!(lines, rpad_v(bold("TOP ARTISTAS", PURPLE), half) * "  " * bold("TOP CANCIONES", GREEN))
    for i in 1:5
        a = i <= length(arts) ? truncate(arts[i], half) : ""
        t = i <= length(trks) ? truncate(trks[i], half) : ""
        push!(lines, rpad_v(a, half) * "  " * t)
    end
    push!(lines, "", rpad_v(bold("MINUTOS", c), half) * "  " * bold("GÉNERO", YELLOW),
          rpad_v(bold("~" * fmt(w.minutes)), half) * "  " * bold(isempty(w.genres) ? "—" : w.genres[1].first),
          "", dim("listenbrainz.org/user/$(w.user)"))
end

truncate_v(s, n) = vwidth(s) <= n ? s : truncate(replace(s, ANSI_RE => ""), n)

const SLIDES = [
    Slide("boot", "./wrapped {user} {year}", GREEN, slide_boot),
    Slide("minutos", "wrapped minutes", CYAN, slide_minutes),
    Slide("artistas", "wrapped top --artists -n 5", PURPLE, slide_artists),
    Slide("canciones", "wrapped top --tracks -n 5", GREEN, slide_tracks),
    Slide("álbumes", "wrapped top --albums -n 5", ORANGE, slide_albums),
    Slide("géneros", "wrapped genres --top 6", YELLOW, slide_genres),
    Slide("edad musical", "wrapped age --listening", BLUE, slide_age),
    Slide("reloj", "wrapped clock --tz {tz}", PURPLE, slide_clock),
    Slide("replay", "wrapped replay --monthly", CYAN, slide_months),
    Slide("mapa", "wrapped map --countries", GREEN, slide_map),
    Slide("hitos", "wrapped milestones", YELLOW, slide_milestones),
    Slide("whoami", "whoami --music", RED, slide_whoami),
    Slide("neofetch", "neofetch --wrapped", CYAN, slide_neofetch),
]

"""
    render_slide(w, i; width, height) -> String

Dibuja la diapositiva `i` dentro de la ventana de terminal falsa.
"""
slide_command(w::Wrapped, s::Slide) =
    replace(s.cmd, "{user}" => w.user, "{year}" => w.year, "{tz}" => (w.tz >= 0 ? "+$(w.tz)" : string(w.tz)))
slide_title(w::Wrapped, s::Slide) = "$(lowercase(w.user))@listenbrainz: ~/wrapped/$(w.year) — $(s.key)"
status_text(w::Wrapped) = "datos hasta $(Dates.format(w.until, "dd-mm-yyyy")) · $(w.year)"

"""Renglones de la diapositiva `i` (prompt incluido) con ancho `cw`."""
function slide_body(w::Wrapped, i, cw)
    s = SLIDES[i]
    [truncate_v(prompt(w) * slide_command(w, s), cw), ""], [truncate_v(l, cw) for l in s.render(w, cw)]
end

function render_slide(w::Wrapped, i; width = 80, height = 0)
    s = SLIDES[i]
    n = length(SLIDES)
    a = s.accent
    inner = width - 2
    cw = inner - 4
    body, content = slide_body(w, i, cw)
    fixed = 6 + length(body)
    pad = height > 0 ? max(0, height - fixed - length(content)) : 0
    append!(body, fill("", pad ÷ 2), content, fill("", pad - pad ÷ 2))

    out = String[]
    left = dim("// $(w.user) · wrapped $(w.year)")
    right = dim(lpad(i, 2, '0') * "/" * string(n))
    push!(out, left * " "^max(1, width - vwidth(left) - vwidth(right)) * right)
    title = slide_title(w, s)
    dots = paint("●", RED) * " " * paint("●", YELLOW) * " " * paint("●", GREEN)
    push!(out, paint("╭" * "─"^inner * "╮", a))
    push!(out, paint("│", a) * " " * dots * rpad_v(center_v(dim(truncate(title, inner - 10)), inner - 6), inner - 6) * paint("│", a))
    push!(out, paint("├" * "─"^inner * "┤", a))
    for l in body
        push!(out, paint("│", a) * "  " * rpad_v(l, cw) * "  " * paint("│", a))
    end
    chip = USE_COLOR[] ? "\e[1;48;2;$(a[1]);$(a[2]);$(a[3])m\e[38;2;26;27;38m wrapped \e[0m" : "[wrapped]"
    status_l = " " * chip * " " * paint(s.key, FG)
    status_r = dim(status_text(w) * " ")
    if vwidth(status_l) + vwidth(status_r) + 1 > inner
        status_r = dim("$(w.year) ")
    end
    push!(out, paint("├" * "─"^inner * "┤", a))
    push!(out, paint("│", a) * status_l * " "^max(1, inner - vwidth(status_l) - vwidth(status_r)) * status_r * paint("│", a))
    push!(out, paint("╰" * "─"^inner * "╯", a))
    join(out, '\n')
end
