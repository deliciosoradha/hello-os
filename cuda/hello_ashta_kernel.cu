// hello-os CUDA kernel: batch Ashta scoring + rerank for Shiva-Wonder.
//
// hello-os started as a bare-metal "hello" (UART/GPIO). This is its GPU
// sibling: a batch kernel that scores dream candidates with the eight
// Ashta aspects, computes each aspect delta's weighted mean, flags hard
// failures (prithvi/agni at zero) and produces the deterministic rerank
// score used before manifesting.
//
// Build & run (Colab G4/L4/A100):
//   nvcc -O3 -std=c++17 hello_ashta_kernel.cu -o hello_ashta_kernel
//   ./hello_ashta_kernel
#include <cstdio>
#include <cuda_runtime.h>

#define ASPECTS 8
// Order: prithvi, jala, agni, vayu, akasha, manas, buddhi, ahamkara
__constant__ float kWeights[ASPECTS] = {2.0f, 1.0f, 2.0f, 1.0f,
                                       1.0f, 1.0f, 1.5f, 1.5f};

struct CandidateScore {
    float weighted_mean;
    float max_delta;
    float rerank_score;
    int hard_fail;   // 1 if prithvi==0 or agni==0
    int physics_ok;  // echoed input flag as int
};

__global__ void ashta_rerank_kernel(const float* __restrict__ scores,
                                    const int* __restrict__ physics_ok,
                                    CandidateScore* __restrict__ out,
                                    int n) {
    int i = blockIdx.x * blockDim.x + threadIdx.x;
    if (i >= n) return;
    const float* s = scores + i * ASPECTS;
    float wsum = 0.0f, acc = 0.0f, max_delta = 0.0f;
    for (int a = 0; a < ASPECTS; ++a) {
        acc += s[a] * kWeights[a];
        wsum += kWeights[a];
        float d = 1.0f - s[a];
        if (d > max_delta) max_delta = d;
    }
    float mean = acc / wsum;
    out[i].weighted_mean = mean;
    out[i].max_delta = max_delta;
    out[i].hard_fail = (s[0] == 0.0f || s[2] == 0.0f) ? 1 : 0;
    out[i].physics_ok = physics_ok[i];
    out[i].rerank_score =
        0.65f * mean + 0.35f * s[0] + (physics_ok[i] ? 0.1f : -0.1f);
}

int main() {
    // Demo batch mirroring wonder_dream candidates:
    // grounded, speculative, grounded-alt, overconfident (buddhi low).
    const int n = 4;
    float h_scores[n * ASPECTS] = {
        1, 1, 1, 1, 1, 1, 1, 1,          // grounded: pass
        0, 1, 0, 0, 0, 0, 0, 0.3f,       // speculative: hard veto
        1, 1, 1, 1, 1, 0.8f, 1, 1,       // grounded alt: pass
        1, 1, 1, 1, 1, 1, 0.4f, 1,       // overconfident: pass, buddhi delta
    };
    int h_phys[n] = {1, 1, 1, 1};

    float *d_scores = nullptr;
    int *d_phys = nullptr;
    CandidateScore *d_out = nullptr;
    cudaMalloc(&d_scores, sizeof(h_scores));
    cudaMalloc(&d_phys, sizeof(h_phys));
    cudaMalloc(&d_out, n * sizeof(CandidateScore));
    cudaMemcpy(d_scores, h_scores, sizeof(h_scores), cudaMemcpyHostToDevice);
    cudaMemcpy(d_phys, h_phys, sizeof(h_phys), cudaMemcpyHostToDevice);

    ashta_rerank_kernel<<<(n + 255) / 256, 256>>>(d_scores, d_phys, d_out, n);
    cudaError_t err = cudaDeviceSynchronize();
    if (err != cudaSuccess) {
        std::printf("CUDA error: %s\n", cudaGetErrorString(err));
        return 1;
    }
    CandidateScore h_out[n];
    cudaMemcpy(h_out, d_out, sizeof(h_out), cudaMemcpyDeviceToHost);
    for (int i = 0; i < n; ++i) {
        std::printf(
            "candidate %d mean=%.4f max_delta=%.4f hard_fail=%d rerank=%.4f\n",
            i, h_out[i].weighted_mean, h_out[i].max_delta, h_out[i].hard_fail,
            h_out[i].rerank_score);
    }
    cudaFree(d_scores);
    cudaFree(d_phys);
    cudaFree(d_out);
    std::printf("HELLO_ASHTA_KERNEL_OK n=%d\n", n);
    return 0;
}
