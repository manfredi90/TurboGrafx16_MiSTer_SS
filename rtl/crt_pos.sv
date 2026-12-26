// Picture position on a 15 kHz CRT: the syncs move, the picture does not.
//
// Line, frame and front porch are measured on the signals themselves, so there is nothing
// to set per core or per video mode. The syncs come out as they went in, moved by a fixed
// time: later moves the picture left/up, earlier (that is later, by one line or frame less
// the shift) moves it right/down. Width and refresh do not change. The shift to the right
// and down ends where the front porch ends: a sync never falls inside the picture. With
// both positions at 0 the syncs go straight through.
//
// The vertical sync is counted in half lines, enough for the two fields of an interlaced
// picture; the horizontal one in clocks.

module crt_pos
#(
	parameter HSTEP = 16       // clocks per step of hpos
)
(
	input              clk,
	input              enable,
	input signed [3:0] hpos,   // -8..7 steps, positive: right
	input signed [3:0] vpos,   // -8..7 lines, positive: down

	input              hs_in,  // positive pulses, up to 511 clocks
	input              vs_in,
	input              hbl,
	input              vbl,

	output             hs_out,
	output             vs_out
);



// horizontal: line, sync and front porch in clocks
reg         hs_d, hbl_d, hfp_run;
reg  [12:0] hcnt, hper;
reg   [8:0] hwid, hfp_cnt, hfp;
wire        hs_rise = ~hs_d & hs_in;

always @(posedge clk) begin
	hs_d  <= hs_in;
	hbl_d <= hbl;

	hcnt <= hcnt + 1'd1;
	if(hs_rise) begin hper <= hcnt + 1'd1; hcnt <= 0; end
	if(hs_d & ~hs_in) hwid <= hcnt[8:0];

	if(~&hfp_cnt) hfp_cnt <= hfp_cnt + 1'd1;
	if(hbl & ~hbl_d) begin hfp_cnt <= 1; hfp_run <= 1; end
	if(hs_rise & hfp_run) begin hfp <= hfp_cnt; hfp_run <= 0; end
end

wire signed [9:0] hs_want = hpos * $signed(7'(HSTEP));
wire signed [9:0] hs_max  = $signed({1'b0, hfp});
reg  signed [9:0] hsh;
reg        [12:0] hdly;
reg               hstart;
always @(posedge clk) begin
	hsh    <= ((hs_want > hs_max) ? hs_max : hs_want) + 10'sd3; // 3 clocks from a count to the output
	hdly   <= (hsh[9] ? 13'd0 : hper) - 13'(hsh);
	hstart <= (hcnt == hdly);
end

// the moved line: its sync and its half
reg [12:0] ocnt;
reg        hs_o;
wire       otick = hstart || (ocnt == hper[12:1] - 1'd1);
always @(posedge clk) begin
	ocnt <= ocnt + 1'd1;
	if(ocnt == hwid) hs_o <= 0;
	if(hstart) begin ocnt <= 0; hs_o <= 1; end
end

// vertical: half lines, looked at in the middle of each, away from the edges
reg         tick, vs_q;
reg   [9:0] vcnt, vper, vdly;
reg   [4:0] vwid, vleft;
reg   [3:0] vfp_cnt;
reg   [2:0] vfp, vfp_old;
reg         vs_o;
wire  [2:0] vfp_min = (vfp < vfp_old) ? vfp : vfp_old;
wire signed [3:0] vsh = (vpos > $signed({1'b0, vfp_min})) ? $signed({1'b0, vfp_min}) : vpos;

always @(posedge clk) begin
	tick <= (hcnt == hper[12:2]) || (hcnt == hper[12:1] + hper[12:2]);
	if(tick) begin
		vs_q <= vs_in;
		vcnt <= vcnt + 1'd1;
		if(~vs_q & vs_in) begin
			vper    <= vcnt + 1'd1;
			vcnt    <= 0;
			vfp     <= vfp_cnt ? 3'((vfp_cnt - 1'd1) >> 1) : 3'd0;
			vfp_old <= vfp;
		end
		if(vs_q & ~vs_in) vwid <= vcnt[4:0];

		if(~vbl) vfp_cnt <= 0;
		else if(~&vfp_cnt) vfp_cnt <= vfp_cnt + 1'd1;
	end

	vdly <= (vsh[3] ? 10'd0 : vper) - {{5{vsh[3]}}, vsh, 1'b1};
	if(otick) begin
		if(vcnt == vdly) begin vs_o <= 1; vleft <= vwid; end
		else if(vleft) vleft <= vleft - 1'd1;
		else vs_o <= 0;
	end
end

wire on = enable && (hpos || vpos);
assign hs_out = on ? hs_o : hs_in;
assign vs_out = on ? vs_o : vs_in;

endmodule
