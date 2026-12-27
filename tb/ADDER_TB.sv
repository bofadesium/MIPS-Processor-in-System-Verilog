`timescale 1ns/1ps
module ADDER_TB;
	`include "tb/check.svh"

	logic [31:0] a, b, sum;
	logic [32:0] wide;

	ADDER DUT (.*);

	task automatic try(input logic [31:0] x, y);
		a = x; b = y;
		wide = {1'b0, x} + {1'b0, y};
		#1 `CHECK(sum, wide[31:0], "sum")
	endtask

	initial
	begin
		try(0, 4);
		try(32'hFFFFFFFC, 4);
		try(32'h00000040, 32'hFFFFFFE0); // a branch back
		for(int i = 0; i < 32; i++)
			try(32'hFFFFFFFF, 32'd1 << i); // carries from every bit
		for(int i = 0; i < 1000; i++)
			try($urandom, $urandom);
		`FINISH
	end
endmodule
