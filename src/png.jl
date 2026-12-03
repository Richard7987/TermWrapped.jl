const FORMATOS = Dict("historia" => (1080, 1920), "post" => (1080, 1350), "cuadrado" => (1080, 1080))
const FUENTE = "JetBrainsMono Nerd Font Mono, JetBrains Mono, DejaVu Sans Mono, monospace"
const ARCHIVOS = ["01-inicio", "02-minutos", "03-artistas", "04-canciones", "05-albumes", "06-generos",
                  "07-edad", "08-reloj", "09-meses", "10-paises", "11-fechas", "12-whoami", "13-resumen"]
const FPS = 30
const DURACION = 5.0

const NEGRO = (12, 12, 12)
const GRIS = (122, 122, 118)
const TENUE = (64, 64, 62)
const BARRA = (84, 84, 80)

const X0 = 72.0
const XW = 936.0

# --- dibujo básico -------------------------------------------------------------

rgb!(cr, c::RGB, a = 1.0) = C.set_source_rgba(cr, c[1] / 255, c[2] / 255, c[3] / 255, a)

ease(x) = 1 - (1 - clamp(x, 0, 1))^3
prog(t, t0, d) = ease((t - t0) / d)
appear(t, t0) = clamp((t - t0) / 0.12, 0, 1)

font!(cr, px; bold = false) = C.set_font_face(cr, "$FUENTE $(bold ? "Bold " : "")$(round(px; digits = 2))px")

function layout!(cr, s, px, bold)
    font!(cr, px; bold)
    C.set_text(cr, s)
    C.update_layout(cr)
end

function tsize(cr, s, px; bold = false)
    layout!(cr, s, px, bold)
    w, h = C.get_layout_size(cr)
    Float64(w), Float64(h)
end

function tdraw(cr, x, y, s, color, px; bold = false, alpha = 1.0)
    isempty(s) && return
    layout!(cr, s, px, bold)
    rgb!(cr, color, alpha)
    C.move_to(cr, x, y)
    C.show_layout(cr)
end

"""Recorta `s` con «…» para que mida a lo más `maxw`."""
function fit(cr, s, maxw, px; bold = false)
    tsize(cr, s, px; bold)[1] <= maxw && return s
    chars = collect(s)
    while length(chars) > 1 && tsize(cr, String(chars) * "…", px; bold)[1] > maxw
        pop!(chars)
    end
    rstrip(String(chars)) * "…"
end

"""Tamaño de letra que hace caber `s` en `maxw`, entre `px` y `minpx`."""
function fit_px(cr, s, maxw, px, minpx; bold = false)
    w = tsize(cr, s, px; bold)[1]
    w <= maxw ? px : max(minpx, px * maxw / w)
end

# --- color de cada pantalla ----------------------------------------------------

"""Color dominante y saturado de una imagen, aclarado para leerse sobre negro."""
function tono(surf)
    surf === nothing && return nothing
    bins = zeros(24)
    acc = zeros(24, 3)
    d = surf.data
    step = max(1, length(d) ÷ 40_000)
    for idx in 1:step:length(d)
        px = d[idx]
        r, g, b = ((px >> 16) & 0xff) / 255, ((px >> 8) & 0xff) / 255, (px & 0xff) / 255
        mx, mn = max(r, g, b), min(r, g, b)
        s = mx == 0 ? 0.0 : (mx - mn) / mx
        (s < 0.3 || mx < 0.25) && continue
        h = mx == r ? mod((g - b) / (mx - mn), 6) : mx == g ? (b - r) / (mx - mn) + 2 : (r - g) / (mx - mn) + 4
        k = floor(Int, 4h) % 24 + 1
        wt = s * mx
        bins[k] += wt
        acc[k, 1] += wt * r
        acc[k, 2] += wt * g
        acc[k, 3] += wt * b
    end
    maximum(bins) < 0.01 * length(d) / step && return nothing
    k = argmax(bins)
    c = acc[k, :] ./ bins[k]
    c = clamp.(c .* (0.9 / maximum(c)), 0, 1)
    lum(c) = 0.2126c[1] + 0.7152c[2] + 0.0722c[3]
    while lum(c) < 0.4
        c = c .+ 0.08 .* (1 .- c)
    end
    Tuple(round.(Int, c .* 255))
end

function hue(c)
    r, g, b = c ./ 255
    mx, mn = max(r, g, b), min(r, g, b)
    mx == mn && return 0.0
    60 * (mx == r ? mod((g - b) / (mx - mn), 6) : mx == g ? (b - r) / (mx - mn) + 2 : (r - g) / (mx - mn) + 4)
end
huedist(a, b) = (d = abs(hue(a) - hue(b)); min(d, 360 - d))

img_or_none(imgs, key) = (v = get(imgs, key, nothing); v === nothing ? :none : v)
surf(imgs, key) = get(imgs, key, nothing)

"""
Un color por pantalla. Artistas, canciones y álbumes usan el de su portada o foto
principal; las demás toman colores de las otras imágenes, sin repetir tonos parecidos.
Sin imágenes se usa el color fijo de cada pantalla.
"""
function slide_accents(w::Wrapped, imgs)
    key(k) = k == "artistas" ? (isempty(w.top_artists) ? "" : "artist:$(w.top_artists[1].first)") :
             k == "canciones" ? (isempty(w.top_tracks) ? "" : "track:$(w.top_tracks[1][1])|$(w.top_tracks[1][2])") :
             k == "álbumes" ? (isempty(w.top_albums) ? "" : "album:$(w.top_albums[1][1])|$(w.top_albums[1][2])") : ""
    own = Dict(i => tono(surf(imgs, key(s.key))) for (i, s) in enumerate(SLIDES))
    rest(v) = length(v) < 2 ? similar(v, 0) : v[2:min(5, end)]
    keys_ = vcat(["artist:$(n)" for (n, _) in rest(w.top_artists)],
                 ["album:$(x[1])|$(x[2])" for x in rest(w.top_albums)],
                 ["track:$(x[1])|$(x[2])" for x in rest(w.top_tracks)],
                 isempty(w.top_artists) ? String[] : ["artist:$(w.top_artists[1].first)"])
    pool = RGB[]
    for k in keys_
        c = tono(surf(imgs, k))
        c === nothing && continue
        all(p -> huedist(p, c) > 25, pool) && push!(pool, c)
    end
    j = 0
    map(eachindex(SLIDES)) do i
        own[i] !== nothing && return own[i]
        isempty(pool) && return SLIDES[i].accent
        j += 1
        pool[mod1(j, length(pool))]
    end
end

# --- elementos de la escena ----------------------------------------------------

"""Un bloque de altura `h` que sabe dibujarse en `y` en el instante `t`. Los `flex` reparten el espacio libre."""
struct Item
    h::Float64
    draw::Function
    flex::Bool
end
Item(h, draw) = Item(h, draw, false)

const Seg = Tuple{String,RGB,Bool}

vspace(h) = Item(h, (cr, y, t) -> nothing)
spring() = Item(0, (cr, y, t) -> nothing, true)

"""Renglón de salida: aparece de golpe, como en una terminal."""
function line(cr, segs::Vector{Seg}; px = 34, t0 = 0.0, gap = 0.4)
    Item(px * (1.3 + gap), (cr, y, t) -> begin
        p = appear(t, t0)
        p <= 0 && return
        x = X0
        for (s, c, b) in segs
            tdraw(cr, x, y, s, c, px; bold = b, alpha = p)
            x += tsize(cr, s, px; bold = b)[1]
        end
    end)
end
line(cr, s::AbstractString, color = FG; bold = false, kw...) = line(cr, Seg[(String(s), color, bold)]; kw...)

"""Número enorme que cuenta desde cero; a su lado, opcionalmente, dos renglones."""
function bignum(cr, value::Integer, color; fmtf = fmt, px = 220, t0 = 0.0, dur = 1.2, side = ("", ""))
    final = fmtf(value)
    sidew = isempty(side[1]) ? 0.0 : max(tsize(cr, side[1], 44)[1], tsize(cr, side[2], 32)[1]) + 32
    px = fit_px(cr, final, XW - sidew, px, 60; bold = true)
    fw = tsize(cr, final, px; bold = true)[1]
    Item(px * 1.22, (cr, y, t) -> begin
        p = appear(t, t0)
        p <= 0 && return
        tdraw(cr, X0 - 0.04px, y, fmtf(round(Int, value * prog(t, t0, dur))), color, px; bold = true)
        if !isempty(side[1])
            q = appear(t, t0 + dur)
            tdraw(cr, X0 + fw + 28, y + px * 0.28, side[1], FG, 44; alpha = q)
            tdraw(cr, X0 + fw + 28, y + px * 0.28 + 58, side[2], GRIS, 32; alpha = q)
        end
    end)
end

"""Texto enorme fijo (una hora, un nombre)."""
function bigtext_item(cr, s, color; px = 200, minpx = 60, t0 = 0.0)
    px = fit_px(cr, s, 0.97XW, px, minpx; bold = true)
    s = fit(cr, s, XW, px; bold = true)
    Item(px * 1.22, (cr, y, t) -> tdraw(cr, X0 - 0.04px, y, s, color, px; bold = true, alpha = appear(t, t0)))
end

"""Texto con la fuente de píxeles, alineado a la izquierda; aparece columna por columna."""
function pixels(text, color; p = 40, t0 = 0.0, dur = 0.6)
    bm = bitmap(text)
    rows, cols = size(bm)
    p = min(p, XW / max(cols, 1))
    Item(rows * p + 0.4p, (cr, y, t) -> begin
        g = 0.12p
        for c in 1:cols, r in 1:rows
            bm[r, c] || continue
            appear(t, t0 + dur * (c - 1) / max(cols - 1, 1)) <= 0 && continue
            rgb!(cr, color)
            C.rectangle(cr, X0 + (c - 1) * p, y + (r - 1) * p, p - g, p - g)
            C.fill(cr)
        end
    end)
end
fits_pixels(text, minp) = XW / max(size(bitmap(text), 2), 1) >= minp

function initials(s)
    words = split(replace(s, r"[^\p{L}\p{N} ]" => " "))
    uppercase(join(first.(first(words, 2))))
end

"""Imagen cuadrada recortada al centro; sin imagen, un cuadro con las iniciales."""
function draw_image!(cr, surf, x, y, size; alpha = 1.0, label = "", accent = GRIS)
    C.save(cr)
    C.rectangle(cr, x, y, size, size)
    C.clip(cr)
    if surf === nothing
        rgb!(cr, (30, 30, 28), alpha)
        C.paint(cr)
        lab = initials(label)
        if !isempty(lab)
            px = size * 0.3
            w, h = tsize(cr, lab, px; bold = true)
            tdraw(cr, x + (size - w) / 2, y + (size - h) / 2, lab, accent, px; bold = true, alpha)
        end
    else
        sw, sh = surf.width, surf.height
        m = min(sw, sh)
        C.translate(cr, x, y)
        C.scale(cr, size / m, size / m)
        C.set_source_surface(cr, surf, -(sw - m) / 2, -(sh - m) / 2)
        C.paint_with_alpha(cr, alpha)
    end
    C.restore(cr)
end

function pic(img, size; t0 = 0.0, label = "", accent = GRIS)
    Item(size, (cr, y, t) -> begin
        p = prog(t, t0, 0.35)
        p > 0 && draw_image!(cr, img === :none ? nothing : img, X0, y, size; alpha = p, label, accent)
    end)
end

"""Hasta cuatro portadas en cuadrícula de 2×2."""
function grid4(imgs_, labels; t0 = 0.0, accent = GRIS)
    gap = 36.0
    size = (XW - gap) / 2
    n = length(imgs_)
    rows = cld(n, 2)
    Item(rows * size + (rows - 1) * gap, (cr, y, t) -> begin
        for i in 1:n
            p = prog(t, t0 + 0.12(i - 1), 0.35)
            p <= 0 && continue
            x = X0 + ((i - 1) % 2) * (size + gap)
            yy = y + ((i - 1) ÷ 2) * (size + gap)
            draw_image!(cr, imgs_[i] === :none ? nothing : imgs_[i], x, yy, size; alpha = p, label = labels[i], accent)
        end
    end)
end

"""Salida estilo `uniq -c`: conteo alineado a la derecha y nombre. El resaltado va en color."""
function uniq(cr, rows; accent, px = 32, t0 = 0.0, highlight = 1, note = nothing)
    isempty(rows) && return vspace(0)
    nw = maximum(r -> tsize(cr, r[1], px; bold = true)[1], rows)
    notew = note === nothing ? 0.0 : maximum(n -> tsize(cr, n, px)[1], note) + 28
    rh = px * 1.75
    Item(rh * length(rows), (cr, y, t) -> begin
        for (i, (n, name)) in enumerate(rows)
            p = appear(t, t0 + 0.07(i - 1))
            p <= 0 && continue
            yy = y + (i - 1) * rh
            hi = i == highlight
            cw = tsize(cr, n, px; bold = hi)[1]
            tdraw(cr, X0 + nw - cw, yy, n, hi ? accent : GRIS, px; bold = hi, alpha = p)
            tdraw(cr, X0 + nw + 28, yy, fit(cr, name, XW - nw - 28 - notew, px; bold = hi), FG, px; bold = hi, alpha = p)
            note === nothing || tdraw(cr, X0 + XW - notew + 28, yy, note[i], GRIS, px; alpha = p)
        end
    end)
end

const EIGHTHS = ['▏', '▎', '▍', '▌', '▋', '▊', '▉', '█']

"""Barras hechas con caracteres de bloque, que crecen."""
function tbars(cr, labels, values, vtexts; accent, highlight = 1, notes = nothing, px = 30, t0 = 0.0)
    isempty(values) && return vspace(0)
    lw = maximum(l -> tsize(cr, l, px; bold = true)[1], labels) + 24
    vw = maximum(v -> tsize(cr, v, px; bold = true)[1], vtexts) + 20
    nw = notes === nothing ? 0.0 : min(300.0, maximum(n -> tsize(cr, n, px * 0.9)[1], notes) + 24)
    chw = tsize(cr, "█", px)[1]
    maxc = (XW - lw - vw - nw) / chw
    top = maximum(values)
    rh = px * 1.6
    Item(rh * length(values), (cr, y, t) -> begin
        for (i, v) in enumerate(values)
            p = appear(t, t0 + 0.05(i - 1))
            p <= 0 && continue
            yy = y + (i - 1) * rh
            hi = i == highlight
            tdraw(cr, X0, yy, labels[i], hi ? FG : GRIS, px; bold = hi)
            len = maxc * v / max(top, 1) * prog(t, t0 + 0.05(i - 1), 0.8)
            full = floor(Int, len)
            part = round(Int, 8 * (len - full))
            bar = "█"^full * (part > 0 ? string(EIGHTHS[part]) : "")
            v > 0 && isempty(bar) && (bar = "▏")
            tdraw(cr, X0 + lw, yy, bar, hi ? accent : BARRA, px)
            bx = X0 + lw + max(len, 1) * chw + 14
            tdraw(cr, bx, yy, v == 0 ? "—" : vtexts[i], hi ? accent : GRIS, px; bold = hi)
            notes === nothing || tdraw(cr, X0 + XW - nw + 24, yy + 0.05px, fit(cr, notes[i], nw - 24, px * 0.9), GRIS, px * 0.9)
        end
    end)
end

"""El reloj de 7×24 con caracteres de sombreado."""
function shade_grid(cr, w::Wrapped; accent, t0 = 0.0)
    level = clock_levels(w)
    lpx = 26
    lw = 44.0
    cell = (XW - lw) / 24
    alphas = (0.0, 0.22, 0.45, 0.72, 1.0)
    function square!(cr, x, y, l, a)
        if l == 0
            rgb!(cr, TENUE, a)
            C.rectangle(cr, x + cell / 2 - 3, y + cell / 2 - 3, 6, 6)
        else
            rgb!(cr, accent, alphas[l+1] * a)
            C.rectangle(cr, x, y, cell - 4, cell - 4)
        end
        C.fill(cr)
    end
    Item(40 + 7cell + 80, (cr, y, t) -> begin
        gx = X0 + lw
        for hh in 0:6:18
            tdraw(cr, gx + hh * cell, y, string(hh), GRIS, lpx; alpha = appear(t, t0))
        end
        gy = y + 40
        for (d, name) in enumerate(L(["L", "M", "X", "J", "V", "S", "D"], ["M", "T", "W", "T", "F", "S", "S"]))
            tdraw(cr, X0, gy + (d - 1) * cell + 0.2cell, name, GRIS, lpx; alpha = appear(t, t0))
            for hh in 1:24
                p = appear(t, t0 + 0.03(hh - 1))
                p > 0 && square!(cr, gx + (hh - 1) * cell, gy + (d - 1) * cell, level(w.clock[d, hh]), p)
            end
        end
        p = appear(t, t0 + 0.8)
        p <= 0 && return
        ly = gy + 7cell + 30
        tdraw(cr, X0, ly, L("menos", "less"), GRIS, lpx; alpha = p)
        x = X0 + tsize(cr, L("menos ", "less "), lpx)[1]
        C.save(cr)
        C.translate(cr, 0, -0.1cell)
        for l in 1:4
            C.save(cr); C.translate(cr, x, ly); C.scale(cr, 0.8, 0.8); square!(cr, 0, 0, l, p); C.restore(cr)
            x += cell
        end
        C.restore(cr)
        tdraw(cr, x + 6, ly, L("más", "more"), GRIS, lpx; alpha = p)
    end)
end

"""Una raya horizontal tenue."""
rule(; t0 = 0.0) = Item(40, (cr, y, t) -> begin
    p = appear(t, t0)
    p <= 0 && return
    rgb!(cr, TENUE, p)
    C.rectangle(cr, X0, y + 18, XW, 2)
    C.fill(cr)
end)

# --- escenas -------------------------------------------------------------------

mutable struct Clock
    t::Float64
end
next!(c::Clock, d = 0.1) = (t = c.t; c.t += d; t)

function scene(cr, w::Wrapped, i, imgs, a)
    c = Clock(1.0)
    k = SLIDES[i].key
    items = Item[]
    add!(it) = push!(items, it)
    if k == "inicio"
        rows = [(L("escuchas", "listens"), fmt(w.listens)), (L("artistas", "artists"), fmt(w.n_artists)),
                (L("canciones", "tracks"), fmt(w.n_tracks))]
        isempty(w.first_listen[2]) || push!(rows, (L("desde", "from"), fecha(Date(w.first_listen[1]))))
        push!(rows, (L("hasta", "to"), fecha(w.until)))
        kw = maximum(r -> tsize(cr, r[1], 34)[1], rows) + 40
        for (key, v) in rows
            t0 = next!(c, 0.08)
            add!(Item(34 * 1.7, (cr, y, t) -> begin
                p = appear(t, t0)
                tdraw(cr, X0, y, key, GRIS, 34; alpha = p)
                tdraw(cr, X0 + kw, y, v, FG, 34; alpha = p)
            end))
        end
        add!(spring())
        add!(pixels(string(w.year), a; p = 60, t0 = next!(c, 0.7)))
        add!(vspace(30))
        add!(line(cr, Seg[(L("wrapped de ", "wrapped for "), FG, false), (w.user, a, true)]; px = 44, t0 = next!(c)))
        add!(spring())
    elseif k == "minutos"
        add!(line(cr, fmt(w.minutes), GRIS; px = 28, t0 = next!(c, 0.3)))
        add!(spring())
        add!(bignum(cr, w.minutes, a; px = 300, t0 = next!(c, 1.2)))
        add!(line(cr, L("minutos.", "minutes."), FG; bold = true, px = 64, t0 = next!(c, 0.3)))
        h = w.minutes / 60
        add!(line(cr, L("$(fmt(round(Int, h))) horas.", "$(fmt(round(Int, h))) hours."), FG; px = 44, t0 = next!(c)))
        add!(line(cr, L("$(round(h / 24; digits = 1)) días sin pausa.", "$(round(h / 24; digits = 1)) days nonstop."), FG;
                  px = 44, t0 = next!(c)))
        m = round(Int, 100w.measured_share)
        m < 100 && add!(line(cr, L("duración real en el $m% de las escuchas", "real length for $m% of listens"), GRIS;
                             px = 26, t0 = next!(c)))
        add!(spring())
        t, track, artist = w.first_listen
        if !isempty(track)
            add!(rule(; t0 = next!(c)))
            add!(line(cr, "\$ head -1", GRIS; px = 28, t0 = next!(c)))
            add!(line(cr, "$(fecha(Date(t))), $(hora(t))", a; bold = true, px = 34, gap = 0.2, t0 = next!(c)))
            add!(line(cr, fit(cr, "$track — $artist", XW, 34), FG; px = 34, gap = 0.2, t0 = next!(c)))
            add!(line(cr, L("tu primera canción del año", "your first song of the year"), GRIS; px = 28, t0 = next!(c)))
        end
    elseif k in ("artistas", "canciones")
        list = k == "artistas" ? [(n, "", v, "artist:$n") for (n, v) in w.top_artists] :
                                 [(x[1], x[2], x[3], "track:$(x[1])|$(x[2])") for x in w.top_tracks]
        isempty(list) && return items
        n1, sub, v1, key = list[1]
        add!(pic(img_or_none(imgs, key), 640; t0 = next!(c, 0.4), label = n1, accent = a))
        add!(vspace(40))
        add!(bignum(cr, v1, a; px = 150, t0 = next!(c, 1.2),
                    side = (k == "artistas" ? L("escuchas", "listens") : L("veces", "times"),
                            L("$(pct(v1, w.listens))% de tu año", "$(pct(v1, w.listens))% of your year"))))
        add!(line(cr, fit(cr, n1, XW, 52; bold = true), FG; bold = true, px = 52, gap = 0.15, t0 = next!(c)))
        isempty(sub) || add!(line(cr, fit(cr, sub, XW, 34), GRIS; px = 34, t0 = next!(c)))
        add!(spring())
        rest = [(fmt(x[3]), isempty(x[2]) ? x[1] : "$(x[1]) — $(x[2])") for x in list[2:min(5, end)]]
        add!(uniq(cr, rest; accent = a, highlight = 0, t0 = next!(c, 0.4)))
        total = fmt(k == "artistas" ? w.n_artists : w.n_tracks)
        noun = k == "artistas" ? L("artistas", "artists") : L("canciones", "tracks")
        add!(line(cr, L("$total $noun en total.", "$total $noun in total."), GRIS; px = 28, t0 = next!(c)))
    elseif k == "álbumes"
        isempty(w.top_albums) && return items
        top4 = first(w.top_albums, 4)
        add!(grid4([img_or_none(imgs, "album:$(x[1])|$(x[2])") for x in top4], [x[1] for x in top4];
                   t0 = next!(c, 0.6), accent = a))
        add!(vspace(48))
        add!(uniq(cr, [(fmt(x[3]), "$(x[1]) — $(x[2])") for x in top4]; accent = a, t0 = next!(c, 0.4)))
        add!(spring())
        add!(line(cr, L("$(fmt(w.n_albums)) álbumes en total.", "$(fmt(w.n_albums)) albums in total."), GRIS; px = 28, t0 = next!(c)))
    elseif k == "géneros"
        isempty(w.genres) && return [line(cr, L("MusicBrainz no tiene géneros para tus canciones.",
                                                "MusicBrainz has no genres for your tracks."), GRIS)]
        g1, n1 = w.genres[1]
        G = uppercase(g1)
        add!(fits_pixels(G, 26) ? pixels(G, a; p = 70, t0 = next!(c, 0.7)) :
             bigtext_item(cr, g1, a; px = 150, t0 = next!(c)))
        add!(vspace(20))
        add!(line(cr, Seg[("$(pct(n1, w.genre_listens))%", FG, true), (L(" de lo que tiene género.", " of everything with a genre."), FG, false)];
                  px = 38, t0 = next!(c)))
        add!(spring())
        top6 = first(w.genres, 6)
        vals = [pct(n, w.genre_listens) for n in last.(top6)]
        add!(tbars(cr, first.(top6), vals, ["$v%" for v in vals]; accent = a, t0 = next!(c, 0.5)))
        add!(spring())
        add!(line(cr, L("$(pct(w.genre_listens, w.listens))% de tus escuchas tiene género en MusicBrainz.",
                        "$(pct(w.genre_listens, w.listens))% of your listens have a genre in MusicBrainz."), GRIS;
                  px = 26, t0 = next!(c)))
    elseif k == "edad"
        w.median_year == 0 && return [line(cr, L("No encontré años de lanzamiento.", "No release years found."), GRIS)]
        add!(bignum(cr, musical_age(w), a; fmtf = string, px = 320, t0 = next!(c, 1.0)))
        add!(line(cr, L("escuchas como alguien que", "you listen like someone"), FG; px = 40, gap = 0.15, t0 = next!(c)))
        add!(line(cr, Seg[(L("tenía 17 en ", "who was 17 in "), FG, false), (string(w.median_year), a, true), (".", FG, false)];
                  px = 40, t0 = next!(c)))
        add!(spring())
        decs = filter(p -> pct(p.second, w.dated_listens) > 0, w.decades)
        vals = [pct(n, w.dated_listens) for n in last.(decs)]
        add!(tbars(cr, ["$(d)s" for d in first.(decs)], vals, ["$v%" for v in vals]; accent = a,
                   highlight = argmax(vals), t0 = next!(c, 0.5)))
        add!(spring())
        y, n = w.top_year
        add!(line(cr, Seg[(L("año más escuchado: ", "most played year: "), GRIS, false), (string(y), FG, true),
                          (L(" ($(fmt(n)) escuchas)", " ($(fmt(n)) listens)"), GRIS, false)];
                  px = 28, t0 = next!(c)))
    elseif k == "reloj"
        pk = peak(w)
        add!(bigtext_item(cr, lpad(pk.hour, 2, '0') * ":00", a; px = 260, t0 = next!(c, 0.3)))
        add!(line(cr, Seg[(L("los ", "mostly on "), FG, false), (plural_dia(pk.day), a, true), (L(", sobre todo.", "."), FG, false)];
                  px = 42, t0 = next!(c)))
        add!(spring())
        add!(shade_grid(cr, w; accent = a, t0 = next!(c, 1.0)))
        add!(spring())
        add!(line(cr, Seg[("$(round(Int, 100night_share(w)))%", FG, true), (L(" entre 22:00 y 05:00.", " between 22:00 and 05:00."), FG, false)];
                  px = 34, t0 = next!(c)))
    elseif k == "meses"
        rec = record_month(w)
        act = active_months(w)
        add!(bigtext_item(cr, rec.name, a; px = 180, t0 = next!(c, 0.3)))
        add!(line(cr, L("$(fmt(rec.listens)) escuchas, tu mes más intenso.", "$(fmt(rec.listens)) listens, your busiest month."), FG;
                  px = 36, t0 = next!(c)))
        add!(spring())
        add!(tbars(cr, meses_cortos()[act], w.months[act], fmt.(w.months[act]); accent = a,
                   highlight = rec.index - first(act) + 1, notes = w.month_artist[act], px = 30, t0 = next!(c, 0.6)))
        add!(spring())
    elseif k == "países"
        isempty(w.countries) && return [line(cr, L("MusicBrainz no tiene el país de tus artistas.",
                                                   "MusicBrainz has no country for your artists."), GRIS)]
        add!(bignum(cr, length(w.countries), a; fmtf = string, px = 260, t0 = next!(c, 1.0), side = (L("países", "countries"), "")))
        add!(spring())
        total = sum(x[2] for x in w.countries)
        rows = first(w.countries, 8)
        add!(uniq(cr, [("$(pct(x[2], total))%", x[1]) for x in rows]; accent = a,
                  note = ["$(x[3]) art." for x in rows], t0 = next!(c, 0.5)))
        add!(spring())
        w.home_listens > 0 && add!(line(cr, Seg[(L("hecho en $(w.home): ", "made in $(w.home): "), GRIS, false), (fmt(w.home_listens), FG, true),
                                                (L(" escuchas de $(w.home_artists) artistas", " listens from $(w.home_artists) artists"), GRIS, false)];
                                        px = 28, t0 = next!(c)))
    elseif k == "fechas"
        n, d1, d2 = w.streak
        add!(line(cr, L("racha más larga", "longest streak"), GRIS; px = 28, gap = 0.2, t0 = next!(c)))
        add!(line(cr, L("$n días seguidos", "$n days in a row"), a; bold = true, px = 72, gap = 0.1, t0 = next!(c)))
        add!(line(cr, "$(fecha(d1)) → $(fecha(d2))", FG; px = 34, t0 = next!(c)))
        add!(spring())
        tr, ar, d, kk = w.obsession
        if kk > 1
            add!(line(cr, L("un solo día", "a single day"), GRIS; px = 28, gap = 0.2, t0 = next!(c)))
            add!(line(cr, fit(cr, tr, XW, 72; bold = true), a; bold = true, px = 72, gap = 0.1, t0 = next!(c)))
            add!(line(cr, fit(cr, L("$kk veces el $(fecha(d)) · $ar", "$kk times on $(fecha(d)) · $ar"), XW, 34), FG;
                      px = 34, t0 = next!(c)))
            add!(spring())
        end
        if !isempty(w.discoveries)
            add!(line(cr, L("llegaron este año y se quedaron", "arrived this year and stayed"), GRIS; px = 28, t0 = next!(c)))
            add!(uniq(cr, [(fmt(x[3]), x[1]) for x in w.discoveries]; accent = a,
                      note = [L("desde ", "since ") * fecha(x[2]) for x in w.discoveries], px = 30, t0 = next!(c, 0.4)))
        end
    elseif k == "whoami"
        title, detail, badges = personality(w)
        add!(bigtext_item(cr, lowercase(title), a; px = 120, minpx = 60, t0 = next!(c, 0.3)))
        add!(line(cr, fit(cr, detail, XW, 34), FG; px = 34, t0 = next!(c)))
        add!(spring())
        for b in badges
            add!(line(cr, lowercase(b.title), FG; bold = true, px = 38, gap = 0.1, t0 = next!(c)))
            add!(line(cr, fit(cr, b.detail, XW, 30), GRIS; px = 30, gap = 0.7, t0 = next!(c)))
        end
        add!(spring())
    elseif k == "resumen"
        pk = peak(w)
        a1 = isempty(w.top_artists) ? "—" : w.top_artists[1].first
        info = summary_info(w)
        t0 = next!(c, 0.5)
        photo = img_or_none(imgs, "artist:$a1")
        add!(Item(380, (cr, y, t) -> begin
            p = prog(t, t0, 0.35)
            p > 0 && draw_image!(cr, photo === :none ? nothing : photo, X0, y, 340; alpha = p, label = a1, accent = a)
            ix = X0 + 380
            kw = maximum(kv -> tsize(cr, kv[1], 30; bold = true)[1], info) + 24
            tdraw(cr, ix, y, fit(cr, "$(lowercase(w.user))@listenbrainz", XW - 380, 30; bold = true), a, 30;
                  bold = true, alpha = appear(t, t0))
            for (j, (key, val)) in enumerate(info)
                q = appear(t, t0 + 0.06j)
                tdraw(cr, ix, y + 6 + 46j, key, a, 30; bold = true, alpha = q)
                tdraw(cr, ix + kw, y + 6 + 46j, fit(cr, val, XW - 380 - kw, 30), FG, 30; alpha = q)
            end
        end))
        add!(spring())
        arts = [x.first for x in first(w.top_artists, 5)]
        trks = [x[1] for x in first(w.top_tracks, 5)]
        t1 = next!(c, 0.6)
        half = XW / 2 - 16
        add!(Item(56 + 52 * 5, (cr, y, t) -> begin
            for (col, (title, list)) in enumerate(((L("artistas", "artists"), arts), (L("canciones", "tracks"), trks)))
                x = X0 + (col - 1) * (half + 32)
                tdraw(cr, x, y, title, a, 30; bold = true, alpha = appear(t, t1))
                for (j, s) in enumerate(list)
                    tdraw(cr, x, y + 4 + 52j, fit(cr, "$j $s", half, 30), FG, 30; alpha = appear(t, t1 + 0.06j))
                end
            end
        end))
        add!(spring())
        add!(line(cr, "listenbrainz.org/user/$(w.user)", GRIS; px = 28, t0 = next!(c)))
    end
    items
end

# --- cuadro completo -----------------------------------------------------------

struct Frame
    W::Int
    H::Int
    k::Float64
    H0::Float64
    cmd::Vector{String}
    cmd_px::Float64
    top::Float64
    foot::Float64
    items::Vector{Item}
    fitscale::Float64
    content_y::Float64
    flex::Float64
end

function wrap_px(cr, s, maxw, px)
    lines = String[]
    cur = ""
    for wd in split(replace(s, " | " => " |\0", "head -" => "head\0-", "sort -rn" => "sort\0-rn", "uniq -c" => "uniq\0-c"), ' ')
        wd = replace(wd, '\0' => ' ')
        cand = isempty(cur) ? wd : cur * " " * wd
        if tsize(cr, cand, px)[1] > maxw && !isempty(cur)
            push!(lines, cur)
            cur = "  " * wd
        else
            cur = cand
        end
    end
    push!(lines, cur)
end

function prepare(cr, w::Wrapped, i, imgs; formato = "historia", escala = 1, accents = slide_accents(w, imgs))
    haskey(FORMATOS, formato) || error(L("formato desconocido: $formato (usa historia, post o cuadrado)", "unknown format: $formato (use story, post or square)"))
    W0, H0 = FORMATOS[formato]
    margin = round(H0 * 0.058)
    cmd_px = 28.0
    cmd = wrap_px(cr, slide_command(w, SLIDES[i]), XW - 40, cmd_px)
    top = margin
    foot = H0 - margin - 26
    ctop = top + length(cmd) * cmd_px * 1.45 + 56
    cbottom = foot - 56
    items = scene(cr, w, i, imgs, accents[i])
    fixed = sum((it.h for it in items if !it.flex); init = 0.0)
    nflex = count(it -> it.flex, items)
    avail = cbottom - ctop
    f = fixed > avail ? avail / fixed : 1.0
    flex = f < 1 || nflex == 0 ? 0.0 : (avail - fixed) / nflex
    Frame(round(Int, W0 * escala), round(Int, H0 * escala), escala, H0, cmd, cmd_px, top, foot, items, f, ctop, flex)
end

function draw_frame!(cr, w::Wrapped, i, fr::Frame, t)
    C.save(cr)
    C.scale(cr, fr.k, fr.k)
    rgb!(cr, NEGRO)
    C.paint(cr)

    shown = floor(Int, sum(length, fr.cmd) * clamp(t / 0.8, 0, 1))
    y = fr.top
    x = X0
    tdraw(cr, X0, y, "\$", GRIS, fr.cmd_px)
    for (j, l) in enumerate(fr.cmd)
        k = min(length(l), shown)
        shown -= k
        part = first(l, k)
        tdraw(cr, X0 + 40, y, part, FG, fr.cmd_px)
        x = X0 + 40 + tsize(cr, part, fr.cmd_px)[1]
        (k < length(l) || j == length(fr.cmd)) && break
        y += fr.cmd_px * 1.45
    end
    if t < 1.0 || floor(Int, 2t) % 2 == 0
        rgb!(cr, FG, 0.8)
        C.rectangle(cr, x + 4, y + 0.15fr.cmd_px, 0.55fr.cmd_px, 1.1fr.cmd_px)
        C.fill(cr)
    end

    left = "$(lowercase(w.user)) · $(w.year)"
    num = lpad(i, 2, '0') * "/" * lpad(length(SLIDES), 2, '0')
    tdraw(cr, X0, fr.foot, left, TENUE, 26)
    tdraw(cr, X0 + XW - tsize(cr, num, 26)[1], fr.foot, num, TENUE, 26)

    C.save(cr)
    C.translate(cr, X0, fr.content_y)
    C.scale(cr, fr.fitscale, fr.fitscale)
    C.translate(cr, -X0, 0)
    y = 0.0
    for it in fr.items
        it.draw(cr, y, t)
        y += it.flex ? fr.flex : it.h
    end
    C.restore(cr)
    C.restore(cr)
end

function new_canvas(W, H)
    buf = Matrix{UInt32}(undef, W, H)
    surf = C.CairoImageSurface(buf, C.FORMAT_ARGB32; flipxy = false)
    buf, surf, C.CairoContext(surf)
end

flush_surface(surf) = ccall((:cairo_surface_flush, C.libcairo), Nothing, (Ptr{Nothing},), surf.ptr)

"""
    render_png(w, i, path; formato="historia", escala=1, imgs=Dict())

Guarda la diapositiva `i` como PNG listo para Instagram (el último cuadro de la animación):
`historia` 1080×1920, `post` 1080×1350 o `cuadrado` 1080×1080.
"""
function render_png(w::Wrapped, i, path; formato = "historia", escala = 1, imgs = Dict{String,Any}(),
                    accents = slide_accents(w, imgs))
    W0, H0 = get(FORMATOS, formato, (0, 0))
    W0 == 0 && error(L("formato desconocido: $formato (usa historia, post o cuadrado)", "unknown format: $formato (use story, post or square)"))
    _, surf, cr = new_canvas(round(Int, W0 * escala), round(Int, H0 * escala))
    fr = prepare(cr, w, i, imgs; formato, escala, accents)
    draw_frame!(cr, w, i, fr, DURACION + 10)
    mkpath(dirname(abspath(path)))
    C.write_to_png(surf, path)
    path
end

function with_color(f)
    prev = USE_COLOR[]
    USE_COLOR[] = true
    try
        f()
    finally
        USE_COLOR[] = prev
    end
end

"""
    export_png(w, dir; formato="historia", escala=1, imgs=nothing) -> Vector{String}

Guarda todas las diapositivas como PNG. Si `imgs` es `nothing`, descarga portadas y fotos.
"""
function export_png(w::Wrapped, dir; formato = "historia", escala = 1, imgs = nothing, log = msg -> nothing)
    imgs = imgs === nothing ? load_images(w; log) : imgs
    accents = slide_accents(w, imgs)
    with_color() do
        map(eachindex(SLIDES)) do i
            log(L("dibujando ", "drawing ") * "$(ARCHIVOS[i]).png ($i/$(length(SLIDES)))")
            render_png(w, i, joinpath(dir, ARCHIVOS[i] * ".png"); formato, escala, imgs, accents)
        end
    end
end

ffmpeg_cmd(W, H, out) = `$(FFMPEG_jll.ffmpeg()) -loglevel error -y -f rawvideo -pix_fmt bgra -s $(W)x$(H) -r $FPS -i -
                         -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -movflags +faststart $out`

function render_clip(w, i, out, imgs, accents; formato, duracion)
    W0, H0 = FORMATOS[formato]
    buf, surf, cr = new_canvas(W0, H0)
    fr = prepare(cr, w, i, imgs; formato, accents)
    open(ffmpeg_cmd(W0, H0, out), "w") do io
        for f in 0:round(Int, duracion * FPS)-1
            draw_frame!(cr, w, i, fr, f / FPS)
            flush_surface(surf)
            write(io, buf)
        end
    end
    out
end

"""
    export_video(w, dir; formato="historia", duracion=5, imgs=nothing) -> Vector{String}

Un MP4 animado por diapositiva (para historias) y `00-completo.mp4` con todas seguidas
(para un reel). 30 cuadros por segundo, H.264.
"""
function export_video(w::Wrapped, dir; formato = "historia", duracion = DURACION, imgs = nothing,
                      log = msg -> nothing)
    imgs = imgs === nothing ? load_images(w; log) : imgs
    haskey(FORMATOS, formato) || error(L("formato desconocido: $formato (usa historia, post o cuadrado)", "unknown format: $formato (use story, post or square)"))
    mkpath(dir)
    accents = slide_accents(w, imgs)
    n = length(SLIDES)
    files = [joinpath(dir, ARCHIVOS[i] * ".mp4") for i in 1:n]
    with_color() do
        for i in 1:n
            log(L("animando ", "animating ") * "$(ARCHIVOS[i]).mp4 ($i/$n)")
            render_clip(w, i, files[i], imgs, accents; formato, duracion)
        end
    end
    full = joinpath(dir, "00-completo.mp4")
    list = tempname()
    write(list, join(("file '$(replace(abspath(f), "'" => "'\\''"))'" for f in files), '\n'))
    run(`$(FFMPEG_jll.ffmpeg()) -loglevel error -y -f concat -safe 0 -i $list -c copy -movflags +faststart $full`)
    rm(list)
    pushfirst!(files, full)
end
