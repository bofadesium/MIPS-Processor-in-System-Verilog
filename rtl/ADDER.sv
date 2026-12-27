// Used for PC + 4, the branch target and the data memory address.
module ADDER #(parameter WIDTH = 32)
(
	input  logic [WIDTH-1:0] a, b,
	output logic [WIDTH-1:0] sum
);

	assign sum = a + b;

endmodule
