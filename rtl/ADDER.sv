// Used for PC + 4 and for the branch target.
module ADDER
(
	input  logic [31:0] a, b,
	output logic [31:0] sum
);

	assign sum = a + b;

endmodule
