# TermWrapped.jl

Tu año en música desde [ListenBrainz](https://listenbrainz.org), en la terminal, en imágenes y en
videos para Instagram.

## Instalar

Necesitas [Julia](https://julialang.org/downloads/) 1.12 o más nueva y una cuenta de ListenBrainz
con escuchas. No hace falta token: los datos son públicos.

```sh
julia -e 'using Pkg; Pkg.Apps.add(url="https://github.com/Richard7987/TermWrapped.jl")'
```

Esto deja el comando `wrapped` en `~/.julia/bin` (agrégalo a tu `PATH`).

## Usar

```sh
wrapped TU_USUARIO                      # año en curso, navega con ← →
wrapped TU_USUARIO 2025 --pais México   # otro año, y cuenta lo "hecho en" tu país
wrapped TU_USUARIO --png imagenes       # PNG 1080×1920 para historias
wrapped TU_USUARIO --video videos       # MP4 animados por pantalla y uno completo
wrapped --demo                          # datos inventados, sin internet
```

`wrapped --ayuda` muestra todas las opciones (`--formato post`, `--tz`, `--escala 2`, …).

## Datos

Escuchas de ListenBrainz; géneros, país, año y portadas de MusicBrainz, Cover Art Archive y
Wikidata. Todo se guarda en `~/.cache/termwrapped/`.

## Desarrollo

```sh
git clone https://github.com/Richard7987/TermWrapped.jl && cd TermWrapped.jl
./bin/wrapped --demo
julia --project=. -e 'using Pkg; Pkg.test()'
```

Licencia MIT.
