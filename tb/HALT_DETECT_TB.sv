`timescale 1ns/1ps
module HALT_DETECT_TB;
	`include "tb/check.svh"

	logic        clock = 0, reset, PCSrcM, halted;
	logic [15:0] immediateE;

	HALT_DETECT DUT (.*);

	always #5 clock = !clock;

	// the branch is in EX for one clock and in MEM for the next
	task automatic branch(input logic [15:0] offset, input logic taken, expected);
		immediateE = offset; PCSrcM = 0;
		@(negedge clock);
		immediateE = 16'h1234; PCSrcM = taken;
		@(negedge clock);
		PCSrcM = 0;
		@(negedge clock);
		`CHECK(halted, expected, "halted")
	endtask

	initial
	begin
		reset = 1; PCSrcM = 0; immediateE = 0;
		repeat(2) @(negedge clock);
		reset = 0;
		`CHECK(halted, 1'b0, "after reset")
		branch(16'hFFF7, 1, 0); // back, but not to itself
		branch(16'h0000, 1, 0);
		branch(16'hFFFF, 0, 0); // addi with -1 looks like this too
		for(int i = 0; i < 16; i++)
			branch(16'hFFFF ^ (16'd1 << i), 1, 0);
		branch(16'hFFFF, 1, 1);
		branch(16'h0003, 0, 1); // stays on
		reset = 1;
		@(negedge clock);
		reset = 0;
		`CHECK(halted, 1'b0, "second reset")
		// reset asserted while a self-branch is taken must still clear halted
		immediateE = 16'hFFFF; PCSrcM = 0; reset = 0;
		@(negedge clock);
		immediateE = 16'hFFFF; PCSrcM = 1; reset = 1;
		@(negedge clock);
		reset = 0; PCSrcM = 0;
		`CHECK(halted, 1'b0, "reset during self-branch")
		branch(16'hFFFF, 1, 1);
		`FINISH
	end
endmodule
