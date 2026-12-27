`timescale 1ns/1ps
module EX_MEM_TB;
	`include "tb/check.svh"

	logic        clock = 0, reset, flush;
	logic        RegWriteE, MemtoRegE, BranchEqE, BranchNeE, ZeroE;
	logic [31:0] ALUResultE, PCBranchE;
	logic [4:0]  WriteRegE;
	logic        RegWriteM, MemtoRegM, BranchEqM, BranchNeM, ZeroM;
	logic [31:0] ALUOutM, PCBranchM;
	logic [4:0]  WriteRegM;

	EX_MEM DUT (.*);

	always #5 clock = !clock;

	initial
		for(int i = 0; i <= 2000; i++)
		begin
			reset = (i == 0) || ($urandom % 16 == 0); flush = ($urandom % 4 == 0);
			{RegWriteE, MemtoRegE, BranchEqE, BranchNeE, ZeroE} = $urandom;
			ALUResultE = $urandom; PCBranchE = $urandom; WriteRegE = $urandom;
			@(negedge clock);
			`CHECK({RegWriteM, MemtoRegM, BranchEqM, BranchNeM},
				(reset || flush) ? 4'd0 : {RegWriteE, MemtoRegE, BranchEqE, BranchNeE}, "controls")
			if(!reset && !flush)
			begin
				`CHECK(ZeroM, ZeroE, "ZeroM")
				`CHECK(ALUOutM, ALUResultE, "ALUOutM")
				`CHECK(PCBranchM, PCBranchE, "PCBranchM")
				`CHECK(WriteRegM, WriteRegE, "WriteRegM")
			end
			if(i == 2000) `FINISH
		end
endmodule
