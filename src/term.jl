const RGB = NTuple{3,Int}

const FG = (232, 230, 225)
const DIM = (122, 122, 118)
const MUTED = (70, 70, 66)
const SHADOW = (40, 40, 38)
const BG_CELL = (36, 36, 34)
const GREEN = (132, 196, 96)
const PURPLE = (178, 132, 224)
const BLUE = (96, 150, 230)
const CYAN = (86, 188, 206)
const YELLOW = (232, 180, 64)
const ORANGE = (236, 124, 56)
const RED = (226, 72, 64)
const PALETTE = [RED, GREEN, YELLOW, BLUE, PURPLE, CYAN, ORANGE, FG]
const USE_COLOR = Ref(true)
const IDIOMA = Ref(:es)

"""El texto en el idioma activo (`--idioma es` o `--idioma en`)."""
L(es, en) = IDIOMA[] == :en ? en : es

function paint(s, c::RGB; bold = false)
    USE_COLOR[] || return string(s)
    b = bold ? "\e[1m" : ""
    "$b\e[38;2;$(c[1]);$(c[2]);$(c[3])m$(s)\e[0m"
end
bold(s, c = FG) = paint(s, c; bold = true)
dim(s) = paint(s, DIM)
block(c::RGB, n = 2) = USE_COLOR[] ? "\e[38;2;$(c[1]);$(c[2]);$(c[3])m$("█"^n)\e[0m" : "#"^n

const ANSI_RE = r"\e\[[0-9;]*m"
vwidth(s) = textwidth(replace(s, ANSI_RE => ""))

function truncate(s, n)
    textwidth(s) <= n && return s
    out = IOBuffer()
    w = 0
    for c in s
        w + textwidth(c) > n - 1 && break
        print(out, c)
        w += textwidth(c)
    end
    String(take!(out)) * "…"
end

rpad_v(s, n) = s * " "^max(0, n - vwidth(s))
lpad_v(s, n) = " "^max(0, n - vwidth(s)) * s
center_v(s, n) = " "^max(0, (n - vwidth(s)) ÷ 2) * s

"""
    plot_lines(p) -> Vector{String}

Convierte un gráfico de UnicodePlots en renglones, sin los renglones vacíos
de arriba y abajo.
"""
function plot_lines(p)
    lines = split(string(p; color = USE_COLOR[]), '\n')
    while !isempty(lines) && isempty(strip(replace(lines[1], ANSI_RE => "")))
        popfirst!(lines)
    end
    while !isempty(lines) && isempty(strip(replace(lines[end], ANSI_RE => "")))
        pop!(lines)
    end
    String.(lines)
end

