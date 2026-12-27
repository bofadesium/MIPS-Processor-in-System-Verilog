`timescale 1ns/1ps
module FORWARDING_UNIT_TB;
	`include "tb/check.svh"

	logic [4:0] RsE, RtE, WriteRegM, WriteRegW;
	logic       RegWriteM, RegWriteW;
	logic [1:0] ForwardAE, ForwardBE;

	FORWARDING_UNIT DUT (.*);

	function automatic logic [1:0] expected(input logic [4:0] source);
		expected = 0;
		if(source != 0)
		begin
			if(RegWriteW && WriteRegW == source) expected = 1;
			if(RegWriteM && WriteRegM == source) expected = 2; // MEM is newer
		end
	endfunction

	initial
	begin
		// few register numbers, so that they are often the same
		for(int i = 0; i < 20000; i++)
		begin
			{RegWriteM, RegWriteW} = $urandom;
			RsE = $urandom % 4; RtE = $urandom % 4; WriteRegM = $urandom % 4; WriteRegW = $urandom % 4;
			if(i % 2) begin RsE = RsE << 3; RtE = RtE << 3; WriteRegM = WriteRegM << 3; WriteRegW = WriteRegW << 3; end
			if(i % 7 == 0) begin RsE = $urandom; RtE = $urandom; WriteRegM = RsE ^ (5'd1 << ($urandom % 5)); WriteRegW = RtE ^ (5'd1 << ($urandom % 5)); end
			#1;
			`CHECK(ForwardAE, expected(RsE), "ForwardAE")
			`CHECK(ForwardBE, expected(RtE), "ForwardBE")
		end
		`FINISH
	end
endmodule
