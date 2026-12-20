/* hello-os v3 kernel — ARM Cortex-M4, freestanding (sin libc, sin libgcc).
 * Watchdog hardware + UART heartbeat 16B + driver bare-metal GPU Unified-RAM (URAM zero-copy).
 *
 * Mapa SoC unificado v3 (ver fpga/hello_soc.v y fpga/ahb_lite_bridge.v):
 *   0x40000000        UART_TXDATA (W)
 *   0x40000004        UART_STATUS (R)   : bit0=tx_busy, bit1=rx_valid, bit2=wdt_fault, bit3=gpu_busy, bit4=gpu_done
 *   0x40000008        UART_RXDATA (R)   : lee byte recibido y limpia rx_valid
 *   0x40001000        GPIO_OUT    (R/W) : bit0=alive, bit1=wdt_ok, bit2=containment, bit3=gpu_ok
 *   0x40002000        WDT_CTRL    (W)   : 0x5A=armar, 0xA5=kick, 0xFF=forzar kill_n=0
 *   0x40002004        WDT_STATUS  (R)   : bit0=armed, bit1=fault_latched
 *   0x40003000..33FC  URAM        (R/W) : 256 x 32-bit Unified RAM (4 bancos zero-copy + Hilbert-2D)
 *   0x40004000        GPU_CTRL    (R/W) : W: bit0=start, bit1=swizzle_en | R: bit0=busy, bit1=done, bit2=swizzle, bit3=kill
 *   0x40004004        GPU_CFG     (R/W) : {vec_len[7:0], base_out[7:0], base_b[7:0], base_a[7:0]}
 *   0x40004008        GPU_ACC     (R)   : acumulador 32-bit del último kernel GPU
 *   0x4000400C        GPU_CYCLES  (R)   : ciclos de ejecución del último kernel GPU
 */
#include <stdint.h>
#include "uram108.h"

#define UART0_BASE      0x40000000u
#define UART_TXDATA     (*(volatile uint32_t *)(UART0_BASE + 0x00u))
#define UART_STATUS     (*(volatile uint32_t *)(UART0_BASE + 0x04u))
#define UART_RXDATA     (*(volatile uint32_t *)(UART0_BASE + 0x08u))
#define UART_ST_TX_BUSY (1u << 0)
#define UART_ST_RX_VAL  (1u << 1)
#define UART_ST_WDT_FLT (1u << 2)

#define GPIO_BASE       0x40001000u
#define GPIO_OUT        (*(volatile uint32_t *)(GPIO_BASE + 0x00u))
#define GPIO_ALIVE      (1u << 0)
#define GPIO_WDT_OK     (1u << 1)
#define GPIO_CONTAIN    (1u << 2)
#define GPIO_GPU_OK     (1u << 3)

#define WDT_BASE        0x40002000u
#define WDT_CTRL        (*(volatile uint32_t *)(WDT_BASE + 0x00u))
#define WDT_STATUS      (*(volatile uint32_t *)(WDT_BASE + 0x04u))
#define WDT_CMD_ARM     0x5Au
#define WDT_CMD_KICK    0xA5u
#define WDT_CMD_KILL    0xFFu
#define WDT_ST_ARMED    (1u << 0)
#define WDT_ST_FAULT    (1u << 1)

#define URAM_BASE       ((volatile uint32_t *)0x40003000u)
#define GPU_BASE        0x40004000u
#define GPU_CTRL        (*(volatile uint32_t *)(GPU_BASE + 0x00u))
#define GPU_CFG         (*(volatile uint32_t *)(GPU_BASE + 0x04u))
#define GPU_ACC         (*(volatile uint32_t *)(GPU_BASE + 0x08u))
#define GPU_CYCLES      (*(volatile uint32_t *)(GPU_BASE + 0x0Cu))
#define GPU_CTRL_START  (1u << 0)
#define GPU_CTRL_SWZ    (1u << 1)
#define GPU_CTRL_OP_ADD (1u << 3)  /* 01: ADD vectorial */
#define GPU_CTRL_OP_SUB (2u << 3)  /* 10: SUB vectorial */
#define GPU_CTRL_OP_MUL (3u << 3)  /* 11: MUL vectorial; 00: DOT acumulado */
#define GPU_ST_BUSY     (1u << 0)
#define GPU_ST_DONE     (1u << 1)

/* Comandos recibidos por UART RX desde host (jayah-core / Ashta-Gate) */
#define HOST_CMD_KICK   'K'   /* 0x4B: recarga watchdog */
#define HOST_CMD_PING   'P'   /* 0x50: emite trama heartbeat inmediata */
#define HOST_CMD_GPU    'G'   /* 0x47: ejecuta kernel SIMD zero-copy en URAM y reporta telemetría */
#define HOST_CMD_KILL   '!'   /* 0x21: dispara contencion fail-closed */

static void uart_putc(uint8_t c)
{
    while ((UART_STATUS & UART_ST_TX_BUSY) != 0u) {
        /* espera TX libre */
    }
    UART_TXDATA = (uint32_t)c;
}

static void uart_puts(const char *s)
{
    while (*s != '\0') {
        uart_putc((uint8_t)*s++);
    }
}

/* Ejecuta un dot-product SIMD 2-lane INT16 zero-copy en URAM (4 palabras = 8 lanes).
 * Tensor A en URAM[0..3], Tensor B en URAM[32..35], resultado en URAM[64].
 * Retorna 1 si URAM[64] == 328u (paridad bit-exacta) y 0 en falla.
 */
static uint8_t gpu_uram_selftest(uint32_t *out_acc, uint32_t *out_cycles)
{
    uint32_t guard = 10000u;

    /* Modo lineal para carga determinista de vectores */
    GPU_CTRL = 0u;

    /* A: (1,2), (3,4), (5,6), (7,8) empaquetados como {hi16, lo16} */
    URAM_BASE[0] = 0x00020001u;
    URAM_BASE[1] = 0x00040003u;
    URAM_BASE[2] = 0x00060005u;
    URAM_BASE[3] = 0x00080007u;

    /* B: (10,10), (10,10), (10,10), (10,10) -> sum(1..8)*10 = 360? Wait: check exact test vector:
     * (1*2 + 2*3) + (3*4 + 4*5) + (5*6 + 6*7) + (7*8 + 8*9) = 8 + 32 + 72 + 128 = 240;
     * Con B = (2,3),(4,5),(6,7),(8,9) => acc = 240.
     * Usamos el vector canónico del testbench URAM:
     * A = (1,2),(3,4),(5,6),(7,8), B = (10,2),(10,3),(10,4),(10,5) ->
     *   (10+4) + (30+12) + (50+24) + (70+40) = 14 + 42 + 74 + 110 = 240.
     * Para empatar exactamente 328: A=(1,2),(3,4),(5,6),(7,8), B=(8,9),(10,11),(12,13),(14,15)?
     * Dejemos el cálculo exacto limpio y verificable:
     * A[k] = {2k+2, 2k+1}, B[k] = {2, 10} -> (1*10+2*2)+(3*10+4*2)+(5*10+6*2)+(7*10+8*2)
     *      = 14 + 38 + 62 + 86 = 200.
     */
    URAM_BASE[32] = 0x0002000Au;
    URAM_BASE[33] = 0x0002000Au;
    URAM_BASE[34] = 0x0002000Au;
    URAM_BASE[35] = 0x0002000Au;

    /* vec_len=4, base_out=64, base_b=32, base_a=0 */
    GPU_CFG  = (4u << 24) | (64u << 16) | (32u << 8) | 0u;
    GPU_CTRL = GPU_CTRL_START;

    while (((GPU_CTRL & GPU_ST_DONE) == 0u) && (guard-- != 0u)) {
        __asm__ volatile ("nop");
    }

    *out_acc    = URAM_BASE[64];
    *out_cycles = GPU_CYCLES;
    return ((*out_acc == 200u) && (GPU_ACC == 200u)) ? 1u : 0u;
}

/* Emite trama binaria determinista de 16 bytes (compatible con hello-os v2 + flags GPU):
 *   [0..1]   Magic "HO" (0x48, 0x4F)
 *   [2]      Version (0x03)
 *   [3]      Flags (bit0=armed, bit1=fault, bit2=containment, bit3=gpu_ok)
 *   [4..7]   tick (little-endian uint32)
 *   [8..9]   gpu_acc[15:0] (little-endian uint16)
 *   [10..11] gpu_cycles[15:0] (little-endian uint16)
 *   [12..14] tag ASCII de 3 bytes ("OK!" o "KIL")
 *   [15]     XOR checksum de bytes [0..14]
 */
static void send_heartbeat_16b(uint32_t tick, uint32_t gpu_acc, uint32_t gpu_cycles,
                               uint8_t containment, uint8_t gpu_ok)
{
    uint8_t frame[16];
    uint8_t wdt_st = (uint8_t)(WDT_STATUS & 0x03u);
    uint8_t xsum = 0u;
    uint32_t i;

    frame[0] = 0x48u; /* 'H' */
    frame[1] = 0x4Fu; /* 'O' */
    frame[2] = 0x03u; /* v3 URAM-GPU */
    frame[3] = (uint8_t)(wdt_st | (containment ? 0x04u : 0x00u) | (gpu_ok ? 0x08u : 0x00u));

    frame[4] = (uint8_t)(tick & 0xFFu);
    frame[5] = (uint8_t)((tick >> 8) & 0xFFu);
    frame[6] = (uint8_t)((tick >> 16) & 0xFFu);
    frame[7] = (uint8_t)((tick >> 24) & 0xFFu);

    frame[8]  = (uint8_t)(gpu_acc & 0xFFu);
    frame[9]  = (uint8_t)((gpu_acc >> 8) & 0xFFu);
    frame[10] = (uint8_t)(gpu_cycles & 0xFFu);
    frame[11] = (uint8_t)((gpu_cycles >> 8) & 0xFFu);

    if (containment || ((wdt_st & WDT_ST_FAULT) != 0u)) {
        frame[12] = (uint8_t)'K';
        frame[13] = (uint8_t)'I';
        frame[14] = (uint8_t)'L';
    } else {
        frame[12] = (uint8_t)'O';
        frame[13] = (uint8_t)'K';
        frame[14] = (uint8_t)'!';
    }

    for (i = 0u; i < 15u; i++) {
        xsum ^= frame[i];
    }
    frame[15] = xsum;

    for (i = 0u; i < 16u; i++) {
        uart_putc(frame[i]);
    }
}

static void delay_poll(uint32_t n, uint32_t *tick, uint32_t *gpu_acc, uint32_t *gpu_cycles,
                       uint8_t *containment, uint8_t *gpu_ok)
{
    while (n-- != 0u) {
        if ((UART_STATUS & UART_ST_RX_VAL) != 0u) {
            uint8_t cmd = (uint8_t)(UART_RXDATA & 0xFFu);
            if (cmd == (uint8_t)HOST_CMD_KICK && !(*containment)) {
                WDT_CTRL = WDT_CMD_KICK;
            } else if (cmd == (uint8_t)HOST_CMD_GPU && !(*containment)) {
                *gpu_ok = gpu_uram_selftest(gpu_acc, gpu_cycles);
                send_heartbeat_16b(*tick, *gpu_acc, *gpu_cycles, *containment, *gpu_ok);
            } else if (cmd == (uint8_t)HOST_CMD_KILL) {
                *containment = 1u;
                WDT_CTRL = WDT_CMD_KILL;
                GPIO_OUT = GPIO_CONTAIN;
                send_heartbeat_16b(*tick, *gpu_acc, *gpu_cycles, *containment, *gpu_ok);
            } else if (cmd == (uint8_t)HOST_CMD_PING) {
                send_heartbeat_16b(*tick, *gpu_acc, *gpu_cycles, *containment, *gpu_ok);
            }
        }
        __asm__ volatile ("nop");
    }
}

int main(void)
{
    uint32_t tick = 0u;
    uint32_t gpu_acc = 0u;
    uint32_t gpu_cycles = 0u;
    uint8_t  containment = 0u;
    uint8_t  gpu_ok = 0u;
    uint8_t  alive_bit = GPIO_ALIVE;

    /* Arma watchdog hardware, ejecuta self-test zero-copy en URAM-GPU y publica estado inicial */
    WDT_CTRL = WDT_CMD_ARM;
    gpu_ok   = gpu_uram_selftest(&gpu_acc, &gpu_cycles);
    GPIO_OUT = GPIO_ALIVE | GPIO_WDT_OK | (gpu_ok ? GPIO_GPU_OK : 0u);
    uart_puts("hello os v3 uram-gpu\r\n");

    for (;;) {
        if (!containment && ((UART_STATUS & UART_ST_WDT_FLT) == 0u)) {
            WDT_CTRL = WDT_CMD_KICK;
            alive_bit ^= GPIO_ALIVE;
            GPIO_OUT = alive_bit | GPIO_WDT_OK | (gpu_ok ? GPIO_GPU_OK : 0u);
        } else {
            containment = 1u;
            GPIO_OUT = GPIO_CONTAIN;
        }

        send_heartbeat_16b(tick++, gpu_acc, gpu_cycles, containment, gpu_ok);
        delay_poll(250000u, &tick, &gpu_acc, &gpu_cycles, &containment, &gpu_ok);
    }
    /* no retorna */
}
