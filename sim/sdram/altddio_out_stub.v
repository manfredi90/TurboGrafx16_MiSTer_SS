module altddio_out #(parameter extend_oe_disable="", intended_device_family="", invert_output="", lpm_hint="", lpm_type="", oe_reg="", power_up_high="", width=1)
(input [width-1:0] datain_h, datain_l, input outclock, output [width-1:0] dataout, input aclr, aset, oe, outclocken, sclr, sset);
assign dataout = datain_h;
endmodule
