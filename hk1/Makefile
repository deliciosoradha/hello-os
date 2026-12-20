# HK-1 C port + parity harness (bit-exact host model of the RTL datapaths).
#
# Run from the repo root (`hello-hk1/`):
#   make          build the C port
#   make parity   regenerate RTL goldens from the RTL itself and replay them
#                 against the C port (hilbert8, rfc, mod108, hilbert4 bijection)
CC      ?= cc
CFLAGS  ?= -O2 -Wall -Wextra -std=gnu11 -Ijayah

LIB     := jayah/libhk1_core.a
VERIFY  := jayah/verify_parity
OBJ     := jayah/hk1_core.o

.PHONY: all parity clean

all: $(LIB) $(VERIFY)

$(LIB): jayah/hk1_core.c jayah/hk1_core.h
	$(CC) $(CFLAGS) -c jayah/hk1_core.c -o $(OBJ)
	ar rcs $(LIB) $(OBJ)

$(VERIFY): jayah/verify_parity.c $(LIB)
	$(CC) $(CFLAGS) jayah/verify_parity.c $(LIB) -o $(VERIFY)

parity: all
	iverilog -g2005 -o /tmp/tb_rfc_dump_hk1.vvp rtl/rfc_mac.v jayah/rfc_mac_iw.v jayah/tb_rfc_dump.v
	vvp /tmp/tb_rfc_dump_hk1.vvp
	iverilog -g2005 -o /tmp/tb_hk1_repro.vvp rtl/*.v tb/tb_hk1.v
	vvp /tmp/tb_hk1_repro.vvp +dump
	$(VERIFY)

clean:
	rm -f $(OBJ) $(LIB) $(VERIFY) golden_rfc.txt
