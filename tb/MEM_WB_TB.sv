`timescale 1ns/1ps
module MEM_WB_TB;
	`include "tb/check.svh"

	logic        clock = 0, reset;
	logic        RegWriteM, RegWriteW;
	logic [31:0] ResultM, ResultW;
	logic [4:0]  WriteRegM, WriteRegW;

	MEM_WB DUT (.*);

	always #5 clock = !clock;

	initial
		for(int i = 0; i <= 1000; i++)
		begin
			reset = (i == 0) || ($urandom % 8 == 0);
			RegWriteM = $urandom; ResultM = $urandom; WriteRegM = $urandom;
			@(negedge clock);
			`CHECK(RegWriteW, reset ? 1'b0 : RegWriteM, "RegWriteW")
			if(!reset)
			begin
				`CHECK(ResultW, ResultM, "ResultW")
				`CHECK(WriteRegW, WriteRegM, "WriteRegW")
			end
			if(i == 1000) `FINISH
		end
endmodule
