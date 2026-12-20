#ifndef HELLO_OS_URAM108_H
#define HELLO_OS_URAM108_H

#include <stdint.h>

#define URAM108_BASE          0x40020000u
#define URAM108_BYTES         110592u
#define URAM108_VERTICES      16u
#define URAM108_SLOTS_VERTEX  64u
#define URAM108_WORDS_SLOT    27u
#define URAM108_SLOT_BYTES    108u
#define URAM108_ACTIVE_SYMBOLS 1008u

static inline volatile uint32_t *uram108_ptr(uint32_t vertex, uint32_t slot, uint32_t word)
{
    const uint32_t slot_global = (vertex * URAM108_SLOTS_VERTEX) + slot;
    return (volatile uint32_t *)(URAM108_BASE +
           ((slot_global * URAM108_WORDS_SLOT + word) * sizeof(uint32_t)));
}

static inline void uram108_write(uint32_t vertex, uint32_t slot, uint32_t word, uint32_t value)
{
    *uram108_ptr(vertex, slot, word) = value;
}

static inline uint32_t uram108_read(uint32_t vertex, uint32_t slot, uint32_t word)
{
    return *uram108_ptr(vertex, slot, word);
}

#endif /* HELLO_OS_URAM108_H */
