// Selects the forwarded value for an ALU input. select = 3 acts like 2.
module MUX3 #(parameter WIDTH = 32)
(
	input  logic [WIDTH-1:0] d0, d1, d2,
	input  logic [1:0]       select,
	output logic [WIDTH-1:0] y
);

	assign y = select[1] ? d2 : (select[0] ? d1 : d0);

endmodule
