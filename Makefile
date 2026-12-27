PYTHON    ?= python3
VERILATOR ?= verilator
YOSYS     ?= yosys

CORE_SRCS = rtl/regfile.sv rtl/imm_gen.sv rtl/alu.sv rtl/decoder.sv \
            rtl/forwarding_unit.sv rtl/hazard_unit.sv rtl/riscv_core.sv

.PHONY: all sim lint yosys clean

all: lint sim

sim:
	$(PYTHON) verification/run_regression.py

lint:
	$(VERILATOR) --lint-only -Wall -Irtl --top-module riscv_core $(CORE_SRCS)

yosys:
	mkdir -p reports
	$(YOSYS) -p "read_verilog -sv -Irtl $(CORE_SRCS); synth -top riscv_core; stat" | tee reports/yosys_stat.rpt

clean:
	rm -rf results/*.vvp results/*.vcd results/*.hex results/*.txt build_quartus
