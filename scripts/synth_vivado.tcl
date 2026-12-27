# AMD Vivado Synthesis & Timing Script (Artix-7 Arty A7-35T)
set part "xc7a35ticsg324-1L"
set top  "riscv_core"
file mkdir reports/vivado

read_verilog -sv rtl/regfile.sv rtl/imm_gen.sv rtl/alu.sv rtl/decoder.sv rtl/forwarding_unit.sv rtl/hazard_unit.sv rtl/riscv_core.sv
read_xdc constraints/arty_a7.xdc

synth_design -top $top -part $part -include_dirs rtl
report_utilization -file reports/vivado/utilization_synth.rpt
report_timing_summary -file reports/vivado/timing_synth.rpt
