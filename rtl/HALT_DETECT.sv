// A program ends with a branch to itself. This sees that branch being taken
// and turns on halted until the next reset.
module HALT_DETECT
(
	input  logic        clock, reset,
	input  logic [15:0] immediateE,
	input  logic        PCSrcM,

	output logic        halted
);

	logic to_itselfM;

	always_ff @(posedge clock)
	begin
		to_itselfM <= (immediateE == 16'hFFFF);

		if(reset)
			halted <= 1'b0;
		else if(PCSrcM && to_itselfM)
			halted <= 1'b1;
	end

endmodule
