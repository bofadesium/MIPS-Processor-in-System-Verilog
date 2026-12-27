`timescale 1ns/1ps
module BRANCH_UNIT_TB;
	`include "tb/check.svh"

	logic BranchEqM, BranchNeM, ZeroM, PCSrcM;

	BRANCH_UNIT DUT (.*);

	task automatic try(input logic eq, ne, zero, expected);
		BranchEqM = eq; BranchNeM = ne; ZeroM = zero;
		#1 `CHECK(PCSrcM, expected, "PCSrcM")
	endtask

	initial
	begin
		try(0, 0, 0, 0); // not a branch
		try(0, 0, 1, 0);
		try(1, 0, 0, 0); // beq
		try(1, 0, 1, 1);
		try(0, 1, 0, 1); // bne
		try(0, 1, 1, 0);
		`FINISH
	end
endmodule
