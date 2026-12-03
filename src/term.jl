const RGB = NTuple{3,Int}

const FG = (192, 202, 245)
const DIM = (86, 95, 137)
const MUTED = (78, 88, 128)
const SHADOW = (48, 53, 78)
const BG_CELL = (40, 44, 60)
const GREEN = (158, 206, 106)
const PURPLE = (187, 154, 247)
const BLUE = (122, 162, 247)
const CYAN = (125, 207, 255)
const YELLOW = (224, 175, 104)
const ORANGE = (255, 158, 100)
const RED = (247, 118, 142)
const LAVENDER = (192, 202, 245)
const PALETTE = [RED, GREEN, YELLOW, BLUE, PURPLE, CYAN, ORANGE, LAVENDER]

const USE_COLOR = Ref(true)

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
