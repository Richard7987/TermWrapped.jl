# TermWrapped.jl

Your year in music from [ListenBrainz](https://listenbrainz.org): in the terminal, as images and as
videos for Instagram. In English or Spanish.

<p align="center">
  <img src="docs/wrapped.gif" width="270" alt="Video with every screen">
</p>

![The 13 screens in story format](docs/screens.png)

Made with `wrapped --demo` (made-up data). With a real account, each screen takes its color from
the covers and photos of what you listened to. Full video: [docs/wrapped.mp4](docs/wrapped.mp4).

## Install

You need [Julia](https://julialang.org/downloads/) 1.12 or newer and a ListenBrainz account with
listens. No token needed: the data is public.

```sh
julia -e 'using Pkg; Pkg.Apps.add(url="https://github.com/Richard7987/TermWrapped.jl")'
```

This puts the `wrapped` command in `~/.julia/bin` (add it to your `PATH`).

## Use

```sh
wrapped YOUR_USER                         # current year, move with ← →
wrapped YOUR_USER 2025 --country Mexico   # another year, and count what was "made in" your country
wrapped YOUR_USER --png images            # 1080×1920 PNGs for stories
wrapped YOUR_USER --video videos          # one animated MP4 per screen and a full one
wrapped --demo                            # made-up data, no internet
```

`wrapped --help` lists every option (`--format post`, `--tz`, `--scale 2`, `--lang es`, …).
The language follows `LANG` by default.

## Data

Listens from ListenBrainz; genres, country, year and covers from MusicBrainz, Cover Art Archive
and Wikidata. Everything is cached in `~/.cache/termwrapped/`.

## Español

```sh
wrapped TU_USUARIO --idioma es --pais México
wrapped TU_USUARIO --idioma es --png imagenes
```

`wrapped --idioma es --ayuda` muestra todas las opciones.

## Development

```sh
git clone https://github.com/Richard7987/TermWrapped.jl && cd TermWrapped.jl
./bin/wrapped --demo
julia --project=. -e 'using Pkg; Pkg.test()'
```

MIT license.
