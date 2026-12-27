`timescale 1ns/1ps
module BUTTON_CONTROL_TB;
	`include "tb/check.svh"

	logic clock = 0, reset, wr_en, btn, r_en, w_en;

	BUTTON_CONTROL DUT (.*);

	always #5 clock = !clock;

	task automatic press(input logic write);
		wr_en = write; btn = 1;
		@(negedge clock);
		btn = 0;
		`CHECK({w_en, r_en}, write ? 2'b10 : 2'b01, "the clock after a press")
		repeat(3) begin @(negedge clock); `CHECK({w_en, r_en}, 2'b00, "one clock only") end
	endtask

	initial
	begin
		reset = 1; wr_en = 1; btn = 1;
		@(negedge clock);
		@(negedge clock);
		`CHECK({w_en, r_en}, 2'b00, "reset wins")
		reset = 0; btn = 0;
		repeat(3) begin @(negedge clock); `CHECK({w_en, r_en}, 2'b00, "no press") end
		press(1); press(0); press(0); press(1); press(1);
		`FINISH
	end
endmodule
