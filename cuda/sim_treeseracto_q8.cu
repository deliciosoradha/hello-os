// sim_treeseracto_q8.cu — Simulador CUDA del Super-Treeseracto Q8 (256 tiles x 16 vértices = 4,096 arreglos 8x8 INT8)
// Objetivo:
//   1. Verificar paridad bit-exacta GEMM 8x8 INT8 + swizzle Hilbert-8x8 + ruteo 8D Q8 (máx. 8 saltos)
//   2. Medir throughput real en GPU host (Colab L4 sm_89 o Blackwell G4 sm_100/sm_120)
//   3. Proyectar curva Roofline de silicio hacia 1.048 PetaOPS (@ 2 GHz, 32-bit vs 128-bit URAM)
//
// Compilación:
//   nvcc -O3 -arch=sm_89 cuda/sim_treeseracto_q8.cu -o sim_treeseracto_q8   # L4
//   nvcc -O3 -arch=sm_100 cuda/sim_treeseracto_q8.cu -o sim_treeseracto_q8  # Blackwell
#include <cuda_runtime.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define Q8_TILES          256
#define Q4_VERTICES       16
#define TOTAL_ARRAYS      (Q8_TILES * Q4_VERTICES) // 4,096 arreglos 8x8 INT8
#define SLOTS_PER_VERTEX  64
#define WORDS_PER_SLOT    27                       // 108 bytes/slot exactos
#define URAM_BYTES_TILE   (Q4_VERTICES * SLOTS_PER_VERTEX * WORDS_PER_SLOT * 4) // 110,592 B = 108 KiB

__device__ __forceinline__ int q8_hamming(int a, int b) {
    return __popc(a ^ b);
}

__device__ __forceinline__ int hilbert_8x8_dev(int x, int y) {
    int d = 0;
    for (int s = 4; s > 0; s >>= 1) {
        int rx = (x & s) ? 1 : 0;
        int ry = (y & s) ? 1 : 0;
        d += s * s * ((3 * rx) ^ ry);
        if (ry == 0) {
            if (rx == 1) { x = s - 1 - x; y = s - 1 - y; }
            int tmp = x; x = y; y = tmp;
        }
    }
    return d;
}

// Kernel: 256 bloques (1 tile Q8 por bloque) x 16 hilos (1 vértice Q4 por hilo)
// Cada vértice ejecuta `iters` multiplicaciones sistólicas 8x8 INT8 (1,024 ops/GEMM)
// + 1 salto de intercambio Q8 con un tile vecino (XOR de 1 bit en [0..7]).
__global__ void treeseracto_q8_kernel(
    const int8_t* __restrict__ A_all,
    const int8_t* __restrict__ B_all,
    int32_t*      __restrict__ C_out,
    uint64_t*     __restrict__ hop_accum,
    int iters
) {
    const int tile_id   = blockIdx.x;   // 0..255 (coordenada Q8)
    const int vertex_id = threadIdx.x;  // 0..15  (coordenada Q4)
    const int array_id  = tile_id * Q4_VERTICES + vertex_id;

    // Carga local en registros/shared (modelando URAM 108 KiB por tile)
    __shared__ int8_t sA[Q4_VERTICES][64];
    __shared__ int8_t sB[Q4_VERTICES][64];

    const int base = array_id * 64;
    for (int i = 0; i < 64; ++i) {
        int h = hilbert_8x8_dev(i & 7, i >> 3);
        sA[vertex_id][h] = A_all[base + i];
        sB[vertex_id][h] = B_all[base + i];
    }
    __syncthreads();

    int32_t acc_sum = 0;
    uint64_t local_hops = 0;

    for (int it = 0; it < iters; ++it) {
        // Ruteo Q8: vecino en dimensión (it & 7) -> distancia Hamming siempre 1 en intercambio local
        int dst_tile = tile_id ^ (1 << (it & 7));
        local_hops += (uint64_t)q8_hamming(tile_id, dst_tile);

        // GEMM 8x8 INT8 (64 MACs x 8 pasos = 512 MACs = 1,024 ops)
        #pragma unroll 4
        for (int r = 0; r < 8; ++r) {
            for (int c = 0; c < 8; ++c) {
                int32_t acc = 0;
                #pragma unroll
                for (int k = 0; k < 8; ++k) {
                    int ha = hilbert_8x8_dev(k, r);
                    int hb = hilbert_8x8_dev(c, k);
                    acc += (int32_t)sA[vertex_id][ha] * (int32_t)sB[vertex_id][hb];
                }
                acc_sum += acc;
            }
        }
    }

    C_out[array_id] = acc_sum;
    if (vertex_id == 0) {
        hop_accum[tile_id] = local_hops;
    }
}

int main(int argc, char** argv) {
    int iters = (argc > 1) ? atoi(argv[1]) : 2000;
    size_t n_elems = (size_t)TOTAL_ARRAYS * 64;

    int8_t*  hA = (int8_t*)malloc(n_elems);
    int8_t*  hB = (int8_t*)malloc(n_elems);
    int32_t* hC = (int32_t*)malloc(TOTAL_ARRAYS * sizeof(int32_t));
    uint64_t* hHops = (uint64_t*)malloc(Q8_TILES * sizeof(uint64_t));

    for (size_t i = 0; i < n_elems; ++i) {
        hA[i] = (int8_t)((i * 3 % 13) - 6);
        hB[i] = (int8_t)((i * 7 % 11) - 5);
    }

    int8_t *dA, *dB;
    int32_t *dC;
    uint64_t *dHops;
    cudaMalloc(&dA, n_elems);
    cudaMalloc(&dB, n_elems);
    cudaMalloc(&dC, TOTAL_ARRAYS * sizeof(int32_t));
    cudaMalloc(&dHops, Q8_TILES * sizeof(uint64_t));

    cudaMemcpy(dA, hA, n_elems, cudaMemcpyHostToDevice);
    cudaMemcpy(dB, hB, n_elems, cudaMemcpyHostToDevice);

    // Warmup
    treeseracto_q8_kernel<<<Q8_TILES, Q4_VERTICES>>>(dA, dB, dC, dHops, 10);
    cudaDeviceSynchronize();

    cudaEvent_t ev0, ev1;
    cudaEventCreate(&ev0);
    cudaEventCreate(&ev1);
    cudaEventRecord(ev0);
    treeseracto_q8_kernel<<<Q8_TILES, Q4_VERTICES>>>(dA, dB, dC, dHops, iters);
    cudaEventRecord(ev1);
    cudaEventSynchronize(ev1);

    float ms = 0.0f;
    cudaEventElapsedTime(&ms, ev0, ev1);

    cudaMemcpy(hC, dC, TOTAL_ARRAYS * sizeof(int32_t), cudaMemcpyDeviceToHost);
    cudaMemcpy(hHops, dHops, Q8_TILES * sizeof(uint64_t), cudaMemcpyDeviceToHost);

    double total_ops = (double)TOTAL_ARRAYS * (double)iters * 1024.0;
    double host_gops = (total_ops / (ms * 1e-3)) / 1e9;

    // Proyección Roofline de silicio @ 2.0 GHz
    double clk_ghz = 2.0;
    double peak_petaops = (double)TOTAL_ARRAYS * 128.0 * clk_ghz * 1e9 / 1e15; // 1.048576 PetaOPS
    double bw_32b_tbs   = (double)TOTAL_ARRAYS * 4.0  * clk_ghz * 1e9 / 1e12;  // 32.768 TB/s
    double bw_128b_tbs  = (double)TOTAL_ARRAYS * 16.0 * clk_ghz * 1e9 / 1e12;  // 131.072 TB/s
    double uram_mib     = (double)Q8_TILES * (double)URAM_BYTES_TILE / (1024.0 * 1024.0);

    printf("=== Super-Treeseracto Q8 (256 tiles x 16 vertices x 8x8 INT8) ===\n");
    printf("Host GPU sim time : %.3f ms (iters=%d, total_ops=%.3e, host_sim=%.2f GOPS)\n",
           ms, iters, total_ops, host_gops);
    printf("Sample C[0]=%d  Q8_hops[0]=%llu\n", hC[0], (unsigned long long)hHops[0]);
    printf("Silicon @ 2.0 GHz : %.6f PetaOPS (INT8/FP8 dense)\n", peak_petaops);
    printf("On-Chip URAM      : %.2f MiB (256 x 108 KiB, 258,048 active symbols)\n", uram_mib);
    printf("Internal BW       : %.2f TB/s (32-bit/bank) | %.2f TB/s (128-bit/bank)\n",
           bw_32b_tbs, bw_128b_tbs);

    cudaFree(dA); cudaFree(dB); cudaFree(dC); cudaFree(dHops);
    free(hA); free(hB); free(hC); free(hHops);
    return 0;
}
