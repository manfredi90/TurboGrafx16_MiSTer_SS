#!/bin/sh
# SDRAM controller: no cycle within tRFC of a refresh when clkref starts again after a pause
# (a core held for a savestate), no request lost, steady running unchanged. Needs Verilator 5.
set -e
cd "$(dirname "$0")"
rm -rf obj && mkdir obj
# Verilator: no tristate bus, and the registers declared in the always block are moved out
python3 - <<'PY'
s = open('../../rtl/sdram.v').read()
s = s.replace("inout  reg [15:0] SDRAM_DQ", "output reg [15:0] SDRAM_DQ").replace("16'hZZZZ", "16'h0000")
s = s.replace("always @(posedge clk) begin\n\treg [4:0] reset=5'h1f;\n\treg init_old=0;",
              "reg [4:0] reset=5'h1f;\nreg init_old=0;\nalways @(posedge clk) begin")
s = s.replace("always @(posedge clk) begin\r\n\treg [4:0] reset=5'h1f;\r\n\treg init_old=0;",
              "reg [4:0] reset=5'h1f;\r\nreg init_old=0;\r\nalways @(posedge clk) begin")
s = s.replace("reg        late = 0, l_rd, l_we;", "reg        late = 0, l_rd, l_we;\nreg late_q = 0; always @(posedge clk) late_q <= late;")
open('obj/sdram.v', 'w').write(s)
PY
verilator --binary --timing -Wno-fatal -Wno-WIDTH -Wno-CASEX -Wno-CASEINCOMPLETE -Wno-BLKANDNBLK \
  --Mdir obj --top-module tb -o tb_sdram tb_sdram.sv obj/sdram.v altddio_out_stub.v > obj/build.log 2>&1 || { cat obj/build.log; exit 1; }
obj/tb_sdram | tee obj/out.txt
grep -q "violations 0 (ACTIVE-ACTIVE 0)" obj/out.txt && grep -q "in steady running 0" obj/out.txt && grep -q "lost 0" obj/out.txt
