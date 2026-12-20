/* hk1_core.c — C port of the HK-1 RTL datapaths.
 *
 * Semantics follow the Verilog sources exactly:
 *  - all arithmetic is unsigned 32-bit (`reg`) with wrap-around;
 *  - `>>` is the logical shift on unsigned regs;
 *  - the Hilbert index wraps at 16 bits (`reg [2*ORDER-1:0]`);
 *  - `rfc_mac` truncates `stage2[15:0]` after the +16384>>15 rounding.
 */
#include "hk1_core.h"

uint8_t hk1_mod108(uint32_t nonce)
{
    return (uint8_t)((nonce % 108u) == 0u);
}

static uint16_t xy2d(uint16_t x0, uint16_t y0)
{
    /* Mirrors `hilbert2d #(.ORDER(8))` with N = 256. */
    uint16_t d = 0u;
    uint16_t x = x0;
    uint16_t y = y0;

    for (int i = 7; i >= 0; i--) {
        unsigned s = 1u << i;
        unsigned rx = ((x & s) != 0u);
        unsigned ry = ((y & s) != 0u);
        d = (uint16_t)(d + (uint16_t)(s * s) * (uint16_t)(((3u * rx) ^ ry)));
        if (ry == 0u) {
            if (rx == 1u) {
                x = (uint16_t)(255u - x);
                y = (uint16_t)(255u - y);
            }
            uint16_t tmp = x;
            x = y;
            y = tmp;
        }
    }
    return d;
}

uint16_t hk1_hilbert(uint8_t x, uint8_t y)
{
    return xy2d(x, y);
}

void hk1_hilbert_diagonal(uint16_t out[256])
{
    for (uint32_t i = 0; i < 256; i++) {
        out[i] = hk1_hilbert((uint8_t)i, (uint8_t)i);
    }
}

static const uint16_t RECIP_Q15[16] = {
    32768, 16384, 10923, 8192,  6554,  5461,  4681,  4096,
    3641,  3277,  2979,  2731,  2521,  2341,  2185,  2048
};

static const uint16_t PHI_Q15[12] = {
    32768, 20252, 12516, 7735, 4781, 2955, 1826, 1129, 698, 431, 266, 164
};

uint16_t hk1_rfc_mac(uint8_t ch, uint8_t pos, uint8_t depth)
{
    uint32_t stage1 = ((uint32_t)ch * 432u) * RECIP_Q15[pos & 0x0Fu];
    stage1 = (stage1 + 16384u) >> 15;
    uint8_t d = depth & 0x0Fu;
    uint32_t stage2 = stage1 * PHI_Q15[d > 11u ? 11u : d];
    stage2 = (stage2 + 16384u) >> 15;
    /* `rfc_mac.v`: if (stage2 > 32'd65535) value = 16'd65535; else value = stage2[15:0]; */
    if (stage2 > 65535u) {
        return 65535u;
    }
    return (uint16_t)stage2;
}
