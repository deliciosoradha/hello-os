# OpenROAD GT2N 2 nm (GAAFET + BSPDN) — Caracterización de systolic_8x8_int8 rumbo a 2 GHz
export PLATFORM       = gt2n
export DESIGN_NAME    = systolic_8x8_int8
export VERILOG_FILES  = $(DESIGN_HOME)/src/$(DESIGN_NAME)/systolic_8x8_int8.v
export SDC_FILE       = $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NAME)/constraint.sdc
export CORE_UTILIZATION = 50
export PLACE_DENSITY    = 0.65
export TNS_END_PERCENT  = 100
