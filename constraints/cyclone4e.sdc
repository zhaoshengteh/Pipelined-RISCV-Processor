# TimeQuest SDC Timing Constraints — Pipelined RV32I Core (50 MHz)
create_clock -name sys_clk -period 20.000 [get_ports {clk}]
derive_clock_uncertainty
set_false_path -from [get_ports {rst_n}]
