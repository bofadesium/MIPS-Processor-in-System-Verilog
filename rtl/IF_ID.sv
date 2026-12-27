// IF/ID pipeline register. The instruction itself is in INSTRUCTION_MEMORY's
// output register. Valid says whether that instruction counts.
module IF_ID
(
	input  logic        clock, reset, flush, enable,
	input  logic [31:0] PCPlus4F,

	output logic        ValidD,
	output logic [31:0] PCPlus4D
);

	always_ff @(posedge clock)
	begin
		if(reset || flush)
			ValidD <= 1'b0;
		else if(enable)
			ValidD <= 1'b1;

		if(enable)
			PCPlus4D <= PCPlus4F;
	end

endmodule
