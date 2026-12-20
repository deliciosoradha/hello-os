# Mapas Colab — Hello OS / HK-1

Resultado de recuperar y terminar el trabajo de AGY en la sesión CPU `hello-os-map`.

## Archivos

- `hello_os_7nm_vs_2nm_colab_map.png`: comparativo GDSII a escala de `hello_soc` y `hk1_top` en ASAP7 7 nm y GT2N 2 nm.
- `hello_os_meru_hilbert_colab_heatmap.png`: heatmap Meru-Pingala + Hilbert-2D, comparación de localidad y capacidad por régimen de simulación.
- `colab_map_manifest.json`: runtime, métricas, hashes GDSII y hashes PNG.
- `colab_input_manifest.json`: contenido y hashes del paquete de entrada.

## Validación

`verify_colab_outputs.py` confirmó:

- Cuatro diseños presentes: `asap7_hello_soc`, `asap7_hk1_top`, `gt2n_hello_soc`, `gt2n_hk1_top`.
- PNG 2700×2808 y 2970×1044 válidos.
- Bytes y SHA-256 coincidentes con el manifiesto.
- DRC 0 en los cuatro diseños.

`hk1_top` conserva WNS/TNS de setup negativos en ambos PDK; esto no impide generar el GDSII ni el mapa, pero significa que no hay timing closure.

## Reproducción

```bash
python3 scripts/package_colab_maps.py
colab upload -s hello-os-map /tmp/hello_os_colab_bundle.tar.gz /content/hello_os_colab_bundle.tar.gz
colab exec -s hello-os-map -f scripts/render_colab_maps.py --timeout 0
colab download -s hello-os-map /content/hello_os_colab_out/hello_os_7nm_vs_2nm_colab_map.png artifacts/colab/hello_os_7nm_vs_2nm_colab_map.png
colab download -s hello-os-map /content/hello_os_colab_out/hello_os_meru_hilbert_colab_heatmap.png artifacts/colab/hello_os_meru_hilbert_colab_heatmap.png
colab download -s hello-os-map /content/hello_os_colab_out/colab_map_manifest.json artifacts/colab/colab_map_manifest.json
python3 scripts/verify_colab_outputs.py
```
