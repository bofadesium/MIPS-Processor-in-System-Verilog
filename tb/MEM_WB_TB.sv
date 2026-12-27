`timescale 1ns/1ps
module MEM_WB_TB;
	`include "tb/check.svh"

	logic        clock = 0, reset;
	logic        RegWriteM, MemtoRegM, RegWriteW, MemtoRegW;
	logic [31:0] ALUOutM, ALUOutW;
	logic [4:0]  WriteRegM, WriteRegW;

	MEM_WB DUT (.*);

	always #5 clock = !clock;

	initial
		for(int i = 0; i <= 1000; i++)
		begin
			reset = (i == 0) || ($urandom % 8 == 0);
			{RegWriteM, MemtoRegM} = $urandom; ALUOutM = $urandom; WriteRegM = $urandom;
			@(negedge clock);
			`CHECK({RegWriteW, MemtoRegW}, reset ? 2'd0 : {RegWriteM, MemtoRegM}, "controls")
			if(!reset)
			begin
				`CHECK(ALUOutW, ALUOutM, "ALUOutW")
				`CHECK(WriteRegW, WriteRegM, "WriteRegW")
			end
			if(i == 1000) `FINISH
		end
endmodule
