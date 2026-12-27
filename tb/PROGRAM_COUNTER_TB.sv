`timescale 1ns/1ps
module PROGRAM_COUNTER_TB;
	`include "tb/check.svh"

	logic clock = 0, reset, enable;
	logic [31:0] pc_next, pc, expected;

	PROGRAM_COUNTER DUT (.*);

	always #5 clock = !clock;

	initial
	begin
		reset = 1; enable = 0; pc_next = 32'h40;
		@(negedge clock);
		expected = 0;
		`CHECK(pc, expected, "reset without enable")
		for(int i = 0; i < 1000; i++)
		begin
			reset = ($urandom % 10 == 0); enable = $urandom; pc_next = $urandom;
			@(posedge clock);
			if(reset) expected = 0;
			else if(enable) expected = pc_next;
			@(negedge clock);
			`CHECK(pc, expected, "pc")
		end
		`FINISH
	end
endmodule
