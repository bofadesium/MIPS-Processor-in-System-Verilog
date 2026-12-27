// IF/ID pipeline register. Valid says whether the instruction counts.
module IF_ID
(
	input  logic        clock, reset, flush, enable,
	input  logic [31:0] PCPlus4F, InstrF,
	input  logic        ValidF,

	output logic        ValidD,
	output logic [31:0] PCPlus4D, InstrD
);

	always_ff @(posedge clock)
	begin
		if(reset || flush)
			ValidD <= 1'b0;
		else if(enable)
			ValidD <= ValidF;

		if(enable)
		begin
			PCPlus4D <= PCPlus4F;
			InstrD   <= InstrF;
		end
	end

endmodule
