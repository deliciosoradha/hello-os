/* verify_parity.c — RTL<->C parity verifier for the HK-1 datapaths.
 *
 * Replays the RTL's own golden vectors against the C port:
 *   - Hilbert order 8: `vectors/hilbert8.txt` (65536 points, produced by the
 *     RTL testbench `tb_hk1.v`);
 *   - RFC MAC: `golden_rfc.txt` (produced by `tb_rfc_dump.v`);
 *   - PoK gate: random nonces checked against the mod108 spec.
 *
 * Exits 0 when parity holds, 1 otherwise. Prints counts per primitive.
 */
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "hk1_core.h"

static int verify_hilbert(void)
{
    FILE *fp = fopen("vectors/hilbert8.txt", "r");
    if (!fp) {
        fprintf(stderr, "hilbert8: cannot open vectors/hilbert8.txt\n");
        return 1;
    }
    char line[256];
    uint64_t checked = 0, bad = 0;
    while (fgets(line, sizeof line, fp)) {
        /* Format: "<index> <x> <y>" */
        char *save = NULL;
        char *tok_idx = strtok_r(line, " ", &save);
        char *tok_x = strtok_r(NULL, " ", &save);
        char *tok_y = strtok_r(NULL, " \n", &save);
        if (!tok_idx || !tok_x || !tok_y) continue;
        int64_t idx = strtoll(tok_idx, NULL, 10);
        uint16_t x = (uint16_t)strtol(tok_x, NULL, 10);
        uint16_t y = (uint16_t)strtol(tok_y, NULL, 10);
        if (idx < 0 || idx > 0xFFFF) continue;
        uint16_t got = hk1_hilbert((uint8_t)x, (uint8_t)y);
        checked++;
        if (got != (uint16_t)idx) {
            if (bad < 5)
                fprintf(stderr, "hilbert8: FAIL x=%u y=%u expected=%d got=%u\n",
                        x, y, (int)idx, got);
            bad++;
        }
    }
    fclose(fp);
    printf("hilbert8: %llu vectors, %llu failures\n",
           (unsigned long long)checked, (unsigned long long)bad);
    return bad == 0 ? 0 : 1;
}

static int verify_mod108(void)
{
    uint64_t checked = 0, bad = 0;
    uint32_t seeds[8] = {0, 1, 2, 3, 42, 108, 109, 0xFFFFFFFFu};
    for (int i = 0; i < 8; i++) {
        for (int k = 0; k < 1000; k++) {
            /* Deterministic pseudo-random nonces (xorshift). */
            static uint32_t state = 0x9E3779B9u;
            state ^= state << 13;
            state ^= state >> 17;
            state ^= state << 5;
            uint32_t nonce = state ^ seeds[i];
            uint8_t expected = (uint8_t)((nonce % 108u) == 0u);
            uint8_t got = hk1_mod108(nonce);
            checked++;
            if (got != expected) bad++;
        }
    }
    printf("mod108: %llu nonces, %llu failures\n",
           (unsigned long long)checked, (unsigned long long)bad);
    return bad == 0 ? 0 : 1;
}

static int verify_rfc(void)
{
    FILE *fp = fopen("golden_rfc.txt", "r");
    if (!fp) {
        fprintf(stderr, "rfc: cannot open golden_rfc.txt\n");
        return 1;
    }
    char line[256];
    uint64_t checked = 0, bad = 0;
    while (fgets(line, sizeof line, fp)) {
        if (line[0] == '#' || line[0] == '\n' || line[0] == '\r') continue;
        int ch = 0, pos = 0, depth = 0, value = 0;
        if (sscanf(line, "%d %d %d %d", &ch, &pos, &depth, &value) != 4) continue;
        if (ch < 0 || ch > 255 || pos < 0 || pos > 15 || depth < 0 || depth > 15)
            continue;
        uint16_t got = hk1_rfc_mac((uint8_t)ch, (uint8_t)pos, (uint8_t)depth);
        checked++;
        if (got != (uint16_t)value) {
            if (bad < 10)
                fprintf(stderr, "rfc: FAIL ch=%d pos=%d depth=%d expected=%d got=%u\n",
                        ch, pos, depth, value, got);
            bad++;
        }
    }
    fclose(fp);
    printf("rfc: %llu vectors, %llu failures\n",
           (unsigned long long)checked, (unsigned long long)bad);
    return bad == 0 ? 0 : 1;
}

static int verify_rfc_clamp(void)
{
    /* Verify RTL `default: phi_q15 = 16'd164;` clamp semantics for depth 11..15. */
    uint64_t checked = 0, bad = 0;
    for (int ch = 0; ch < 256; ch++) {
        for (int pos = 0; pos < 16; pos++) {
            uint16_t ref = hk1_rfc_mac((uint8_t)ch, (uint8_t)pos, 11u);
            for (int depth = 11; depth <= 15; depth++) {
                uint16_t got = hk1_rfc_mac((uint8_t)ch, (uint8_t)pos, (uint8_t)depth);
                checked++;
                if (got != ref) {
                    if (bad < 10)
                        fprintf(stderr, "rfc_clamp: FAIL ch=%d pos=%d depth=%d expected=%u got=%u\n",
                                ch, pos, depth, ref, got);
                    bad++;
                }
            }
        }
    }
    printf("rfc_clamp: %llu vectors (depth=11..15), %llu failures\n",
           (unsigned long long)checked, (unsigned long long)bad);
    return bad == 0 ? 0 : 1;
}

static int verify_hilbert4(void)
{
    /* Independent bijection check over the full 16x16 order-4 cell space:
     * the C port must be a permutation of the 256 cells. */
    static uint8_t seen[256];
    for (int i = 0; i < 256; i++) seen[i] = 0;
    uint64_t bad = 0;
    for (int x = 0; x < 16; x++) {
        for (int y = 0; y < 16; y++) {
            uint16_t idx = hk1_hilbert((uint8_t)x, (uint8_t)y);
            if (idx > 255 || seen[idx]) {
                bad++;
            } else {
                seen[idx] = 1;
            }
        }
    }
    printf("hilbert4: bijection failures=%llu\n", (unsigned long long)bad);
    return bad == 0 ? 0 : 1;
}

int main(void)
{
    int rc = 0;
    rc |= verify_mod108();
    rc |= verify_hilbert();
    rc |= verify_hilbert4();
    rc |= verify_rfc();
    rc |= verify_rfc_clamp();
    printf("PARITY: %s\n", rc == 0 ? "PASS" : "FAIL");
    return rc;
}
