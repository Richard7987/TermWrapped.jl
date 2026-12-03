const AYUDA = """
uso: wrapped USUARIO [AÑO] [opciones]

Tu año en música desde ListenBrainz, dibujado en la terminal.

opciones:
  --tz HORAS        zona horaria respecto a UTC (por omisión, la del sistema)
  --pais NOMBRE     tu país, para contar lo "hecho en" casa (ej. México, Argentina)
  --todo            imprime todas las pantallas seguidas y termina
  --pantalla N      imprime solo la pantalla N
  --exportar RUTA   guarda todas las pantallas (con color) en un archivo
  --png CARPETA     guarda las pantallas como imágenes PNG para Instagram
  --formato F       historia (1080×1920, por omisión), post (1080×1350) o cuadrado (1080×1080)
  --escala N        multiplica la resolución (2 = 2160 px de ancho)
  --video CARPETA   un MP4 animado por pantalla y 00-completo.mp4 con todas
  --duracion S      segundos por pantalla en el video (por omisión: 5)
  --ancho N         ancho de la ventana (por omisión, el de la terminal, máx. 100)
  --sin-color       sin colores ANSI
  --actualizar      ignora la caché y vuelve a descargar
  --demo            datos inventados, sin internet
  --idioma es|en    idioma de las pantallas (por omisión, el del sistema)

teclas: → / l / espacio / enter = siguiente · ← / h = anterior
        inicio / g = primera · fin / G = última · e = exportar texto
        i = exportar imágenes PNG · q = salir
"""

const HELP = """
usage: wrapped USER [YEAR] [options]

Your year in music from ListenBrainz, drawn in the terminal.

options:
  --tz HOURS        time zone offset from UTC (default: the system's)
  --country NAME    your country, to count what is "made in" home (e.g. Mexico, Germany)
  --all             print every screen and exit
  --screen N        print only screen N
  --export PATH     save every screen (with color) to a file
  --png DIR         save the screens as PNG images for Instagram
  --format F        story (1080×1920, default), post (1080×1350) or square (1080×1080)
  --scale N         multiply the resolution (2 = 2160 px wide)
  --video DIR       one animated MP4 per screen plus 00-completo.mp4 with all of them
  --duration S      seconds per screen in the video (default: 5)
  --width N         window width (default: the terminal's, max. 100)
  --no-color        no ANSI colors
  --refresh         ignore the cache and download again
  --demo            made-up data, no internet
  --lang es|en      language of the screens (default: the system's)

keys: → / l / space / enter = next · ← / h = previous
      home / g = first · end / G = last · e = export text
      i = export PNG images · q = quit
"""

ayuda() = L(AYUDA, HELP)

const ALIAS = Dict("--country" => "--pais", "--lang" => "--idioma", "--all" => "--todo", "--screen" => "--pantalla",
                   "--export" => "--exportar", "--width" => "--ancho", "--format" => "--formato", "--scale" => "--escala",
                   "--duration" => "--duracion", "--no-color" => "--sin-color", "--refresh" => "--actualizar")
const FORMATO_ALIAS = Dict("story" => "historia", "square" => "cuadrado")

idioma_sistema() = startswith(get(ENV, "LANG", ""), "es") ? :es : :en

system_tz() = round(Int, Dates.value(Dates.now() - Dates.now(Dates.UTC)) / 3_600_000)

function parse_args(args)
    opts = Dict{String,Any}("tz" => system_tz(), "pais" => "", "year" => year(today()), "idioma" => string(idioma_sistema()))
    pos = String[]
    i = 1
    while i <= length(args)
        a = get(ALIAS, args[i], args[i])
        if a in ("-h", "--ayuda", "--help")
            opts["ayuda"] = true
        elseif a in ("--todo", "--sin-color", "--actualizar", "--demo")
            opts[a[3:end]] = true
        elseif a in ("--tz", "--pais", "--pantalla", "--exportar", "--ancho", "--png", "--formato", "--escala", "--video",
                     "--duracion", "--idioma")
            i == length(args) && error(L("falta el valor de $(args[i])", "missing value for $(args[i])"))
            opts[a[3:end]] = args[i+1]
            i += 1
        elseif startswith(a, "--")
            error(L("opción desconocida: $a", "unknown option: $a"))
        else
            push!(pos, a)
        end
        i += 1
    end
    tz = opts["tz"]
    opts["tz"] = tz isa AbstractString ? parse(Int, tz) : tz
    length(pos) >= 1 && (opts["user"] = pos[1])
    length(pos) >= 2 && (opts["year"] = parse(Int, pos[2]))
    opts["idioma"] in ("es", "en") || error(L("idioma desconocido: $(opts["idioma"]) (usa es o en)",
                                              "unknown language: $(opts["idioma"]) (use es or en)"))
    haskey(opts, "formato") && (opts["formato"] = get(FORMATO_ALIAS, opts["formato"], opts["formato"]))
    opts
end

"""
    build(user, year; tz, home, refresh, log) -> Wrapped

Descarga lo necesario y calcula el wrapped de `user` en `year`.
"""
function build(user, year; tz = system_tz(), home = "", refresh = false, log = msg -> nothing)
    listens, meta = load_year(user, year; tz, refresh, log)
    isempty(listens) && error(L("$user no tiene escuchas en $year", "$user has no listens in $year"))
    t0 = round(Int, datetime2unix(DateTime(year, 1, 1))) - 3600tz
    previous = nothing
    if has_listens_before(user, t0)
        log(L("comparando con $(year - 1)", "comparing with $(year - 1)"))
        prev, _ = load_year(user, year - 1; tz, refresh, log, metadata = false)
        previous = isempty(prev) ? nothing : Set(l.artist for l in prev)
    end
    compute(listens, meta; user, year, tz, home, previous)
end

function export_all(w::Wrapped, path; width)
    open(path, "w") do io
        for i in eachindex(SLIDES)
            println(io, render_slide(w, i; width))
            println(io)
        end
    end
    path
end

function read_key(io)
    b = read(io, UInt8)
    b == 0x1b || return Char(b)
    bytesavailable(io) == 0 && return :esc
    read(io, UInt8) == UInt8('[') || return :esc
    c = read(io, UInt8)
    c == UInt8('C') && return :right
    c == UInt8('D') && return :left
    c == UInt8('H') && return :home
    c == UInt8('F') && return :end
    if UInt8('0') <= c <= UInt8('9')
        rest = read(io, UInt8)
        c == UInt8('1') && rest == UInt8('~') && return :home
        c == UInt8('4') && rest == UInt8('~') && return :end
    end
    :unknown
end

function interactive(w::Wrapped; width_opt = nothing, formato = "historia", escala = 1)
    term = REPL.Terminals.TTYTerminal(get(ENV, "TERM", "xterm"), stdin, stdout, stderr)
    REPL.Terminals.raw!(term, true)
    print("\e[?1049h\e[?25l")
    i = 1
    msg = ""
    try
        while true
            rows, cols = displaysize(stdout)
            width = width_opt === nothing ? clamp(cols, 40, 100) : width_opt
            print("\e[H\e[2J")
            print(replace(render_slide(w, i; width, height = rows - 3), "\n" => "\r\n"))
            hint = isempty(msg) ? L("←/→ navegar · e texto · i imágenes · q salir", "←/→ move · e text · i images · q quit") : msg
            print("\r\n", dim(" " * hint))
            msg = ""
            k = read_key(stdin)
            if k in (:right, 'l', ' ', '\r', '\n', 'n', 'j')
                i = min(i + 1, length(SLIDES))
            elseif k in (:left, 'h', 'p', 'k', '\x7f')
                i = max(i - 1, 1)
            elseif k in (:home, 'g')
                i = 1
            elseif k in (:end, 'G')
                i = length(SLIDES)
            elseif k == 'e'
                path = abspath("wrapped-$(w.user)-$(w.year).txt")
                export_all(w, path; width)
                msg = L("guardado en $path  (míralo con: less -R)", "saved to $path  (view it with: less -R)")
            elseif k == 'i'
                dir = abspath("wrapped-$(w.user)-$(w.year)")
                print("\r\n", dim(L(" dibujando imágenes…", " drawing images…")))
                export_png(w, dir; formato, escala)
                msg = L("$(length(SLIDES)) imágenes en $dir", "$(length(SLIDES)) images in $dir")
            elseif k in ('q', 'Q', :esc, '\x03', '\x04')
                break
            end
        end
    finally
        print("\e[?25h\e[?1049l")
        REPL.Terminals.raw!(term, false)
    end
end

"""
    main(args=ARGS)

Punto de entrada de la línea de comandos. Ver `TermWrapped.AYUDA`.
"""
function (@main)(args = ARGS)
    IDIOMA[] = idioma_sistema()
    opts = try
        parse_args(args)
    catch e
        println(stderr, "error: ", sprint(showerror, e), "\n\n", ayuda())
        return 2
    end
    IDIOMA[] = Symbol(opts["idioma"])
    if get(opts, "ayuda", false) || (!haskey(opts, "user") && !get(opts, "demo", false))
        print(ayuda())
        return get(opts, "ayuda", false) ? 0 : 2
    end
    get(opts, "sin-color", false) && (USE_COLOR[] = false)
    yr = opts["year"]
    tz = opts["tz"]
    log = msg -> (print(stderr, "\r\e[2K", dim("· " * msg)); flush(stderr))

    w = try
        if get(opts, "demo", false)
            listens, meta = demo_data(yr)
            compute(listens, meta; user = get(opts, "user", "demo"), year = yr, tz, home = opts["pais"])
        else
            build(opts["user"], yr; tz, home = opts["pais"], refresh = get(opts, "actualizar", false), log)
        end
    catch e
        e isa InterruptException && return 130
        println(stderr, "\rerror: ", sprint(showerror, e))
        return 1
    end
    print(stderr, "\r\e[2K")

    cols = displaysize(stdout)[2]
    width = haskey(opts, "ancho") ? parse(Int, opts["ancho"]) : clamp(cols, 40, 100)
    formato = get(opts, "formato", "historia")
    escala = parse(Float64, get(opts, "escala", "1"))
    if haskey(opts, "video")
        files = export_video(w, opts["video"]; formato, log,
                             duracion = parse(Float64, get(opts, "duracion", string(DURACION))))
        print(stderr, "\r\e[2K")
        println(length(files), L(" videos en ", " videos in "), abspath(opts["video"]))
    elseif haskey(opts, "png")
        files = export_png(w, opts["png"]; formato, escala, log)
        print(stderr, "\r\e[2K")
        println(length(files), L(" imágenes en ", " images in "), abspath(opts["png"]))
    elseif haskey(opts, "exportar")
        println(L("guardado en ", "saved to "), export_all(w, opts["exportar"]; width))
    elseif haskey(opts, "pantalla")
        println(render_slide(w, clamp(parse(Int, opts["pantalla"]), 1, length(SLIDES)); width))
    elseif get(opts, "todo", false) || !isa(stdin, Base.TTY) || !isa(stdout, Base.TTY)
        for i in eachindex(SLIDES)
            println(render_slide(w, i; width), "\n")
        end
    else
        interactive(w; width_opt = haskey(opts, "ancho") ? width : nothing, formato, escala)
    end
    0
end
