`timescale 1ns/1ps
module MUX2_TB;
	`include "tb/check.svh"

	logic [31:0] d0, d1, y;
	logic [4:0]  n0, n1, narrow;
	logic        select;

	MUX2 DUT (.*);
	MUX2 #(.WIDTH(5)) NARROW (.d0(n0), .d1(n1), .select(select), .y(narrow));

	initial
	begin
		for(int i = 0; i < 200; i++)
		begin
			d0 = $urandom; d1 = $urandom; n0 = $urandom; n1 = $urandom; select = i[0];
			#1;
			`CHECK(y, (i % 2) ? d1 : d0, "y")
			`CHECK(narrow, (i % 2) ? n1 : n0, "5 bits")
		end
		`FINISH
	end
endmodule
