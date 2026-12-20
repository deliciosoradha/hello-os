# Recuperación del trabajo de AGY — mapa de Hello OS

## Estado localizado

AGY dejó la sesión Colab CPU `hello-os-map` con `gdstk`, `matplotlib` y `numpy` instalados (`COLAB_PRESTAGE_OK`). No llegó a subir el paquete de entrada ni a ejecutar `scripts/render_colab_maps.py`.

Artefactos reales localizados:

- `hello_soc` ASAP7 7 nm: `6_final.gds`, reporte y ruteo completos.
- `hello_soc` GT2N 2 nm: `6_final.gds`, reporte y ruteo completos.
- `hk1_top` ASAP7 7 nm: `6_final.gds`, reporte y ruteo completos.
- `hk1_top` GT2N 2 nm: `6_final.gds` completado durante la recuperación (6 564 508 bytes); Docker finalizó.

El heatmap local `artifacts/local/meru_hilbert_qubit_heatmap.png` ya existe y es válido. Las pruebas del renderizador pasan 5/5.

## Finalización

`package_colab_maps.py` valida que estén los cuatro GDSII y genera `/tmp/hello_os_colab_bundle.tar.gz` con hashes SHA-256. Después se ejecuta el render en `hello-os-map` y se descargan:

- `hello_os_7nm_vs_2nm_colab_map.png`
- `hello_os_meru_hilbert_colab_heatmap.png`
- `colab_map_manifest.json`

No se rehacen ni se sobrescriben los GDSII producidos por AGY. El flujo GT2N activo se deja terminar sin detenerlo.

## Heatmap Colab ya completado

`hello_os_meru_hilbert_colab_heatmap.png` fue generado en `hello-os-map` y descargado a `artifacts/colab/`.

- Bytes: 246 798.
- SHA-256: `4bc07162254b8e703c3742c9d66cbaccb057cf14ea02ae0c0c1a0349c6f2c0ef`.
- Hilbert median stride: 1,0; row-major: 8,5.
- Hilbert hotspot segments: 1; row-major: 4.
- Validación visual: tres paneles correctos (heatmap + localidad + capacidad por régimen).

## Trabajo de mapas completado

El render completo terminó en Colab y pasó `verify_colab_outputs.py`:

- `hello_os_7nm_vs_2nm_colab_map.png`: 2700×2808, 2 299 696 bytes; SHA-256 `a382ebb48fc7d27cd4086ef7905cb19b61d18d4cecf884841d65a14a18a70004`.
- `hello_os_meru_hilbert_colab_heatmap.png`: 2970×1044, 246 798 bytes; SHA-256 `4bc07162254b8e703c3742c9d66cbaccb057cf14ea02ae0c0c1a0349c6f2c0ef`.
- `colab_map_manifest.json`: cuatro GDSII verificados con los mismos hashes que los artefactos locales.

Los cuatro diseños tienen DRC 0. `hk1_top` conserva WNS/TNS de setup negativos en ambos PDK; DRC 0 y GDSII generado no equivalen a timing closure. Esa optimización es un trabajo distinto del mapa solicitado.
