# Quartus Prime Lite 18.1 Synthesis, Place & Route, and Timing Analysis
# Target: Intel Cyclone IV E EP4CE115F29C7 (Synthesizing riscv_core)
package require ::quartus::project
package require ::quartus::flow

set proj_name "riscv_core"
set top_mod   "riscv_core"
set build_dir "build_quartus"

file mkdir $build_dir
cd $build_dir

if {[project_exists $proj_name]} {
    project_open -revision $proj_name $proj_name
} else {
    project_new -revision $proj_name $proj_name
}

set_global_assignment -name FAMILY "Cyclone IV E"
set_global_assignment -name DEVICE EP4CE115F29C7
set_global_assignment -name TOP_LEVEL_ENTITY $top_mod
set_global_assignment -name SEARCH_PATH ../rtl
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/regfile.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/imm_gen.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/alu.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/decoder.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/forwarding_unit.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/hazard_unit.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/riscv_core.sv
set_global_assignment -name SDC_FILE ../constraints/cyclone4e.sdc
set_global_assignment -name NUM_PARALLEL_PROCESSORS ALL

execute_module -tool map
execute_module -tool fit
execute_module -tool sta

file mkdir ../reports
foreach f [list "${proj_name}.map.summary" "${proj_name}.fit.summary" "${proj_name}.sta.summary" "${proj_name}.sta.rpt"] {
    if {[file exists $f]} {
        file copy -force $f "../reports/$f"
    }
}

project_close
puts "QUARTUS RISCV_CORE SYNTHESIS & STA COMPLETE."
