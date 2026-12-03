const FORMATOS = Dict("historia" => (1080, 1920), "post" => (1080, 1350), "cuadrado" => (1080, 1080))
const FUENTE = "JetBrainsMono Nerd Font Mono, JetBrains Mono, DejaVu Sans Mono, monospace"
const ARCHIVOS = ["01-inicio", "02-minutos", "03-artistas", "04-canciones", "05-albumes", "06-generos",
                  "07-edad", "08-reloj", "09-mes-a-mes", "10-mapa", "11-hitos", "12-personalidad", "13-resumen"]

const BG_WINDOW = (26, 27, 38)
const BG_TITLE = (22, 22, 30)
const BG_STATUS = (36, 40, 59)
const BG_TOP = (19, 20, 29)
const BG_BOTTOM = (10, 11, 15)

struct Cell
    ch::Char
    fg::RGB
    bg::Union{Nothing,RGB}
    bold::Bool
end

function ansi256(n)
    n == 8 && return DIM
    n < 16 && return n == 0 ? (0, 0, 0) : FG
    FG
end

"""Separa un renglón con códigos ANSI en celdas con su color."""
function cells(line)
    out = Cell[]
    fg, bg, b = FG, nothing, false
    i = firstindex(line)
    while i <= lastindex(line)
        c = line[i]
        if c == '\e' && i < lastindex(line) && line[nextind(line, i)] == '['
            j = findnext('m', line, i)
            j === nothing && break
            codes = [parse(Int, x) for x in split(line[nextind(line, i, 2):prevind(line, j)], ';') if !isempty(x)]
            isempty(codes) && (codes = [0])
            k = 1
            while k <= length(codes)
                x = codes[k]
                if x == 0
                    fg, bg, b = FG, nothing, false
                elseif x == 1
                    b = true
                elseif x == 22
                    b = false
                elseif x in (38, 48) && k + 1 <= length(codes)
                    col, step = codes[k+1] == 2 ? ((codes[k+2], codes[k+3], codes[k+4]), 4) : (ansi256(codes[k+2]), 2)
                    x == 38 ? (fg = col) : (bg = col)
                    k += step
                elseif x == 39
                    fg = FG
                elseif x == 49
                    bg = nothing
                end
                k += 1
            end
            i = nextind(line, j)
        else
            push!(out, Cell(c, fg, bg, b))
            i = nextind(line, i)
        end
    end
    out
end

rgb!(cr, c::RGB, a = 1.0) = C.set_source_rgba(cr, c[1] / 255, c[2] / 255, c[3] / 255, a)

function rounded!(cr, x, y, w, h, r)
    C.new_sub_path(cr)
    C.arc(cr, x + w - r, y + r, r, -π / 2, 0)
    C.arc(cr, x + w - r, y + h - r, r, 0, π / 2)
    C.arc(cr, x + r, y + h - r, r, π / 2, π)
    C.arc(cr, x + r, y + r, r, π, 3π / 2)
    C.close_path(cr)
end

function font!(cr, px; bold = false)
    C.set_font_face(cr, "$FUENTE $(bold ? "Bold " : "")$(round(px; digits = 2))px")
end

function png_label!(cr, x, y, s, color, px; bold = false, halign = "left")
    font!(cr, px; bold)
    rgb!(cr, color)
    C.text(cr, x, y, s; halign, valign = "top")
end

const BOX = Dict('─' => (1, 1, 0, 0), '│' => (0, 0, 1, 1), '┌' => (0, 1, 0, 1), '┐' => (1, 0, 0, 1),
                 '└' => (0, 1, 1, 0), '┘' => (1, 0, 1, 0), '╭' => (0, 1, 0, 1), '╮' => (1, 0, 0, 1),
                 '╰' => (0, 1, 1, 0), '╯' => (1, 0, 1, 0), '├' => (0, 1, 1, 1), '┤' => (1, 0, 1, 1))

"""Dibuja bloques y líneas de caja como figuras para que la cuadrícula no tenga huecos."""
function shape!(cr, c::Cell, x, y, cw, lh)
    rgb!(cr, c.fg)
    e = 0.6
    if c.ch == '█'
        gap = 0.09lh
        C.rectangle(cr, x - e, y + gap, cw + 2e, lh - 2gap)
    elseif c.ch == '▀'
        C.rectangle(cr, x - e, y - e, cw + 2e, lh / 2 + e)
    elseif c.ch == '▄'
        C.rectangle(cr, x - e, y + lh / 2, cw + 2e, lh / 2 + e)
    elseif haskey(BOX, c.ch) || c.ch in ('╱', '╲')
        C.set_line_width(cr, max(1.5, cw / 9))
        mx, my = x + cw / 2, y + lh / 2
        if c.ch == '╱'
            C.move_to(cr, x, y + lh); C.line_to(cr, x + cw, y)
        elseif c.ch == '╲'
            C.move_to(cr, x, y); C.line_to(cr, x + cw, y + lh)
        else
            l, r, u, d = BOX[c.ch]
            l == 1 && (C.move_to(cr, x, my); C.line_to(cr, mx, my))
            r == 1 && (C.move_to(cr, mx, my); C.line_to(cr, x + cw, my))
            u == 1 && (C.move_to(cr, mx, y); C.line_to(cr, mx, my))
            d == 1 && (C.move_to(cr, mx, my); C.line_to(cr, mx, y + lh))
        end
        C.stroke(cr)
        return
    else
        return false
    end
    C.fill(cr)
end

isshape(ch) = ch in ('█', '▀', '▄', '╱', '╲') || haskey(BOX, ch)

"""
Dibuja un renglón. Con `shadows=true` solo dibuja la sombra de las letras gigantes,
recorrida hacia arriba e izquierda para que quede a un tercio de píxel.
"""
function draw_line!(cr, line, x0, y, cw, lh, px; shadows = false)
    cs = cells(line)
    col = 0
    i = 1
    while i <= length(cs)
        c = cs[i]
        if c.bg !== nothing
            rgb!(cr, c.bg)
            C.rectangle(cr, x0 + col * cw, y, cw * textwidth(c.ch), lh)
            C.fill(cr)
        end
        if shadows || c.fg == SHADOW
            shadows && c.fg == SHADOW && c.ch == '█' && shape!(cr, c, x0 + (col - 1.3) * cw, y - 0.65lh, cw, lh)
            col += textwidth(c.ch)
            i += 1
            continue
        end
        if isshape(c.ch)
            shape!(cr, c, x0 + col * cw, y, cw, lh)
            col += 1
            i += 1
            continue
        end
        j = i
        run = IOBuffer()
        while j <= length(cs) && !isshape(cs[j].ch) && cs[j].fg == c.fg && cs[j].bold == c.bold && cs[j].bg == c.bg
            print(run, cs[j].ch)
            j += 1
        end
        s = String(take!(run))
        if !isempty(strip(s))
            png_label!(cr, x0 + col * cw, y + (lh - px * 1.32) / 2, s, c.fg, px; bold = c.bold)
        end
        col += textwidth(s)
        i = j
    end
end

"""
    render_png(w, i, path; formato="historia", escala=1, cols=52)

Guarda la diapositiva `i` como PNG listo para Instagram: `historia` 1080×1920,
`post` 1080×1350 o `cuadrado` 1080×1080. `escala=2` duplica la resolución.
"""
function render_png(w::Wrapped, i, path; formato = "historia", escala = 1, cols = 52)
    haskey(FORMATOS, formato) || error("formato desconocido: $formato (usa historia, post o cuadrado)")
    W0, H0 = FORMATOS[formato]
    k = escala
    W, H = round(Int, W0 * k), round(Int, H0 * k)
    s = SLIDES[i]
    a = s.accent

    surf = C.CairoARGBSurface(W, H)
    cr = C.CairoContext(surf)

    bg = C.pattern_create_linear(0, 0, 0, H)
    C.pattern_add_color_stop_rgb(bg, 0, (BG_TOP ./ 255)...)
    C.pattern_add_color_stop_rgb(bg, 1, (BG_BOTTOM ./ 255)...)
    C.set_source(cr, bg)
    C.paint(cr)
    glow = C.pattern_create_radial(W * 0.2, 0, 0, W * 0.2, 0, W * 0.9)
    C.pattern_add_color_stop_rgba(glow, 0, (a ./ 255)..., 0.14)
    C.pattern_add_color_stop_rgba(glow, 1, (a ./ 255)..., 0.0)
    C.set_source(cr, glow)
    C.paint(cr)

    small = 22k
    png_label!(cr, 38k, 30k, "// $(w.user) · wrapped $(w.year)", DIM, small)
    png_label!(cr, W - 38k, 30k, lpad(i, 2, '0') * "/" * string(length(SLIDES)), DIM, small; halign = "right")

    wx, wy, ww = 34k, 74k, W - 68k
    wh = H - wy - 60k
    r = 18k
    for (grow, alpha) in ((14k, 0.10), (7k, 0.18))
        rounded!(cr, wx - grow / 2, wy - grow / 4, ww + grow, wh + grow, r + grow / 2)
        C.set_source_rgba(cr, 0, 0, 0, alpha)
        C.fill(cr)
    end
    rounded!(cr, wx, wy, ww, wh, r)
    rgb!(cr, BG_WINDOW)
    C.fill_preserve(cr)
    C.save(cr)
    C.clip(cr)
    tb = 62k
    C.rectangle(cr, wx, wy, ww, tb)
    rgb!(cr, BG_TITLE)
    C.fill(cr)
    sb = 58k
    C.rectangle(cr, wx, wy + wh - sb, ww, sb)
    rgb!(cr, BG_STATUS)
    C.fill(cr)
    C.restore(cr)
    rounded!(cr, wx, wy, ww, wh, r)
    rgb!(cr, a, 0.85)
    C.set_line_width(cr, 1.5k)
    C.stroke(cr)

    for (j, c) in enumerate((RED, YELLOW, GREEN))
        C.arc(cr, wx + (34 + 32 * (j - 1))k, wy + tb / 2, 9k, 0, 2π)
        rgb!(cr, c)
        C.fill(cr)
    end
    png_label!(cr, W / 2 + 20k, wy + tb / 2 - 14k, truncate(slide_title(w, s), 60), DIM, small; halign = "center")

    font!(cr, small; bold = true)
    chip_w = C.textwidth(cr, "wrapped") / 1 + 28k
    sy = wy + wh - sb
    rounded!(cr, wx + 16k, sy + 12k, chip_w, sb - 24k, 4k)
    rgb!(cr, a)
    C.fill(cr)
    png_label!(cr, wx + 30k, sy + sb / 2 - 14k, "wrapped", BG_WINDOW, small; bold = true)
    png_label!(cr, wx + 16k + chip_w + 22k, sy + sb / 2 - 14k, s.key, FG, small)
    png_label!(cr, wx + ww - 34k, sy + sb / 2 - 14k, status_text(w), DIM, small; halign = "right")

    x0 = wx + 38k
    avail_w = ww - 76k
    top = wy + tb + 40k
    bottom = sy - 32k
    font!(cr, 100k)
    adv = C.textwidth(cr, "M"^20) / 20 / 100k
    cw = avail_w / cols
    px = cw / adv
    lh = px * 1.42
    head, content = slide_body(w, i, cols)
    rows = floor(Int, (bottom - top) / lh)
    need = length(head) + length(content) + 1
    if need > rows
        f = (bottom - top) / need / lh
        cw, px, lh = cw * f, px * f, lh * f
    end
    y = top
    for l in head
        draw_line!(cr, l, x0, y, cw, lh, px)
        y += lh
    end
    free = bottom - y - length(content) * lh
    y += max(0, free * 0.42)
    for (j, l) in enumerate(content)
        draw_line!(cr, l, x0, y + (j - 1) * lh, cw, lh, px; shadows = true)
    end
    for l in content
        draw_line!(cr, l, x0, y, cw, lh, px)
        y += lh
    end

    mkpath(dirname(abspath(path)))
    C.write_to_png(surf, path)
    C.finish(surf)
    path
end

"""
    export_png(w, dir; formato="historia", escala=1) -> Vector{String}

Guarda las 13 diapositivas como PNG en `dir`.
"""
function export_png(w::Wrapped, dir; formato = "historia", escala = 1, log = msg -> nothing)
    prev = USE_COLOR[]
    USE_COLOR[] = true
    try
        map(eachindex(SLIDES)) do i
            log("dibujando $(ARCHIVOS[i]).png ($i/$(length(SLIDES)))")
            render_png(w, i, joinpath(dir, ARCHIVOS[i] * ".png"); formato, escala)
        end
    finally
        USE_COLOR[] = prev
    end
end
