# OpenROAD-flow-scripts (ORFS) configuration for hk1_top on GT2N (2 nm GAAFET + BSPDN)
export DESIGN_NICKNAME = hk1_top
export DESIGN_NAME     = hk1_top
export PLATFORM        = gt2n

export VERILOG_FILES = \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/mod108.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/hilbert2d.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/rfc_mac.v \
    $(DESIGN_HOME)/src/$(DESIGN_NICKNAME)/hk1_top.v

export SDC_FILE = $(DESIGN_HOME)/$(PLATFORM)/$(DESIGN_NICKNAME)/constraint.sdc

export CORE_UTILIZATION  = 35
export CORE_ASPECT_RATIO = 1
export CORE_MARGIN       = 1
export PLACE_DENSITY     = 0.45
export SYNTH_HIERARCHICAL = 0
export TNS_END_PERCENT   = 100
export ENABLE_PLACE_REPAIR_TIMING = 1
export ENABLE_DPO = 1
export GPL_TIMING_DRIVEN = 1
export SKIP_INCREMENTAL_REPAIR = 0
export MAX_ROUTING_LAYER = M7
