`timescale 1ns/1ps
module SIGN_EXTEND_TB;
	`include "tb/check.svh"

	logic [15:0] immediate;
	logic [31:0] extended;
	int          value;

	SIGN_EXTEND DUT (.*);

	initial
	begin
		for(value = -32768; value < 32768; value++)
		begin
			immediate = value[15:0];
			#1 `CHECK(extended, value, "extended")
		end
		`FINISH
	end
endmodule
