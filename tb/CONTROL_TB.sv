`timescale 1ns/1ps
module CONTROL_TB;
	`include "tb/check.svh"

	logic       valid;
	logic [5:0] op, funct;
	logic       RegWrite, MemtoReg, MemWrite, BranchEq, BranchNe, ALUSrc, RegDst;
	logic [2:0] ALUControl;

	CONTROL DUT (.Valid(valid), .Op(op), .Funct(funct), .*);

	// expected: RegWrite MemtoReg MemWrite BranchEq BranchNe
	task automatic try(input logic v, input logic [5:0] o, f, input logic [4:0] expected, input logic src, dst, input logic [2:0] alu);
		valid = v; op = o; funct = f;
		#1;
		`CHECK({RegWrite, MemtoReg, MemWrite, BranchEq, BranchNe}, expected, "controls")
		if(expected != 0) // ALUSrc, RegDst and ALUControl only matter for a real instruction
		begin
			`CHECK(ALUSrc, src, "ALUSrc")
			`CHECK(ALUControl, alu, "ALUControl")
			if(RegWrite) `CHECK(RegDst, dst, "RegDst")
		end
	endtask

	initial
	begin
		for(int o = 0; o < 64; o++)
			for(int f = 0; f < 64; f++)
			begin
				try(0, o, f, 0, 0, 0, 0);
				case(o)
					'h00:
						case(f)
							'h20: try(1, o, f, 5'b10000, 0, 1, 3'b010); // add
							'h22: try(1, o, f, 5'b10000, 0, 1, 3'b110); // sub
							'h2A: try(1, o, f, 5'b10000, 0, 1, 3'b111); // slt
							default: try(1, o, f, 0, 0, 0, 0);
						endcase
					'h08: try(1, o, f, 5'b10000, 1, 0, 3'b010); // addi
					'h23: try(1, o, f, 5'b11000, 1, 0, 3'b010); // lw
					'h2B: try(1, o, f, 5'b00100, 1, 0, 3'b010); // sw
					'h04: try(1, o, f, 5'b00010, 0, 0, 3'b110); // beq
					'h05: try(1, o, f, 5'b00001, 0, 0, 3'b110); // bne
					default: try(1, o, f, 0, 0, 0, 0);
				endcase
			end
		`FINISH
	end
endmodule
