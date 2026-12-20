# OpenROAD-flow-scripts (ORFS) configuration for hk1_top on ASAP7 (7 nm FinFET)
export DESIGN_NAME = hk1_top
export PLATFORM    = asap7

export VERILOG_FILES = \
    $(DESIGN_HOME)/src/hk1_top/mod108.v \
    $(DESIGN_HOME)/src/hk1_top/hilbert2d.v \
    $(DESIGN_HOME)/src/hk1_top/rfc_mac.v \
    $(DESIGN_HOME)/src/hk1_top/hk1_top.v

export SDC_FILE = $(DESIGN_HOME)/$(PLATFORM)/hk1_top/constraint.sdc

export CORE_UTILIZATION = 38
export CORE_ASPECT_RATIO = 1
export CORE_MARGIN = 2
export PLACE_DENSITY = 0.55
export SYNTH_HIERARCHICAL = 0
export TNS_END_PERCENT = 100
export ENABLE_PLACE_REPAIR_TIMING = 1
export ENABLE_DPO = 1
export GPL_TIMING_DRIVEN = 1
export SKIP_INCREMENTAL_REPAIR = 0
