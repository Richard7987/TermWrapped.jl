# TermWrapped.jl

Tu año en música desde [ListenBrainz](https://listenbrainz.org), dibujado en la terminal con
[UnicodePlots.jl](https://github.com/JuliaPlots/UnicodePlots.jl). Sin Spotify y sin rastreadores.

Son 13 pantallas: inicio, minutos, artistas, canciones, álbumes, géneros, edad musical,
reloj (hora y día), mes a mes, países, hitos, personalidad y un resumen tipo `neofetch`.

## Uso

```sh
julia --project=. -e 'using Pkg; Pkg.instantiate()'   # solo la primera vez
./bin/wrapped Ale.lili 2026
```

| tecla | acción |
| --- | --- |
| `→` `l` `espacio` `enter` | siguiente |
| `←` `h` | anterior |
| `g` / `G` | primera / última |
| `e` | guarda todas las pantallas en `wrapped-USUARIO-AÑO.txt` (míralo con `less -R`) |
| `i` | guarda las 13 pantallas como PNG en `wrapped-USUARIO-AÑO/` |
| `q` | salir |

Opciones:

```
--tz HORAS        zona horaria respecto a UTC (por omisión, la del sistema)
--pais NOMBRE     país para "hecho en …" (por omisión: México)
--todo            imprime todas las pantallas seguidas y termina
--pantalla N      imprime solo la pantalla N
--exportar RUTA   guarda todas las pantallas (con color) en un archivo
--png CARPETA     guarda las 13 pantallas como imágenes PNG para Instagram
--formato F       historia (1080×1920, por omisión), post (1080×1350) o cuadrado (1080×1080)
--escala N        multiplica la resolución (2 = 2160 px de ancho)
--ancho N         ancho de la ventana (por omisión, el de la terminal, máx. 100)
--sin-color       sin colores ANSI
--actualizar      ignora la caché y vuelve a descargar
--demo            datos inventados, sin internet
```

Desde Julia:

```julia
using TermWrapped
w = build("Ale.lili", 2026; tz = -6)
print(render_slide(w, 3; width = 80))
```

## Imágenes y videos para Instagram

```sh
./bin/wrapped Ale.lili 2026 --png mis-imagenes                  # historias, 1080×1920
./bin/wrapped Ale.lili 2026 --png mis-imagenes --formato post   # publicación, 1080×1350
./bin/wrapped Ale.lili 2026 --video mis-videos                  # MP4 animados, 30 cuadros/s
```

Cada pantalla se dibuja con Cairo pensando en el celular: letra grande, contenido centrado,
portadas de los discos (Cover Art Archive) y fotos de los artistas (Wikimedia Commons, vía
Wikidata). Si un artista no tiene foto se usa la portada de su disco más escuchado, y si una
canción no está identificada en MusicBrainz se muestran sus iniciales.

Con `--video` sale un MP4 por pantalla (para historias) y `00-completo.mp4` con las 13 seguidas
(para un reel). En la animación el comando se escribe letra por letra, los números cuentan desde
cero, las barras crecen y los píxeles aparecen en ola. Los PNG son el último cuadro.

Las imágenes descargadas se guardan en `~/.cache/termwrapped/img/`.

## De dónde sale cada número

- **Escuchas**: `GET /1/user/{usuario}/listens`, paginado hacia atrás de 1000 en 1000.
- **Géneros, país y año**: `GET /1/metadata/recording` de ListenBrainz en lotes de 40, que trae
  las etiquetas, el área del artista y el año del lanzamiento de MusicBrainz. Solo cuentan las
  etiquetas que MusicBrainz reconoce como género; a cada escucha le toca su género con más votos.
- **Minutos**: la duración real de cada canción (la que manda el reproductor o la de MusicBrainz).
  Si una canción no tiene duración, cuenta 3.5 minutos, y la pantalla dice qué porcentaje es real.
- **Edad musical**: el año mediano de lanzamiento de lo que escuchaste; es la edad que tendrías
  hoy si ese año hubieras tenido 17.
- **Personalidad**: reglas fijas en `src/stats.jl` (`personality`); cada etiqueta muestra el número
  que la activó.

La caché vive en `~/.cache/termwrapped/`. Un año ya cerrado no se vuelve a descargar; el año en
curso se refresca si la caché tiene más de una hora. Si tienes historial del año anterior, se baja
solo la lista de escuchas (sin metadatos) para contar los artistas nuevos.

## Pruebas

```sh
julia --project=. -e 'using Pkg; Pkg.test()'
```
