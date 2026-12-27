`timescale 1ns/1ps
module ID_EX_TB;
	`include "tb/check.svh"

	logic        clock = 0, reset, flush;
	logic        RegWriteD, MemtoRegD, MemWriteD, BranchEqD, BranchNeD, ALUSrcD, RegDstD;
	logic [2:0]  ALUControlD;
	logic [31:0] RD1D, RD2D, SignImmD, PCPlus4D;
	logic [4:0]  RsD, RtD, RdD;
	logic        RegWriteE, MemtoRegE, MemWriteE, BranchEqE, BranchNeE, ALUSrcE, RegDstE;
	logic [2:0]  ALUControlE;
	logic [31:0] RD1E, RD2E, SignImmE, PCPlus4E;
	logic [4:0]  RsE, RtE, RdE;

	ID_EX DUT (.*);

	always #5 clock = !clock;

	initial
		for(int i = 0; i <= 2000; i++)
		begin
			reset = (i == 0) || ($urandom % 16 == 0); flush = ($urandom % 4 == 0);
			{RegWriteD, MemtoRegD, MemWriteD, BranchEqD, BranchNeD, ALUSrcD, RegDstD, ALUControlD} = $urandom;
			RD1D = $urandom; RD2D = $urandom; SignImmD = $urandom; PCPlus4D = $urandom;
			{RsD, RtD, RdD} = $urandom;
			@(negedge clock);
			`CHECK({RegWriteE, MemtoRegE, MemWriteE, BranchEqE, BranchNeE},
				(reset || flush) ? 5'd0 : {RegWriteD, MemtoRegD, MemWriteD, BranchEqD, BranchNeD}, "controls")
			if(!reset && !flush)
			begin
				`CHECK({ALUSrcE, RegDstE, ALUControlE}, {ALUSrcD, RegDstD, ALUControlD}, "ALU controls")
				`CHECK(RD1E, RD1D, "RD1E")
				`CHECK(RD2E, RD2D, "RD2E")
				`CHECK(SignImmE, SignImmD, "SignImmE")
				`CHECK(PCPlus4E, PCPlus4D, "PCPlus4E")
				`CHECK(RsE, RsD, "RsE")
				`CHECK(RtE, RtD, "RtE")
				`CHECK(RdE, RdD, "RdE")
			end
			if(i == 2000) `FINISH
		end
endmodule
