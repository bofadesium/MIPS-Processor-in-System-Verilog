`timescale 1ns/1ps
module IF_ID_TB;
	`include "tb/check.svh"

	logic        clock = 0, reset, flush, enable, ValidD, valid;
	logic [31:0] PCPlus4F, PCPlus4D, pc;

	IF_ID DUT (.*);

	always #5 clock = !clock;

	initial
	begin
		reset = 1; flush = 0; enable = 1; PCPlus4F = 4;
		@(negedge clock);
		valid = 0; pc = 4;
		`CHECK(ValidD, 1'b0, "reset")
		for(int i = 0; i < 2000; i++)
		begin
			reset = ($urandom % 16 == 0); flush = ($urandom % 4 == 0); enable = $urandom; PCPlus4F = $urandom;
			@(posedge clock);
			if(reset || flush) valid = 0;
			else if(enable) valid = 1;
			if(enable) pc = PCPlus4F;
			@(negedge clock);
			`CHECK(ValidD, valid, "ValidD")
			if(valid) `CHECK(PCPlus4D, pc, "PCPlus4D")
		end
		`FINISH
	end
endmodule
