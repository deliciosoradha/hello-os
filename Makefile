# Makefile raíz unificado — hello-os v2 + v3 URAM/Treeseracto/Peta
.PHONY: all fpga uram treeseracto peta hk1 kernel test audit cuda cuda-q8 asap7 clean

IVERILOG ?= iverilog
VVP      ?= vvp
NVCC     ?= nvcc
NVCC_ARCH ?= sm_89

FPGA_SRCS := fpga/ahb_lite_bridge_108k.v fpga/uart_tx.v fpga/uart_rx.v \
             uram/hilbert_swizzle.v uram/uram_banked_sram.v uram/gpu_simd_core.v \
             uram/hello_uram_tile.v uram/hilbert_8x8.v uram/q4_router.v \
             uram/uram_treeseracto_108k.v fpga/hello_soc.v

all: fpga hk1 kernel test audit

fpga: uram
	@mkdir -p artifacts/local
	$(IVERILOG) -g2005 -Wall -s top_tb -o artifacts/local/hello_soc_v3.vvp $(FPGA_SRCS) fpga/top_tb.v
	$(VVP) artifacts/local/hello_soc_v3.vvp | tee artifacts/local/sim_fpga_v3.log
	@grep -q "RESULT pass=21 fail=0" artifacts/local/sim_fpga_v3.log
	$(IVERILOG) -g2005 -Wall -s top_tb_legacy -o artifacts/local/hello_soc_v2.vvp $(FPGA_SRCS) fpga/top_tb_legacy.v
	$(VVP) artifacts/local/hello_soc_v2.vvp | tee artifacts/local/sim_fpga_v2.log
	@grep -q "RESULT pass=19 fail=0" artifacts/local/sim_fpga_v2.log

uram: treeseracto peta
	@mkdir -p artifacts/local
	$(IVERILOG) -g2005 -Wall -s hello_uram_tile -o artifacts/local/uram_syntax.vvp \
		uram/hilbert_swizzle.v uram/uram_banked_sram.v uram/gpu_simd_core.v uram/hello_uram_tile.v

treeseracto:
	@mkdir -p artifacts/local
	$(IVERILOG) -g2005 -Wall -s tb_treeseracto_108k -o artifacts/local/treeseracto.vvp \
		uram/hilbert_8x8.v uram/q4_router.v uram/uram_treeseracto_108k.v uram/tb_treeseracto_108k.v
	$(VVP) artifacts/local/treeseracto.vvp | tee artifacts/local/sim_treeseracto.log
	@grep -q "RESULT pass=13 fail=0" artifacts/local/sim_treeseracto.log

peta:
	@mkdir -p artifacts/local
	$(IVERILOG) -g2005 -Wall -s tb_systolic_8x8 -o artifacts/local/systolic_8x8.vvp \
		rtl/systolic_8x8_int8.v tb/tb_systolic_8x8.v
	$(VVP) artifacts/local/systolic_8x8.vvp | tee artifacts/local/sim_systolic_8x8.log
	@grep -q "RESULT pass=65 fail=0" artifacts/local/sim_systolic_8x8.log
	$(IVERILOG) -g2005 -Wall -s treeseracto_peta_tile -o artifacts/local/peta_tile_syntax.vvp \
		rtl/q4_router.v rtl/systolic_8x8_int8.v rtl/treeseracto_peta_tile.v

hk1:
	$(MAKE) -C hk1 parity | tee artifacts/local/hk1_parity.log

kernel:
	$(MAKE) -C kernel clean all | tee artifacts/local/kernel_build.log
	cp -f kernel/hello_os.elf kernel/hello_os.bin kernel/hello_os.hex artifacts/local/

test:
	pytest -p no:cacheprovider -q cudaq/test_meru_hilbert_quantum.py scripts/test_scripts.py

audit:
	python3 scripts/leak_audit.py

cuda:
	@mkdir -p artifacts/local
	$(NVCC) -O3 -arch=$(NVCC_ARCH) cuda/sim_hello_l4.cu -o artifacts/local/sim_hello_l4

cuda-q8:
	@mkdir -p artifacts/local
	$(NVCC) -O3 -arch=$(NVCC_ARCH) cuda/sim_treeseracto_q8.cu -o artifacts/local/sim_treeseracto_q8

asap7:
	@echo "[INFO] Ejecutar dentro de OpenROAD-flow-scripts con DESIGN_CONFIG=asap7/config_uram_soc.mk"

clean:
	rm -f artifacts/local/*.vvp artifacts/local/sim_*.log
	$(MAKE) -C kernel clean
