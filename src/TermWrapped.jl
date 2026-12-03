"""
    TermWrapped

Tu año en música desde ListenBrainz, en la terminal. Las gráficas usan
UnicodePlots; los datos vienen de la API pública de ListenBrainz y los
metadatos (géneros, país, año) de MusicBrainz a través de ella.
"""
module TermWrapped

using Dates
using HTTP
using JSON
using REPL
using UnicodePlots
import Cairo as C
import ColorTypes
import FFMPEG_jll
import JpegTurbo
import PNGFiles

export main, build, compute, render_slide, render_png, export_png, export_video, load_images, demo_data, Wrapped

include("api.jl")
include("term.jl")
include("font.jl")
include("stats.jl")
include("slides.jl")
include("demo.jl")
include("images.jl")
include("png.jl")
include("app.jl")

end
