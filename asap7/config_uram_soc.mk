# OpenROAD-flow-scripts (ORFS) — hello_soc v3 + URAM-GPU + Treeseracto mini ASIC
export DESIGN_NICKNAME = hello_soc
export DESIGN_NAME     = hello_soc
export PLATFORM        = asap7

export VERILOG_FILES = \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/uart_tx.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/uart_rx.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/hilbert_swizzle.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/uram_banked_sram.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/gpu_simd_core.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/hello_uram_tile.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/hilbert_8x8.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/q4_router.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/uram_treeseracto_108k.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/hello_soc.v

export SDC_FILE = $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NICKNAME)/constraint.sdc
export CORE_UTILIZATION = 50
export CORE_ASPECT_RATIO = 1
export CORE_MARGIN = 2
export PLACE_DENSITY = 0.62
export SYNTH_HIERARCHICAL = 0
export TNS_END_PERCENT = 100
export VERILOG_DEFINES = -DURAM_TS_SLOTS=4
