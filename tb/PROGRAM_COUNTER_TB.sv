`timescale 1ns/1ps
module PROGRAM_COUNTER_TB;
	`include "tb/check.svh"

	logic clock = 0, reset, enable;
	logic [31:0] pc_next, pc, expected;
	logic        ValidF, valid;

	PROGRAM_COUNTER DUT (.*);

	always #5 clock = !clock;

	initial
	begin
		reset = 1; enable = 0; pc_next = 32'h40;
		@(negedge clock);
		expected = 32'hFFFFFFFC; valid = 0;
		`CHECK(pc, expected, "reset without enable")
		`CHECK(ValidF, valid, "ValidF reset")
		for(int i = 0; i < 1000; i++)
		begin
			reset = ($urandom % 10 == 0); enable = $urandom; pc_next = $urandom;
			@(posedge clock);
			if(reset) begin expected = 32'hFFFFFFFC; valid = 0; end
			else if(enable) begin expected = pc_next; valid = 1; end
			@(negedge clock);
			`CHECK(pc, expected, "pc")
			`CHECK(ValidF, valid, "ValidF")
		end
		`FINISH
	end
endmodule
