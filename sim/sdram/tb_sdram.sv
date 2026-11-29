// SDRAM controller test: a core paused and resumed (savestates) at random moments, with
// regular CPU clkref in between (12 or 48 clocks) and 16-clock ticks during the pause.
// Checks the command timing (tRFC, tRC), that no read is lost and that steady running
// never delays a cycle. sim/sdram/run.sh builds it.
`timescale 1ns/1ps
module tb;
reg clk = 0, clkref = 0, init = 1;
always #1 clk = ~clk;
wire [15:0] DQ; wire [12:0] A; wire DQML, DQMH, nWE, nCAS, nRAS, nCS, CKE, SCLK; wire [1:0] BA;
reg [24:0] raddr = 0, waddr = 0; reg rd = 0, we = 0, we_req = 0; reg [15:0] din = 0;
wire rd_rdy, we_ack; wire [7:0] dout;
sdram dut(.SDRAM_DQ(DQ), .SDRAM_A(A), .SDRAM_DQML(DQML), .SDRAM_DQMH(DQMH), .SDRAM_BA(BA), .SDRAM_nCS(nCS),
  .SDRAM_nWE(nWE), .SDRAM_nRAS(nRAS), .SDRAM_nCAS(nCAS), .SDRAM_CKE(CKE), .SDRAM_CLK(SCLK),
  .init(init), .clk(clk), .clkref(clkref), .raddr(raddr), .rd(rd), .rd_rdy(rd_rdy), .dout(dout),
  .waddr(waddr), .din(din), .we(we), .we_req(we_req), .we_ack(we_ack));
// command checker: ACTIVE or REFRESH must be >= 6 clocks after a REFRESH
int last_act = -100, rc_viol = 0;
int t = 0, last_ref = -100, viol = 0, acts = 0, refs = 0, lates = 0;
always @(posedge clk) begin
  t++;
  if ({nRAS,nCAS,nWE} == 3'b001) begin if (t - last_ref < 6) viol++; last_ref = t; refs++; end
  if ({nRAS,nCAS,nWE} == 3'b011) begin if (t - last_ref < 6) begin viol++; $display("violation at %0d (refresh at %0d)", t, last_ref); end acts++; if (t - last_act < 6) rc_viol++; last_act = t; end
  if (dut.late && !dut.late_q) begin lates++; if (running) run_lates++; end
end
// clkref: clk_sys = clk/2; ce every 6 clk_sys (12 clk) or 24 (48 clk); ticks every 8 clk_sys (16 clk)

int period = 12, reqs = 0, served = 0;
int pend = 0, pq, psr, plate, lost = 0, stalls = 0, run_lates = 0; bit running = 0;
string ring[$];
always @(posedge clk) begin
  ring.push_back($sformatf("t%0d ref%b rd%b q%0d sr%0d late%b req%b wr%b rdy%b cmd%b", t, clkref, rd, dut.q, dut.since_ref, dut.late, dut.ram_req, dut.wr, rd_rdy, {nRAS,nCAS,nWE}));
  if (ring.size() > 40) void'(ring.pop_front());
end
task automatic ce_pulse(input bit req, input bit wr);
  @(posedge clk);
  if (pend && rd_rdy) begin lost++; $display("lost read"); end
  if (pend && !rd_rdy) begin
    // the CPU waits: same read again
    stalls++;
    clkref <= 1; rd <= 1; we <= 0;
    @(posedge clk); @(posedge clk); clkref <= 0; rd <= 0;
    return;
  end
  pend = req & !wr;
  clkref <= 1; rd <= req & !wr; we <= req & wr; raddr <= $urandom; waddr <= $urandom; din <= $urandom;
  @(posedge clk); @(posedge clk); clkref <= 0; rd <= 0; we <= 0;
  if (req && !wr) reqs++;
endtask
always @(posedge clk) if (dut.q == 4'd7 && dut.ram_req && !dut.wr) begin served++; pend = 0; end
initial begin
  repeat (20) @(posedge clk);
  init <= 0;
  repeat (1000) @(posedge clk);
  for (int k = 0; k < 400; k++) begin
    // run: regular CPU pulses
    period = (k % 3 == 0) ? 48 : 12;
    for (int i = 0; i < 30; i++) begin
      running = (i > 1);
      ce_pulse($urandom % 3 != 0, $urandom % 5 == 0);
      repeat (period - 3) @(posedge clk);
    end
    // pause: ticks every 16 for a while, then nothing, then resume at a random time
    running = 0;
    for (int i = 0; i < 10; i++) begin ce_pulse(0, 0); repeat (13) @(posedge clk); end
    repeat ($urandom % 40) @(posedge clk);
  end
  $display("refreshes %0d actives %0d violations %0d (ACTIVE-ACTIVE %0d) late starts %0d (in steady running %0d) reads %0d served %0d lost %0d CPU waits %0d", refs, acts, viol, rc_viol, lates, run_lates, reqs, served, lost, stalls);
  $finish;
end
endmodule
