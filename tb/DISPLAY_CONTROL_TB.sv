`timescale 1ns/1ps
module DISPLAY_CONTROL_TB;
	`include "tb/check.svh"

	logic            clock = 0, load_mode, select_data, lower, valid, show_upper;
	logic [7:0]      load_address, index;
	logic [15:0]     switches;
	logic [31:0]     value;
	logic [7:0][4:0] digit;

	DISPLAY_CONTROL DUT (.*);

	always #5 clock = !clock;

	localparam logic [4:0] BLANK = 16, DASH = 17, H = 18, L = 19, I = 1, D = 13;

	function automatic logic [19:0] four(input logic [15:0] n);
		four = {1'b0, n[15:12], 1'b0, n[11:8], 1'b0, n[7:4], 1'b0, n[3:0]};
	endfunction

	initial
	begin
		for(int i = 0; i < 1000; i++)
		begin
			{load_mode, select_data, lower, valid, show_upper} = $urandom;
			load_address = $urandom; index = $urandom; switches = $urandom; value = $urandom;
			@(negedge clock);
			if(load_mode)
				`CHECK(digit, {1'b0, load_address[7:4], 1'b0, load_address[3:0], select_data ? D : I, lower ? L : H, four(switches)}, "loading")
			else if(valid)
				`CHECK(digit, {1'b0, index[7:4], 1'b0, index[3:0], BLANK, BLANK, four(show_upper ? value[31:16] : value[15:0])}, "result")
			else
				`CHECK(digit, {DASH, DASH, BLANK, BLANK, DASH, DASH, DASH, DASH}, "running")
		end
		`FINISH
	end
endmodule
