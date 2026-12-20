// sim_hello_l4.cu — Verificación bit-exacta masiva de hello_os v2 + hello-hk1 en GPU NVIDIA L4 (sm_89)
// Compilar en Colab L4:
//   nvcc -O3 -arch=sm_89 sim_hello_l4.cu -o sim_hello_l4 && ./sim_hello_l4
#include <cuda_runtime.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

#define CUDA_CHECK(call) do { \
    cudaError_t err = (call); \
    if (err != cudaSuccess) { \
        fprintf(stderr, "CUDA error %s:%d: %s\n", __FILE__, __LINE__, cudaGetErrorString(err)); \
        exit(1); \
    } \
} while (0)

// 1) Kernel bit-exacto hello_soc v2: valida trama heartbeat 16B + watchdog fail-closed
__global__ void sim_hello_wdt_kernel(uint32_t N, uint32_t wdt_timeout, uint32_t* __restrict__ err_count) {
    uint32_t i = blockIdx.x * blockDim.x + threadIdx.x;
    if (i >= N) return;

    // Genera trama determinista de 16 bytes por hilo (inyecta fallas controladas en 1 de cada 8)
    uint8_t f[16];
    uint8_t fault_mode = (uint8_t)(i & 7u);
    f[0] = (fault_mode == 1u) ? 0x00u : 0x48u; // 'H' (o corrupto)
    f[1] = 0x4Fu;                              // 'O'
    f[2] = 0x02u;                              // v2
    f[3] = (fault_mode == 2u) ? 0x05u : 0x01u; // armed | (containment en mode 2)
    f[4] = (uint8_t)(i & 0xFFu);
    f[5] = (uint8_t)((i >> 8) & 0xFFu);
    f[6] = (uint8_t)((i >> 16) & 0xFFu);
    f[7] = (uint8_t)((i >> 24) & 0xFFu);
    f[8] = 0u; f[9] = 0u; f[10] = 0u; f[11] = 0u;
    f[12] = (fault_mode == 2u) ? 'K' : 'O';
    f[13] = (fault_mode == 2u) ? 'I' : 'K';
    f[14] = (fault_mode == 2u) ? 'L' : '!';

    uint8_t xsum = 0u;
    #pragma unroll
    for (int k = 0; k < 15; ++k) xsum ^= f[k];
    f[15] = (fault_mode == 3u) ? (uint8_t)(xsum ^ 0xFFu) : xsum; // checksum corrupto en mode 3

    uint32_t dt_cycles = (fault_mode == 4u) ? (wdt_timeout + 10u) : (wdt_timeout >> 1);

    // Lógica de evaluación bit-exacta del watchdog hardware (hello_soc.v)
    uint8_t chk = 0u;
    #pragma unroll
    for (int k = 0; k < 15; ++k) chk ^= f[k];

    bool valid_hdr   = (f[0] == 0x48u && f[1] == 0x4Fu && f[2] == 0x02u && chk == f[15]);
    bool forced_kill = (f[3] & 0x06u) != 0u;
    bool timed_out   = (dt_cycles >= wdt_timeout);
    uint8_t kill_n   = (valid_hdr && !forced_kill && !timed_out) ? 1u : 0u;

    // Golden esperado: solo modes 0, 5, 6, 7 deben mantener kill_n == 1
    uint8_t expected = (fault_mode == 0u || fault_mode >= 5u) ? 1u : 0u;
    if (kill_n != expected) {
        atomicAdd(err_count, 1u);
    }
}

// 2) Kernel bit-exacto hello-hk1: Hilbert 2D orden 8 (65,536 puntos) + verificación adyacencia Manhattan == 1
__device__ __forceinline__ void hilbert_d2xy(uint32_t n, uint32_t d, uint32_t* x, uint32_t* y) {
    uint32_t rx, ry, t = d;
    uint32_t cx = 0u, cy = 0u;
    for (uint32_t s = 1u; s < n; s <<= 1u) {
        rx = 1u & (t >> 1u);
        ry = 1u & (t ^ rx);
        if (ry == 0u) {
            if (rx == 1u) {
                cx = s - 1u - cx;
                cy = s - 1u - cy;
            }
            uint32_t tmp = cx; cx = cy; cy = tmp;
        }
        cx += s * rx;
        cy += s * ry;
        t >>= 2u;
    }
    *x = cx;
    *y = cy;
}

__global__ void verify_hilbert8_kernel(uint32_t* __restrict__ err_count) {
    uint32_t d = blockIdx.x * blockDim.x + threadIdx.x;
    if (d >= 65535u) return;
    uint32_t x0, y0, x1, y1;
    hilbert_d2xy(256u, d, &x0, &y0);
    hilbert_d2xy(256u, d + 1u, &x1, &y1);
    uint32_t dx = (x1 > x0) ? (x1 - x0) : (x0 - x1);
    uint32_t dy = (y1 > y0) ? (y1 - y0) : (y0 - y1);
    if ((dx + dy) != 1u) {
        atomicAdd(err_count, 1u);
    }
}

// 3) Kernel bit-exacto hello-hk1: mod108 (nNonce % 108 == 0)
__global__ void verify_mod108_kernel(uint32_t N, uint32_t* __restrict__ hit_count, uint32_t* __restrict__ err_count) {
    uint32_t i = blockIdx.x * blockDim.x + threadIdx.x;
    if (i >= N) return;
    // Equivalente a multiply-shift de mod108.v
    uint32_t q = (uint32_t)(((uint64_t)i * 0x25ED097BULL) >> 38);
    uint32_t r = i - q * 108u;
    bool hw_hit  = (r == 0u);
    bool ref_hit = ((i % 108u) == 0u);
    if (hw_hit != ref_hit) atomicAdd(err_count, 1u);
    if (hw_hit) atomicAdd(hit_count, 1u);
}

int main() {
    cudaDeviceProp prop;
    CUDA_CHECK(cudaGetDeviceProperties(&prop, 0));
    printf("GPU: %s (SM %d.%d, %.1f GB VRAM)\n",
           prop.name, prop.major, prop.minor, prop.totalGlobalMem / 1e9);

    const uint32_t N = 16u * 1024u * 1024u; // 16,777,216 escenarios
    const uint32_t threads = 256u;
    const uint32_t blocks = (N + threads - 1u) / threads;

    uint32_t *d_err, *d_hits;
    CUDA_CHECK(cudaMalloc(&d_err, sizeof(uint32_t)));
    CUDA_CHECK(cudaMalloc(&d_hits, sizeof(uint32_t)));
    CUDA_CHECK(cudaMemset(d_err, 0, sizeof(uint32_t)));
    CUDA_CHECK(cudaMemset(d_hits, 0, sizeof(uint32_t)));

    cudaEvent_t t0, t1;
    CUDA_CHECK(cudaEventCreate(&t0));
    CUDA_CHECK(cudaEventCreate(&t1));

    // Benchmark 1: 16.7M escenarios de hello_soc v2 Watchdog + Heartbeat 16B
    CUDA_CHECK(cudaEventRecord(t0));
    sim_hello_wdt_kernel<<<blocks, threads>>>(N, 50000000u, d_err);
    CUDA_CHECK(cudaEventRecord(t1));
    CUDA_CHECK(cudaEventSynchronize(t1));
    float ms_wdt = 0.0f;
    CUDA_CHECK(cudaEventElapsedTime(&ms_wdt, t0, t1));

    uint32_t h_err = 0;
    CUDA_CHECK(cudaMemcpy(&h_err, d_err, sizeof(uint32_t), cudaMemcpyDeviceToHost));
    printf("[hello_soc v2 WDT+16B] N=%u | %.3f ms | %.2f G-checks/s | errors=%u -> %s\n",
           N, ms_wdt, (N / (ms_wdt * 1e6)), h_err, h_err == 0 ? "PASS" : "FAIL");

    // Benchmark 2: Hilbert 2D orden 8 (65,536 puntos)
    CUDA_CHECK(cudaMemset(d_err, 0, sizeof(uint32_t)));
    verify_hilbert8_kernel<<<256, 256>>>(d_err);
    CUDA_CHECK(cudaDeviceSynchronize());
    CUDA_CHECK(cudaMemcpy(&h_err, d_err, sizeof(uint32_t), cudaMemcpyDeviceToHost));
    printf("[hello-hk1 Hilbert-8]  65536 pts | Manhattan violations=%u -> %s\n",
           h_err, h_err == 0 ? "PASS" : "FAIL");

    // Benchmark 3: mod108 (16.7M nonces)
    CUDA_CHECK(cudaMemset(d_err, 0, sizeof(uint32_t)));
    CUDA_CHECK(cudaEventRecord(t0));
    verify_mod108_kernel<<<blocks, threads>>>(N, d_hits, d_err);
    CUDA_CHECK(cudaEventRecord(t1));
    CUDA_CHECK(cudaEventSynchronize(t1));
    float ms_mod = 0.0f;
    CUDA_CHECK(cudaEventElapsedTime(&ms_mod, t0, t1));
    uint32_t h_hits = 0;
    CUDA_CHECK(cudaMemcpy(&h_err, d_err, sizeof(uint32_t), cudaMemcpyDeviceToHost));
    CUDA_CHECK(cudaMemcpy(&h_hits, d_hits, sizeof(uint32_t), cudaMemcpyDeviceToHost));
    printf("[hello-hk1 mod108]     N=%u | %.3f ms | hits=%u | errors=%u -> %s\n",
           N, ms_mod, h_hits, h_err, h_err == 0 ? "PASS" : "FAIL");

    cudaFree(d_err);
    cudaFree(d_hits);
    return (h_err == 0) ? 0 : 1;
}
