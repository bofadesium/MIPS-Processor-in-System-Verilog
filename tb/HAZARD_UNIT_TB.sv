`timescale 1ns/1ps
module HAZARD_UNIT_TB;
	`include "tb/check.svh"

	logic       MemtoRegE, PCSrcM;
	logic [4:0] RsD, RtD, RtE;
	logic       EnablePC, EnableD, FlushD, FlushE, FlushM;

	HAZARD_UNIT DUT (.*);

	// expected: EnablePC EnableD FlushD FlushE FlushM
	task automatic try(input logic load, input logic [4:0] rs, rt, dest, input logic branch, input logic [4:0] expected);
		MemtoRegE = load; RsD = rs; RtD = rt; RtE = dest; PCSrcM = branch;
		#1;
		`CHECK(EnablePC, expected[4], "EnablePC")
		`CHECK(FlushD, expected[2], "FlushD")
		`CHECK(FlushE, expected[1], "FlushE")
		`CHECK(FlushM, expected[0], "FlushM")
		if(!branch) `CHECK(EnableD, expected[3], "EnableD") // a flush throws ID away, so holding it or not is the same
	endtask

	initial
	begin
		for(int rs = 0; rs < 32; rs++)
			for(int rt = 0; rt < 32; rt++)
				for(int dest = 0; dest < 32; dest++)
				begin
					try(0, rs, rt, dest, 0, 5'b11000);
					try(1, rs, rt, dest, 0, (dest != 0 && (dest == rs || dest == rt)) ? 5'b00010 : 5'b11000);
					try(1, rs, rt, dest, 1, 5'b11111);
					try(0, rs, rt, dest, 1, 5'b11111);
				end
		`FINISH
	end
endmodule
