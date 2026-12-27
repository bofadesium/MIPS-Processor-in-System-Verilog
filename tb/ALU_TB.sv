`timescale 1ns/1ps
module ALU_TB;
	`include "tb/check.svh"

	logic [31:0] a, b, result, expected;
	logic [2:0]  control;
	logic        zero;

	ALU DUT (.SrcA(a), .SrcB(b), .ALUControl(control), .ALUResult(result), .Zero(zero));

	task automatic try(input logic [31:0] x, y);
		a = x; b = y;
		// only 010 (add), 110 (sub) and 111 (slt) are ever used
		for(int c = 0; c < 3; c++)
		begin
			case(c)
				0: control = 3'b010;
				1: control = 3'b110;
				2: control = 3'b111;
			endcase
			case(control)
				3'b010: expected = x + y;
				3'b110: expected = x + ~y + 1;
				3'b111: expected = $signed(x) < $signed(y) ? 1 : 0;
			endcase
			#1;
			`CHECK(result, expected, "ALUResult")
			`CHECK(zero, x == y, "Zero")
		end
	endtask

	logic [31:0] corner [0:6];

	initial
	begin
		corner[0] = 0; corner[1] = 1; corner[2] = 32'hFFFFFFFF; corner[3] = 32'h7FFFFFFF;
		corner[4] = 32'h80000000; corner[5] = 32'h80000001; corner[6] = 32'h00010000;
		for(int i = 0; i < 7; i++)
			for(int j = 0; j < 7; j++)
				try(corner[i], corner[j]);

		// one different bit at a time, for Zero after a subtraction
		for(int i = 0; i < 32; i++)
			try(32'h5A5A1234, 32'h5A5A1234 ^ (32'd1 << i));

		for(int i = 0; i < 2000; i++)
			try($urandom, $urandom);
		`FINISH
	end
endmodule
