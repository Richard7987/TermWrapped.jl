const FORMATOS = Dict("historia" => (1080, 1920), "post" => (1080, 1350), "cuadrado" => (1080, 1080))
const FUENTE = "JetBrainsMono Nerd Font Mono, JetBrains Mono, DejaVu Sans Mono, monospace"
const ARCHIVOS = ["01-inicio", "02-minutos", "03-artistas", "04-canciones", "05-albumes", "06-generos",
                  "07-edad", "08-reloj", "09-mes-a-mes", "10-mapa", "11-hitos", "12-personalidad", "13-resumen"]
const FPS = 30
const DURACION = 5.0

const BG_WINDOW = (26, 27, 38)
const BG_TITLE = (22, 22, 30)
const BG_STATUS = (36, 40, 59)
const BG_TOP = (19, 20, 29)
const BG_BOTTOM = (10, 11, 15)

const X0 = 84.0
const XW = 912.0

# --- dibujo básico -------------------------------------------------------------

rgb!(cr, c::RGB, a = 1.0) = C.set_source_rgba(cr, c[1] / 255, c[2] / 255, c[3] / 255, a)

ease(x) = 1 - (1 - clamp(x, 0, 1))^3
prog(t, t0, d) = ease((t - t0) / d)

function rounded!(cr, x, y, w, h, r)
    r = min(r, w / 2, h / 2)
    C.new_sub_path(cr)
    C.arc(cr, x + w - r, y + r, r, -π / 2, 0)
    C.arc(cr, x + w - r, y + h - r, r, 0, π / 2)
    C.arc(cr, x + r, y + h - r, r, π / 2, π)
    C.arc(cr, x + r, y + r, r, π, 3π / 2)
    C.close_path(cr)
end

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

# --- elementos de la escena ----------------------------------------------------

"""Un bloque de altura `h` que sabe dibujarse en `y` en el instante `t`."""
struct Item
    h::Float64
    draw::Function
end

const Seg = Tuple{String,RGB,Bool}

vspace(h) = Item(h, (cr, y, t) -> nothing)

function segx(cr, segs, px, align, x0 = X0, xw = XW)
    widths = [tsize(cr, s, px; bold = b)[1] for (s, _, b) in segs]
    total = sum(widths; init = 0.0)
    start = align == :center ? x0 + (xw - total) / 2 : align == :right ? x0 + xw - total : x0
    widths, start
end

"""Renglón con partes de distinto color que aparece deslizándose."""
function txt(cr, segs::Vector{Seg}; px = 34, align = :center, t0 = 0.0, gap = 0.3)
    widths, x0 = segx(cr, segs, px, align)
    Item(px * (1.3 + gap), (cr, y, t) -> begin
        p = prog(t, t0, 0.45)
        p <= 0 && return
        x = x0
        for (i, (s, c, b)) in enumerate(segs)
            tdraw(cr, x, y + 16(1 - p), s, c, px; bold = b, alpha = p)
            x += widths[i]
        end
    end)
end
txt(cr, s::AbstractString, color = FG; bold = false, kw...) = txt(cr, Seg[(String(s), color, bold)]; kw...)

"""El prompt de la terminal, que se escribe letra por letra."""
function typed(cr, segs::Vector{Seg}; px = 32, t0 = 0.0, dur = 0.7)
    n = sum(length(s) for (s, _, _) in segs)
    Item(px * 1.6, (cr, y, t) -> begin
        shown = floor(Int, n * clamp((t - t0) / dur, 0, 1))
        x = X0
        for (s, c, b) in segs
            k = min(length(s), shown)
            shown -= k
            part = first(s, k)
            tdraw(cr, x, y, part, c, px; bold = b)
            x += tsize(cr, part, px; bold = b)[1]
        end
        if t < t0 + dur + 0.6 || floor(Int, 2t) % 2 == 0
            rgb!(cr, FG, 0.8)
            C.rectangle(cr, x + 4, y + 0.15px, 0.55px, 1.1px)
            C.fill(cr)
        end
    end)
end

"""Texto gigante con la fuente de píxeles; los píxeles aparecen en ola."""
function pixels(text, color; p = 36, maxw = XW, t0 = 0.0, dur = 0.8)
    bm = bitmap(text)
    rows, cols = size(bm)
    p = min(p, maxw / max(cols, 1))
    Item(rows * p + 0.6p, (cr, y, t) -> begin
        bmc = bm
        c2 = cols
        x0 = X0 + (XW - c2 * p) / 2
        g = 0.1p
        for pass in (:sombra, :luz), c in 1:c2, r in 1:rows
            bmc[r, c] || continue
            q = prog(t, t0 + 0.55dur * (c - 1) / max(c2 - 1, 1), 0.45dur)
            q <= 0 && continue
            s = (p - g) * (0.5 + 0.5q)
            cx = x0 + (c - 1) * p + (p - g) / 2
            cy = y + (r - 1) * p + (p - g) / 2
            if pass == :sombra
                rgb!(cr, SHADOW, q)
                C.rectangle(cr, cx - s / 2 + 0.3p, cy - s / 2 + 0.3p, s, s)
            else
                rgb!(cr, color, q)
                C.rectangle(cr, cx - s / 2, cy - s / 2, s, s)
            end
            C.fill(cr)
        end
    end)
end

"""Número gigante que cuenta desde cero."""
function counter(value, color; fmtf = fmt, p = 36, t0 = 0.0, dur = 1.4)
    final = fmtf(value)
    it = pixels(final, color; p, t0, dur = 0.6)
    Item(it.h, (cr, y, t) -> begin
        v = round(Int, value * prog(t, t0, dur))
        pixels(fmtf(v), color; p = min(p, XW / max(size(bitmap(final), 2), 1)), t0, dur = 0.6).draw(cr, y, t)
    end)
end

function initials(s)
    words = split(replace(s, r"[^\p{L}\p{N} ]" => " "))
    uppercase(join(first.(first(words, 2))))
end

"""Imagen recortada al centro, con esquinas redondeadas o en círculo."""
function draw_image!(cr, surf, x, y, size; radius = 20, circle = false, alpha = 1.0, label = "", accent = PURPLE)
    C.save(cr)
    if circle
        C.new_sub_path(cr)
        C.arc(cr, x + size / 2, y + size / 2, size / 2, 0, 2π)
    else
        rounded!(cr, x, y, size, size, radius)
    end
    C.clip(cr)
    if surf === nothing
        g = C.pattern_create_linear(x, y, x + size, y + size)
        C.pattern_add_color_stop_rgba(g, 0, (accent ./ 255)..., alpha)
        C.pattern_add_color_stop_rgba(g, 1, (MUTED ./ 255)..., alpha)
        C.set_source(cr, g)
        C.paint(cr)
        lab = initials(label)
        if !isempty(lab)
            px = size * 0.36
            w, h = tsize(cr, lab, px; bold = true)
            tdraw(cr, x + (size - w) / 2, y + (size - h) / 2, lab, BG_WINDOW, px; bold = true, alpha = 0.85alpha)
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

function image(surf, size; circle = false, t0 = 0.0, label = "", accent = PURPLE)
    Item(size + 26, (cr, y, t) -> begin
        p = prog(t, t0, 0.6)
        p <= 0 && return
        s = size * (0.9 + 0.1p)
        x = X0 + (XW - s) / 2
        yy = y + (size - s) / 2
        rgb!(cr, (0, 0, 0), 0.35p)
        circle ? (C.new_sub_path(cr); C.arc(cr, x + s / 2, yy + s / 2 + 10, s / 2, 0, 2π)) :
                 rounded!(cr, x, yy + 10, s, s, 24)
        C.fill(cr)
        draw_image!(cr, surf, x, yy, s; radius = 24, circle, alpha = p, label, accent)
    end)
end

"""
Lista con barras que crecen. Cada fila: `(título, subtítulo, valor, texto del valor, imagen o :none)`.
"""
function ranked(cr, rows; accent, t0 = 0.0, highlight = 1, thumb = 84, title_px = 32)
    isempty(rows) && return vspace(0)
    maxv = maximum(r[3] for r in rows)
    has_img = any(r -> r[5] !== :none, rows)
    tx = has_img ? X0 + thumb + 24 : X0
    row_h = has_img ? max(thumb + 30, 120.0) : 86.0
    Item(row_h * length(rows), (cr, y, t) -> begin
        for (i, (title, sub, v, vtxt, img)) in enumerate(rows)
            ti = t0 + 0.12(i - 1)
            p = prog(t, ti, 0.5)
            p <= 0 && continue
            yy = y + (i - 1) * row_h
            col = i == highlight ? accent : FG
            if has_img
                draw_image!(cr, img === :none ? nothing : img, X0, yy, thumb; radius = 12, alpha = p,
                            label = title, accent = i == highlight ? accent : MUTED)
            end
            vw = tsize(cr, vtxt, 30; bold = true)[1]
            name = fit(cr, "$i  $title", X0 + XW - tx - vw - 28, title_px; bold = true)
            tdraw(cr, tx, yy + 2, name, col, title_px; bold = true, alpha = p)
            tdraw(cr, X0 + XW - vw, yy + 4, vtxt, i == highlight ? accent : DIM, 30; bold = true, alpha = p)
            by = yy + title_px * 1.35 + 4
            if !isempty(sub)
                tdraw(cr, tx, by - 2, fit(cr, sub, X0 + XW - tx, 28), DIM, 28; alpha = p)
                by += 40
            end
            bw = (X0 + XW - tx) * v / max(maxv, 1) * prog(t, ti + 0.15, 0.8)
            rgb!(cr, BG_STATUS)
            rounded!(cr, tx, by, X0 + XW - tx, 12, 6)
            C.fill(cr)
            if bw > 1
                rgb!(cr, i == highlight ? accent : MUTED)
                rounded!(cr, tx, by, bw, 12, 6)
                C.fill(cr)
            end
        end
    end)
end

"""Barras horizontales compactas: etiqueta a la izquierda, valor a la derecha, nota opcional."""
function hbars(cr, labels, values, vtexts; accent, highlight = 1, t0 = 0.0, label_w = 120, value_w = 130,
               notes = nothing, note_w = 0, row_h = 56, px = 30)
    maxv = maximum(values; init = 1)
    Item(row_h * length(labels), (cr, y, t) -> begin
        bx = X0 + label_w
        bmax = XW - label_w - value_w - note_w
        for (i, l) in enumerate(labels)
            ti = t0 + 0.06(i - 1)
            p = prog(t, ti, 0.4)
            p <= 0 && continue
            yy = y + (i - 1) * row_h
            hi = i == highlight
            tdraw(cr, X0, yy, fit(cr, l, label_w - 14, px; bold = hi), hi ? accent : FG, px; bold = hi, alpha = p)
            mid = yy + px * 0.68
            if values[i] == 0
                rgb!(cr, DIM, 0.5p)
                for d in 0:12:bmax*0.4
                    C.rectangle(cr, bx + d, mid - 1.5, 4, 3)
                end
                C.fill(cr)
            else
                bw = max(6, bmax * values[i] / maxv) * prog(t, ti + 0.1, 0.8)
                rgb!(cr, hi ? accent : MUTED, p)
                rounded!(cr, bx, mid - 14, bw, 28, 6)
                C.fill(cr)
            end
            vt = values[i] == 0 ? "—" : vtexts[i]
            vw = tsize(cr, vt, px; bold = true)[1]
            tdraw(cr, bx + bmax + value_w - 16 - vw, yy, vt, hi ? accent : values[i] == 0 ? DIM : FG, px;
                  bold = true, alpha = p)
            if notes !== nothing && !isempty(notes[i])
                tdraw(cr, X0 + XW - note_w + 8, yy + 4, fit(cr, notes[i], note_w - 8, 28), DIM, 28; alpha = p)
            end
        end
    end)
end

function heatmap_item(w::Wrapped; t0 = 0.0)
    nz = sort!(filter(>(0), vec(w.clock)))
    cuts = isempty(nz) ? [0, 0, 0] : [nz[clamp(round(Int, q * length(nz)), 1, length(nz))] for q in (0.5, 0.8, 0.95)]
    level(v) = v == 0 ? 0 : 1 + count(c -> v > c, cuts)
    scale = [BG_STATUS, MUTED, BLUE, PURPLE, RED]
    lw = 44.0
    cell = (XW - lw) / 24
    Item(36 + 7cell + 70, (cr, y, t) -> begin
        for hh in 0:4:20
            tdraw(cr, X0 + lw + hh * cell, y, string(hh), DIM, 28)
        end
        gy = y + 36
        for (d, name) in enumerate(["L", "M", "X", "J", "V", "S", "D"])
            tdraw(cr, X0 + 4, gy + (d - 1) * cell + cell * 0.12, name, DIM, 30)
            for hh in 1:24
                p = prog(t, t0 + 0.04(hh - 1), 0.35)
                p <= 0 && continue
                rgb!(cr, scale[level(w.clock[d, hh])+1], p)
                s = (cell - 5) * (0.6 + 0.4p)
                cx = X0 + lw + (hh - 1) * cell + (cell - 5) / 2
                cy = gy + (d - 1) * cell + (cell - 5) / 2
                rounded!(cr, cx - s / 2, cy - s / 2, s, s, 5)
                C.fill(cr)
            end
        end
        ly = gy + 7cell + 22
        p = prog(t, t0 + 0.9, 0.4)
        p <= 0 && return
        lx = X0 + lw
        tdraw(cr, lx, ly, "menos", DIM, 28; alpha = p)
        lx += tsize(cr, "menos ", 28)[1]
        for c in scale[2:end]
            rgb!(cr, c, p)
            rounded!(cr, lx, ly + 4, 26, 26, 5)
            C.fill(cr)
            lx += 34
        end
        tdraw(cr, lx + 4, ly, "más", DIM, 28; alpha = p)
    end)
end

function box(cr, label, value; t0 = 0.0, accent = CYAN)
    Item(120, (cr, y, t) -> begin
        p = prog(t, t0, 0.5)
        p <= 0 && return
        rgb!(cr, BG_STATUS, p)
        rounded!(cr, X0 + 60, y, XW - 120, 96, 16)
        C.fill_preserve(cr)
        rgb!(cr, accent, 0.6p)
        C.set_line_width(cr, 2)
        C.stroke(cr)
        lw = tsize(cr, label * "  ", 32)[1]
        vw = tsize(cr, value, 44; bold = true)[1]
        x = X0 + (XW - lw - vw) / 2
        tdraw(cr, x, y + 32, label, DIM, 32; alpha = p)
        tdraw(cr, x + lw, y + 20, value, FG, 44; bold = true, alpha = p)
    end)
end

function badge(cr, title, detail; t0 = 0.0, accent = GREEN)
    Item(132, (cr, y, t) -> begin
        p = prog(t, t0, 0.5)
        p <= 0 && return
        x = X0 + 30(1 - p)
        rgb!(cr, BG_STATUS, p)
        rounded!(cr, x, y, XW, 112, 18)
        C.fill(cr)
        rgb!(cr, accent, p)
        rounded!(cr, x, y, 10, 112, 5)
        C.fill(cr)
        tdraw(cr, x + 36, y + 14, "✓ " * title, accent, 34; bold = true, alpha = p)
        tdraw(cr, x + 36, y + 64, fit(cr, detail, XW - 60, 30), FG, 30; alpha = p)
    end)
end

function columns(cr, left::Item, right::Item)
    Item(max(left.h, right.h), (cr, y, t) -> begin
        C.save(cr); C.translate(cr, -XW / 4 - 6, 0); left.draw(cr, y, t); C.restore(cr)
        C.save(cr); C.translate(cr, XW / 4 + 6, 0); right.draw(cr, y, t); C.restore(cr)
    end)
end

"""Lista compacta de top 5 para el resumen, en media columna."""
function mini_list(cr, title, color, items, imgs; t0 = 0.0)
    half = XW / 2 - 12
    Item(52 + 74 * length(items), (cr, y, t) -> begin
        p0 = prog(t, t0, 0.4)
        p0 <= 0 && return
        x = X0 + (XW - half) / 2
        tdraw(cr, x, y, title, color, 30; bold = true, alpha = p0)
        for (i, name) in enumerate(items)
            p = prog(t, t0 + 0.1i, 0.4)
            p <= 0 && continue
            yy = y + 52 + (i - 1) * 74
            draw_image!(cr, imgs[i] === :none ? nothing : imgs[i], x, yy, 60; radius = 10, alpha = p,
                        label = name, accent = color)
            tdraw(cr, x + 76, yy + 12, fit(cr, "$i $name", half - 80, 32), FG, 32; alpha = p)
        end
    end)
end

# --- escenas -------------------------------------------------------------------

img_or_none(imgs, key) = (v = get(imgs, key, nothing); v === nothing ? :none : v)

mutable struct Clock
    t::Float64
end
next!(c::Clock, d = 0.15) = (t = c.t; c.t += d; t)

function scene(cr, w::Wrapped, i, imgs)
    c = Clock(0.8)
    k = SLIDES[i].key
    a = SLIDES[i].accent
    items = Item[]
    add!(it) = push!(items, it)
    if k == "boot"
        for msg in ("conectando con api.listenbrainz.org", "leyendo $(fmt(w.listens)) escuchas",
                    "cruzando metadatos con MusicBrainz", "calculando tu año", "sin Spotify, sin rastreadores")
            add!(txt(cr, Seg[("[", DIM, false), (" OK ", GREEN, true), ("] ", DIM, false), (msg, FG, false)];
                     px = 30, align = :left, t0 = next!(c, 0.14), gap = 0.15))
        end
        add!(vspace(34))
        add!(pixels("WRAP", GREEN; p = 38, t0 = next!(c, 0.3)))
        add!(pixels("PED", GREEN; p = 38, t0 = next!(c, 0.3)))
        add!(pixels(string(w.year), PURPLE; p = 38, t0 = next!(c, 0.3)))
        add!(vspace(10))
        add!(txt(cr, "tu año en música, en tu terminal", DIM; px = 32, t0 = next!(c)))
        add!(txt(cr, Seg[("desliza ", DIM, false), ("→", YELLOW, true), (" para continuar", DIM, false)];
                 px = 32, t0 = next!(c)))
    elseif k == "minutos"
        hours = w.minutes / 60
        add!(txt(cr, "Este año escuchaste"; px = 40, t0 = next!(c)))
        add!(counter(w.minutes, a; fmtf = n -> "~" * fmt(n), p = 34, t0 = next!(c, 0.3)))
        add!(txt(cr, "minutos de música", a; bold = true, px = 46, t0 = next!(c)))
        add!(vspace(20))
        add!(txt(cr, Seg[("≈ ", DIM, false), ("$(fmt(round(Int, hours))) horas", FG, true), (" · ", DIM, false),
                         ("$(round(hours / 24; digits = 1)) días", FG, true), (" seguidos", DIM, false)];
                 px = 34, t0 = next!(c)))
        add!(txt(cr, "≈ $(round(w.minutes / 120; digits = 1)) películas de dos horas", DIM; px = 30, t0 = next!(c)))
        add!(vspace(24))
        add!(box(cr, "escuchas", fmt(w.listens); t0 = next!(c), accent = a))
        measured = round(Int, 100w.measured_share)
        add!(txt(cr, measured == 100 ? "# con la duración real de cada canción" :
                     "# duración real en el $measured% de las escuchas", DIM; px = 28, t0 = next!(c)))
    elseif k in ("artistas", "canciones", "álbumes")
        what, noun, adj = k == "artistas" ? ("artista", "artistas", "distintos") :
                          k == "canciones" ? ("canción", "canciones", "distintas") : ("álbum", "álbumes", "distintos")
        rows = if k == "artistas"
            [(n, "", v, fmt(v), img_or_none(imgs, "artist:$n")) for (n, v) in first(w.top_artists, 5)]
        elseif k == "canciones"
            [(t[1], t[2], t[3], fmt(t[3]), img_or_none(imgs, "track:$(t[1])|$(t[2])")) for t in first(w.top_tracks, 5)]
        else
            [(x[1], x[2], x[3], fmt(x[3]), img_or_none(imgs, "album:$(x[1])|$(x[2])")) for x in first(w.top_albums, 5)]
        end
        isempty(rows) && return items
        total = k == "artistas" ? w.n_artists : k == "canciones" ? w.n_tracks : w.n_albums
        top1 = rows[1]
        add!(txt(cr, "Tu $what #1", DIM; px = 36, t0 = next!(c)))
        add!(image(top1[5] === :none ? nothing : top1[5], 420; circle = k == "artistas", t0 = next!(c, 0.25),
                   label = top1[1], accent = a))
        add!(txt(cr, fit(cr, top1[1], XW, fit_px(cr, top1[1], XW, 56, 38; bold = true); bold = true), a;
                 bold = true, px = fit_px(cr, top1[1], XW, 56, 38; bold = true), t0 = next!(c), gap = 0.1))
        isempty(top1[2]) || add!(txt(cr, fit(cr, top1[2], XW, 34), FG; px = 34, t0 = next!(c)))
        add!(txt(cr, Seg[(fmt(top1[3]), FG, true), (" escuchas · ", DIM, false),
                         ("$(pct(top1[3], w.listens))%", FG, true), (" de tu año", DIM, false)];
                 px = 32, t0 = next!(c)))
        add!(vspace(26))
        add!(ranked(cr, rows; accent = a, t0 = next!(c, 0.6)))
        add!(txt(cr, Seg[("# ", DIM, false), (fmt(total), FG, true), (" $noun $adj este año", DIM, false)];
                 px = 32, t0 = next!(c)))
    elseif k == "géneros"
        isempty(w.genres) && return [txt(cr, "Tus canciones no tienen géneros en MusicBrainz", DIM)]
        g1, n1 = w.genres[1]
        add!(txt(cr, "Tu género #1", DIM; px = 36, t0 = next!(c)))
        G = uppercase(g1)
        if XW / size(bitmap(G), 2) >= 16
            add!(pixels(G, a; p = 40, t0 = next!(c, 0.3)))
        else
            px = fit_px(cr, G, XW, 72, 44; bold = true)
            add!(txt(cr, fit(cr, G, XW, px; bold = true), a; bold = true, px, t0 = next!(c, 0.3)))
        end
        add!(txt(cr, Seg[("$(pct(n1, w.genre_listens))%", FG, true), (" de lo que escuchas", DIM, false)];
                 px = 32, t0 = next!(c)))
        add!(vspace(30))
        top6 = first(w.genres, 6)
        add!(ranked(cr, [(g, "", n, "$(pct(n, w.genre_listens))%", :none) for (g, n) in top6]; accent = a,
                    t0 = next!(c, 0.6)))
        add!(txt(cr, "# etiquetas de género de MusicBrainz", DIM; px = 30, t0 = next!(c)))
    elseif k == "edad musical"
        w.median_year == 0 && return [txt(cr, "No encontré años de lanzamiento", DIM)]
        add!(txt(cr, "Tu edad musical es"; px = 40, t0 = next!(c)))
        add!(counter(musical_age(w), a; fmtf = string, p = 46, t0 = next!(c, 0.3)))
        add!(txt(cr, Seg[("escuchas como alguien que tenía 17 en ", DIM, false), (string(w.median_year), a, true)];
                 px = 30, t0 = next!(c)))
        add!(vspace(30))
        decs = filter(p -> p.second > 0, w.decades)
        vals = [round(Int, 100share(n, w.dated_listens)) for n in last.(decs)]
        add!(hbars(cr, ["$(d)s" for d in first.(decs)], vals, ["$v%" for v in vals]; accent = a,
                   highlight = argmax(vals), t0 = next!(c, 0.5)))
        y, n = w.top_year
        add!(vspace(14))
        add!(txt(cr, Seg[("# año más escuchado: ", DIM, false), (string(y), FG, true), (" ($(fmt(n)) escuchas)", DIM, false)];
                 px = 32, t0 = next!(c)))
    elseif k == "reloj"
        pk = peak(w)
        add!(txt(cr, "Tu hora pico", DIM; px = 40, t0 = next!(c)))
        add!(pixels(lpad(pk.hour, 2, '0') * ":00", a; p = 40, t0 = next!(c, 0.3)))
        add!(txt(cr, Seg[("y tu día favorito: ", DIM, false), (pk.day, a, true)]; px = 36, t0 = next!(c)))
        add!(vspace(26))
        add!(heatmap_item(w; t0 = next!(c, 1.0)))
        kind = pk.hour < 12 ? "DE MAÑANA" : pk.hour < 19 ? "DE TARDE" : "DE NOCHE"
        add!(txt(cr, Seg[("tipo: ", DIM, false), (kind, a, true)]; px = 36, t0 = next!(c)))
        add!(txt(cr, Seg[("$(round(Int, 100night_share(w)))%", FG, true), (" de tus escuchas entre 22:00 y 05:00", DIM, false)];
                 px = 32, t0 = next!(c)))
    elseif k == "replay"
        rec = record_month(w)
        add!(txt(cr, "Tu año, mes a mes"; px = 44, bold = true, t0 = next!(c)))
        add!(vspace(16))
        add!(hbars(cr, MESES_CORTOS, w.months, fmt.(w.months); accent = a, highlight = rec.index,
                   label_w = 90, value_w = 120, notes = w.month_artist, note_w = 300, row_h = 60,
                   t0 = next!(c, 0.9)))
        add!(vspace(16))
        add!(txt(cr, Seg[("mes más intenso: ", DIM, false), (rec.name, a, true), (" ($(fmt(rec.listens)) escuchas)", DIM, false)];
                 px = 30, t0 = next!(c)))
    elseif k == "mapa"
        isempty(w.countries) && return [txt(cr, "MusicBrainz no tiene el país de tus artistas", DIM)]
        add!(txt(cr, "Tu música viajó desde"; px = 40, t0 = next!(c)))
        add!(counter(length(w.countries), a; fmtf = string, p = 40, t0 = next!(c, 0.3)))
        add!(txt(cr, "países", FG; bold = true, px = 46, t0 = next!(c)))
        add!(vspace(26))
        total = sum(x[2] for x in w.countries)
        top8 = first(w.countries, 8)
        vals = [round(Int, 100share(x[2], total)) for x in top8]
        add!(hbars(cr, [x[1] for x in top8], vals, ["$v%" for v in vals]; accent = a, label_w = 260, value_w = 110,
                   notes = ["$(x[3]) art." for x in top8], note_w = 150, t0 = next!(c, 0.6)))
        add!(vspace(14))
        w.home_listens > 0 && add!(txt(cr, Seg[("hecho en $(w.home): ", DIM, false), ("$(fmt(w.home_listens)) escuchas", FG, true),
                                              (" de $(w.home_artists) artistas", DIM, false)]; px = 32, t0 = next!(c)))
    elseif k == "hitos"
        add!(txt(cr, "Hitos del año"; bold = true, px = 50, t0 = next!(c)))
        add!(vspace(20))
        rows = [(w.listens, "escuchas", YELLOW), (w.n_artists, "artistas", PURPLE), (w.n_tracks, "canciones", GREEN),
                (w.n_albums, "álbumes", ORANGE), (length(w.countries), "países", CYAN), (length(w.genres), "géneros", BLUE)]
        for (n, label, col) in rows
            t0 = next!(c, 0.15)
            add!(Item(100, (cr, y, t) -> begin
                p = prog(t, t0, 0.5)
                p <= 0 && return
                s = fmt(round(Int, n * prog(t, t0, 1.2)))
                sw = tsize(cr, s, 76; bold = true)[1]
                tdraw(cr, X0 + 430 - sw, y + 12(1 - p), s, col, 76; bold = true, alpha = p)
                tdraw(cr, X0 + 470, y + 22 + 12(1 - p), label, FG, 44; alpha = p)
            end))
        end
        add!(vspace(26))
        add!(txt(cr, w.previous === nothing ? Seg[("sin historial de $(w.year - 1): ", DIM, false), ("todo fue nuevo", YELLOW, true)] :
                     Seg[("artistas nuevos: ", DIM, false), (fmt(w.new_artists), YELLOW, true)]; px = 30, t0 = next!(c)))
        add!(txt(cr, Seg[("tu top 10 de artistas = ", DIM, false), ("$(round(Int, 100top10_share(w)))%", FG, true),
                         (" de tu año", DIM, false)]; px = 30, t0 = next!(c)))
        add!(txt(cr, Seg[("mes récord: ", DIM, false), (record_month(w).name, FG, true)]; px = 30, t0 = next!(c)))
    elseif k == "whoami"
        title, detail, badges = personality(w)
        add!(txt(cr, "Eres…", DIM; px = 42, t0 = next!(c)))
        words = split(title)
        if XW / size(bitmap(title), 2) >= 16
            add!(pixels(title, a; p = 30, t0 = next!(c, 0.4)))
        elseif length(words) > 1 && all(wd -> XW / size(bitmap(wd), 2) >= 16, words)
            for wd in words
                add!(pixels(wd, a; p = 30, t0 = next!(c, 0.3)))
            end
        else
            px = fit_px(cr, title, XW, 80, 48; bold = true)
            add!(txt(cr, title, a; bold = true, px, t0 = next!(c, 0.4)))
        end
        add!(txt(cr, fit(cr, detail, XW, 30), FG; px = 30, t0 = next!(c)))
        add!(vspace(26))
        for b in badges
            add!(badge(cr, b.title, b.detail; t0 = next!(c, 0.25)))
        end
        add!(txt(cr, "# reglas transparentes, no una caja negra", DIM; px = 30, t0 = next!(c)))
    elseif k == "neofetch"
        pk = peak(w)
        a1 = isempty(w.top_artists) ? "—" : w.top_artists[1].first
        info = [("Uptime", "$(fmt(w.minutes)) min"), ("Packages", "$(fmt(w.n_artists)) artistas"), ("Shell", a1),
                ("DE", isempty(w.genres) ? "—" : w.genres[1].first), ("Kernel", "edad musical $(musical_age(w))"),
                ("Peak", "$(lpad(pk.hour, 2, '0')):00, $(pk.day)")]
        t0 = next!(c, 0.5)
        photo = img_or_none(imgs, "artist:$a1")
        add!(Item(330, (cr, y, t) -> begin
            p = prog(t, t0, 0.5)
            p <= 0 && return
            draw_image!(cr, photo === :none ? nothing : photo, X0, y, 300; radius = 26, alpha = p, label = a1, accent = a)
            ix = X0 + 330
            tdraw(cr, ix, y, fit(cr, "$(w.user)@listenbrainz", XW - 330, 30; bold = true), a, 30; bold = true, alpha = p)
            rgb!(cr, DIM, p)
            C.rectangle(cr, ix, y + 46, XW - 330, 2)
            C.fill(cr)
            for (j, (key, val)) in enumerate(info)
                q = prog(t, t0 + 0.08j, 0.4)
                kw = tsize(cr, key * ": ", 30; bold = true)[1]
                tdraw(cr, ix, y + 24 + 40j, key * ":", a, 30; bold = true, alpha = q)
                tdraw(cr, ix + kw, y + 24 + 40j, fit(cr, val, XW - 330 - kw, 30), FG, 30; alpha = q)
            end
        end))
        t1 = next!(c, 0.4)
        add!(Item(50, (cr, y, t) -> begin
            for (j, col) in enumerate(PALETTE)
                p = prog(t, t1 + 0.05j, 0.3)
                rgb!(cr, col, p)
                C.rectangle(cr, X0 + (j - 1) * XW / 8, y, XW / 8, 24)
                C.fill(cr)
            end
        end))
        arts = [n for (n, _) in first(w.top_artists, 5)]
        trks = [x[1] for x in first(w.top_tracks, 5)]
        left = mini_list(cr, "TOP ARTISTAS", PURPLE, arts, [img_or_none(imgs, "artist:$n") for n in arts]; t0 = next!(c, 0.3))
        right = mini_list(cr, "TOP CANCIONES", GREEN, trks,
                          [img_or_none(imgs, "track:$(x[1])|$(x[2])") for x in first(w.top_tracks, 5)]; t0 = next!(c, 0.3))
        add!(columns(cr, left, right))
        add!(vspace(10))
        t2 = next!(c)
        g = isempty(w.genres) ? "—" : w.genres[1].first
        add!(Item(100, (cr, y, t) -> begin
            p = prog(t, t2, 0.5)
            p <= 0 && return
            tdraw(cr, X0, y, "MINUTOS", a, 32; bold = true, alpha = p)
            tdraw(cr, X0, y + 40, "~" * fmt(w.minutes), FG, 40; bold = true, alpha = p)
            tdraw(cr, X0 + XW / 2 + 12, y, "GÉNERO", YELLOW, 32; bold = true, alpha = p)
            tdraw(cr, X0 + XW / 2 + 12, y + 40, fit(cr, g, XW / 2 - 12, 40; bold = true), FG, 40; bold = true, alpha = p)
        end))
        add!(txt(cr, "listenbrainz.org/user/$(w.user)", DIM; px = 32, t0 = next!(c)))
    end
    items
end

# --- marco y cuadro completo ----------------------------------------------------

struct Frame
    W::Int
    H::Int
    k::Float64
    H0::Float64
    head::Item
    items::Vector{Item}
    fitscale::Float64
    top::Float64
    content_y::Float64
    gap::Float64
end

function prepare(cr, w::Wrapped, i, imgs; formato = "historia", escala = 1)
    haskey(FORMATOS, formato) || error("formato desconocido: $formato (usa historia, post o cuadrado)")
    W0, H0 = FORMATOS[formato]
    s = SLIDES[i]
    parts = split(w.user, r"[^A-Za-z0-9]"; keepempty = false)
    short = lowercase(isempty(parts) ? w.user : parts[1])
    head = typed(cr, Seg[(short, GREEN, true), ("@", DIM, false), ("lb", GREEN, true), (":", DIM, false),
                         ("~/wrapped", BLUE, true), ("\$ ", FG, false), (slide_command(w, s), FG, false)]; px = 32)
    items = scene(cr, w, i, imgs)
    wy, tb, sb = 74.0, 62.0, 58.0
    wh = H0 - wy - 60
    top = wy + tb + 34
    bottom = wy + wh - sb - 36
    ctop = top + head.h + 20
    total = sum(it.h for it in items; init = 0.0)
    avail = bottom - ctop
    f = total > avail ? avail / total : 1.0
    gap = f < 1 ? 0.0 : min(36.0, 0.5 * (avail - total) / max(length(items) - 1, 1))
    used = total * f + gap * (length(items) - 1)
    cy = ctop + max(0, (avail - used) * 0.42)
    Frame(round(Int, W0 * escala), round(Int, H0 * escala), escala, H0, head, items, f, top, cy, gap)
end

function draw_frame!(cr, w::Wrapped, i, fr::Frame, t)
    s = SLIDES[i]
    a = s.accent
    W0, H0 = 1080.0, fr.H0
    C.save(cr)
    C.scale(cr, fr.k, fr.k)

    bg = C.pattern_create_linear(0, 0, 0, H0)
    C.pattern_add_color_stop_rgb(bg, 0, (BG_TOP ./ 255)...)
    C.pattern_add_color_stop_rgb(bg, 1, (BG_BOTTOM ./ 255)...)
    C.set_source(cr, bg)
    C.paint(cr)
    glow = C.pattern_create_radial(W0 * 0.2, 0, 0, W0 * 0.2, 0, W0 * 0.9)
    C.pattern_add_color_stop_rgba(glow, 0, (a ./ 255)..., 0.16)
    C.pattern_add_color_stop_rgba(glow, 1, (a ./ 255)..., 0.0)
    C.set_source(cr, glow)
    C.paint(cr)

    tdraw(cr, 38, 26, "// $(w.user) · wrapped $(w.year)", DIM, 24)
    num = lpad(i, 2, '0') * "/" * string(length(SLIDES))
    tdraw(cr, W0 - 38 - tsize(cr, num, 24)[1], 26, num, DIM, 24)

    wx, wy, ww = 34.0, 74.0, W0 - 68
    wh = H0 - wy - 60
    tb, sb = 62.0, 58.0
    for (grow, alpha) in ((14, 0.10), (7, 0.18))
        rounded!(cr, wx - grow / 2, wy - grow / 4, ww + grow, wh + grow, 18 + grow / 2)
        C.set_source_rgba(cr, 0, 0, 0, alpha)
        C.fill(cr)
    end
    rounded!(cr, wx, wy, ww, wh, 18)
    rgb!(cr, BG_WINDOW)
    C.fill_preserve(cr)
    C.save(cr)
    C.clip(cr)
    C.rectangle(cr, wx, wy, ww, tb)
    rgb!(cr, BG_TITLE)
    C.fill(cr)
    C.rectangle(cr, wx, wy + wh - sb, ww, sb)
    rgb!(cr, BG_STATUS)
    C.fill(cr)
    C.restore(cr)
    rounded!(cr, wx, wy, ww, wh, 18)
    rgb!(cr, a, 0.85)
    C.set_line_width(cr, 1.5)
    C.stroke(cr)
    for (j, col) in enumerate((RED, YELLOW, GREEN))
        C.new_sub_path(cr)
        C.arc(cr, wx + 34 + 32(j - 1), wy + tb / 2, 9, 0, 2π)
        rgb!(cr, col)
        C.fill(cr)
    end
    title = fit(cr, slide_title(w, s), ww - 220, 24)
    tw = tsize(cr, title, 24)[1]
    tdraw(cr, wx + (ww - tw) / 2 + 40, wy + tb / 2 - 15, title, DIM, 24)

    sy = wy + wh - sb
    cw = tsize(cr, "wrapped", 24; bold = true)[1] + 28
    rounded!(cr, wx + 16, sy + 12, cw, sb - 24, 5)
    rgb!(cr, a)
    C.fill(cr)
    tdraw(cr, wx + 30, sy + sb / 2 - 15, "wrapped", BG_WINDOW, 24; bold = true)
    tdraw(cr, wx + 16 + cw + 22, sy + sb / 2 - 15, s.key, FG, 24)
    st = status_text(w)
    tdraw(cr, wx + ww - 34 - tsize(cr, st, 24)[1], sy + sb / 2 - 15, st, DIM, 24)

    fr.head.draw(cr, fr.top, t)
    C.save(cr)
    C.translate(cr, W0 / 2, fr.content_y)
    C.scale(cr, fr.fitscale, fr.fitscale)
    C.translate(cr, -W0 / 2, 0)
    y = 0.0
    for it in fr.items
        it.draw(cr, y, t)
        y += it.h + fr.gap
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
function render_png(w::Wrapped, i, path; formato = "historia", escala = 1, imgs = Dict{String,Any}())
    W0, H0 = get(FORMATOS, formato, (0, 0))
    W0 == 0 && error("formato desconocido: $formato (usa historia, post o cuadrado)")
    _, surf, cr = new_canvas(round(Int, W0 * escala), round(Int, H0 * escala))
    fr = prepare(cr, w, i, imgs; formato, escala)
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
    with_color() do
        map(eachindex(SLIDES)) do i
            log("dibujando $(ARCHIVOS[i]).png ($i/$(length(SLIDES)))")
            render_png(w, i, joinpath(dir, ARCHIVOS[i] * ".png"); formato, escala, imgs)
        end
    end
end

ffmpeg_cmd(W, H, out) = `$(FFMPEG_jll.ffmpeg()) -loglevel error -y -f rawvideo -pix_fmt bgra -s $(W)x$(H) -r $FPS -i -
                         -c:v libx264 -preset medium -crf 18 -pix_fmt yuv420p -movflags +faststart $out`

"""
    export_video(w, dir; formato="historia", duracion=5, imgs=nothing) -> Vector{String}

Un MP4 animado por diapositiva (para historias) y `00-completo.mp4` con todas seguidas
(para un reel). 30 cuadros por segundo, H.264.
"""
function export_video(w::Wrapped, dir; formato = "historia", duracion = DURACION, imgs = nothing,
                      log = msg -> nothing)
    imgs = imgs === nothing ? load_images(w; log) : imgs
    W0, H0 = get(FORMATOS, formato, (0, 0))
    W0 == 0 && error("formato desconocido: $formato (usa historia, post o cuadrado)")
    mkpath(dir)
    buf, surf, cr = new_canvas(W0, H0)
    files = String[]
    full = joinpath(dir, "00-completo.mp4")
    with_color() do
        open(ffmpeg_cmd(W0, H0, full), "w") do all
            for i in eachindex(SLIDES)
                fr = prepare(cr, w, i, imgs; formato)
                out = joinpath(dir, ARCHIVOS[i] * ".mp4")
                n = round(Int, duracion * FPS)
                open(ffmpeg_cmd(W0, H0, out), "w") do one
                    for f in 0:n-1
                        f % FPS == 0 && log("animando $(ARCHIVOS[i]).mp4 ($i/$(length(SLIDES))) $(f ÷ FPS + 1)/$(ceil(Int, duracion)) s")
                        draw_frame!(cr, w, i, fr, f / FPS)
                        flush_surface(surf)
                        write(one, buf)
                        write(all, buf)
                    end
                end
                push!(files, out)
            end
        end
    end
    pushfirst!(files, full)
end
