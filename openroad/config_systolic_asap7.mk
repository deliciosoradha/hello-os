# OpenROAD ASAP7 7 nm — Caracterización de 1 arreglo sistólico 8x8 INT8 (64 MACs = 128 ops/ciclo)
# Multiplicar área/potencia x16 para 1 Tile Treeseracto y x4,096 para Super-Treeseracto Q8 (1.048 PetaOPS @ 2 GHz).
export PLATFORM       = asap7
export DESIGN_NAME    = systolic_8x8_int8
export VERILOG_FILES  = $(DESIGN_HOME)/src/$(DESIGN_NAME)/systolic_8x8_int8.v
export SDC_FILE       = $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NAME)/constraint.sdc
export CORE_UTILIZATION = 50
export PLACE_DENSITY    = 0.62
export TNS_END_PERCENT  = 100
