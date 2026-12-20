# OpenROAD ASAP7 7 nm — Síntesis de uram_treeseracto_108k en modo mini (sin macro SRAM)
# Para GDSII completo de 108 KiB en ASIC, sustituir g_vertex.mem por macro FakeRAM / OpenRAM.
export PLATFORM       = asap7
export DESIGN_NAME    = uram_treeseracto_108k
export VERILOG_FILES  = $(DESIGN_HOME)/src/$(DESIGN_NAME)/hilbert_8x8.v \
                        $(DESIGN_HOME)/src/$(DESIGN_NAME)/q4_router.v \
                        $(DESIGN_HOME)/src/$(DESIGN_NAME)/uram_treeseracto_108k.v
export SDC_FILE       = $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NAME)/constraint.sdc
export VERILOG_DEFINES = -DURAM_TS_SLOTS=4
export CORE_UTILIZATION = 45
export PLACE_DENSITY    = 0.60
