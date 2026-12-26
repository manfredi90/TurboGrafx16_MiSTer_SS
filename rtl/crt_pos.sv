// Picture position on a 15 kHz CRT: the syncs move, the picture does not.
//
// Line, frame and front porch are measured on the signals themselves, so there is nothing
// to set per core or per video mode. The syncs come out as they went in, moved by a fixed
// time: later moves the picture left/up, earlier (that is later, by one line or frame less
// the shift) moves it right/down. Width and refresh do not change. The shift to the right
// and down ends where the front porch ends: a sync never falls inside the picture. With
// both positions at 0 the syncs go straight through.

module crt_pos
#(
	parameter HSTEP = 16       // clocks per step of hpos
)
(
	input              clk,
	input              enable,
	input signed [3:0] hpos,   // -8..7 steps, positive: right
	input signed [3:0] vpos,   // -8..7 lines, positive: down

	input              hs_in,  // positive pulses
	input              vs_in,
	input              hbl,
	input              vbl,

	output             hs_out,
	output             vs_out
);

localparam LAT = 3;            // clocks from a count to the output

reg         hs_d, vs_d, hbl_d;
reg  [12:0] hcnt, hper, hwid;
reg  [20:0] vcnt, vper, vwid;
wire        hs_rise = ~hs_d & hs_in;
wire        vs_rise = ~vs_d & vs_in;

// front porch: clocks from the end of the line to its sync, whole lines from the first
// blank one to the vertical sync (the shorter of the last two fields)
reg   [8:0] hfp_cnt, hfp;
reg         hfp_run;
reg   [3:0] vfp_cnt, vfp, vfp_old;

always @(posedge clk) begin
	hs_d  <= hs_in;
	vs_d  <= vs_in;
	hbl_d <= hbl;

	if(~&hcnt) hcnt <= hcnt + 1'd1;
	if(~&vcnt) vcnt <= vcnt + 1'd1;
	if(hs_rise) begin hper <= hcnt + 1'd1; hcnt <= 0; end
	if(vs_rise) begin vper <= vcnt + 1'd1; vcnt <= 0; end
	if(hs_d & ~hs_in) hwid <= hcnt + 1'd1;
	if(vs_d & ~vs_in) vwid <= vcnt + 1'd1;

	if(~&hfp_cnt) hfp_cnt <= hfp_cnt + 1'd1;
	if(hbl & ~hbl_d) begin hfp_cnt <= 1; hfp_run <= 1; end
	if(hs_rise & hfp_run) begin hfp <= hfp_cnt; hfp_run <= 0; end

	if(~vbl) vfp_cnt <= 0;
	else if(hs_rise & ~&vfp_cnt) vfp_cnt <= vfp_cnt + 1'd1;
	if(vs_rise) begin vfp <= vfp_cnt - |vfp_cnt; vfp_old <= vfp; end
end

// shift in clocks, positive: later
wire         [3:0] vfp_min = (vfp < vfp_old) ? vfp : vfp_old;
wire signed [12:0] hs_want = hpos * $signed(13'(HSTEP));
reg  signed [12:0] hsh;
reg   signed [3:0] vsh;
reg  signed [21:0] sh, sv;
reg         [12:0] hdly;
reg         [20:0] vdly;

always @(posedge clk) begin
	hsh  <= (hs_want > $signed({4'd0, hfp})) ? $signed({4'd0, hfp}) : hs_want;
	vsh  <= (vpos > $signed({1'b0, vfp_min})) ? $signed(vfp_min) : vpos;
	sh   <= -hsh - LAT;
	sv   <= sh - vsh * $signed({1'b0, hper});
	hdly <= sh[21] ? 13'(hper + sh[12:0]) : sh[12:0];
	vdly <= sv[21] ? 21'(vper + sv[20:0]) : sv[20:0];
end

wire hs_o, vs_o;
crt_pos_pulse #(13) h(clk, hcnt, hdly, hwid, hs_o);
crt_pos_pulse #(21) v(clk, vcnt, vdly, vwid, vs_o);

wire on = enable && (hpos || vpos);
assign hs_out = on ? hs_o : hs_in;
assign vs_out = on ? vs_o : vs_in;

endmodule

module crt_pos_pulse #(parameter W = 13)
(
	input         clk,
	input [W-1:0] cnt,
	input [W-1:0] dly,
	input [W-1:0] wid,
	output reg    out = 0
);

reg         start = 0;
reg [W-1:0] left = 0;

always @(posedge clk) begin
	start <= (cnt == dly);
	if(start) begin
		out  <= 1;
		left <= wid;
	end
	else if(left) begin
		left <= left - 1'd1;
		if(left == 1) out <= 0;
	end
end

endmodule
