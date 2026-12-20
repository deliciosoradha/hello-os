# Hello OS efficiency benchmark (HK-1 C core vs Rust twins)

Host: `linux`/`x86_64` | cpus: 4 | base: `hello_os_kernel + hk1_rtl_core`

| Op | C core p50 | Rust twin p50 | Rust/C (p50) | C ops/s |
|---|---:|---:|---:|---:|
| hk1_mod108 | 0.168 µs | 0.154 µs | 0.92x | 3320772 |
| hk1_hilbert | 0.349 µs | 0.154 µs | 0.44x | 2051693 |
| hk1_rfc_mac | 0.172 µs | 0.154 µs | 0.90x | 5741057 |

Blackbox sums (HK-1 C core): mod108=1, hilbert=2147450880, rfc_mac=2891812
