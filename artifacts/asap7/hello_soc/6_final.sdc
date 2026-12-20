###############################################################################
# Created by write_sdc
###############################################################################
current_design hello_soc
###############################################################################
# Timing Constraints
###############################################################################
create_clock -name sys_clk -period 2000.0000 [get_ports {clk}]
set_propagated_clock [get_clocks {sys_clk}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[0]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[10]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[11]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[12]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[13]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[14]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[15]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[1]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[2]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[3]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[4]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[5]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[6]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[7]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[8]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_addr[9]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_re}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_valid}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_wdata[0]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_wdata[1]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_wdata[2]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_wdata[3]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_wdata[4]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_wdata[5]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_wdata[6]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_wdata[7]}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_we}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {rst_n}]
set_input_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {uart_rx}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_rdata[0]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_rdata[1]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_rdata[2]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_rdata[3]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_rdata[4]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_rdata[5]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_rdata[6]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_rdata[7]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {bus_ready}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {gpio[0]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {gpio[1]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {gpio[2]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {gpio[3]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {gpio[4]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {gpio[5]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {gpio[6]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {gpio[7]}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {kill_n}]
set_output_delay 400.0000 -clock [get_clocks {sys_clk}] -add_delay [get_ports {uart_tx}]
###############################################################################
# Environment
###############################################################################
###############################################################################
# Design Rules
###############################################################################
