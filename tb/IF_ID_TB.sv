`timescale 1ns/1ps
module IF_ID_TB;
	`include "tb/check.svh"

	logic        clock = 0, reset, flush, enable, ValidD, ValidF, valid;
	logic [31:0] PCPlus4F, PCPlus4D, InstrF, InstrD, pc, instr;

	IF_ID DUT (.*);

	always #5 clock = !clock;

	initial
	begin
		reset = 1; flush = 0; enable = 1; PCPlus4F = 4; InstrF = 32'h1234; ValidF = 0;
		@(negedge clock);
		valid = 0; pc = 4; instr = 32'h1234;
		`CHECK(ValidD, 1'b0, "reset")
		for(int i = 0; i < 2000; i++)
		begin
			reset = ($urandom % 16 == 0); flush = ($urandom % 4 == 0); enable = $urandom;
			PCPlus4F = $urandom; InstrF = $urandom; ValidF = $urandom;
			@(posedge clock);
			if(reset || flush) valid = 0;
			else if(enable) valid = ValidF;
			if(enable) begin pc = PCPlus4F; instr = InstrF; end
			@(negedge clock);
			`CHECK(ValidD, valid, "ValidD")
			if(valid) begin `CHECK(PCPlus4D, pc, "PCPlus4D"); `CHECK(InstrD, instr, "InstrD") end
		end
		`FINISH
	end
endmodule
