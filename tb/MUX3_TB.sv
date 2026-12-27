`timescale 1ns/1ps
module MUX3_TB;
	`include "tb/check.svh"

	logic [31:0] d0, d1, d2, y;
	logic [1:0]  select;

	MUX3 DUT (.*);

	initial
	begin
		for(int i = 0; i < 300; i++)
		begin
			d0 = $urandom; d1 = $urandom; d2 = $urandom; select = i % 4;
			#1;
			case(i % 4)
				0: `CHECK(y, d0, "select 0")
				1: `CHECK(y, d1, "select 1")
				2: `CHECK(y, d2, "select 2")
				3: `CHECK(y, d2, "select 3 acts like 2")
			endcase
		end
		`FINISH
	end
endmodule
