// One pulse of one clock for each press. The input has to be synchronized.
module RISING_EDGE
(
	input  logic clock,
	input  logic signal,
	output logic rise_edge
);

	logic previous = 1'b1; // a button that is down at power-up is not a press

	always_ff @(posedge clock)
	begin
		previous  <= signal;
		rise_edge <= signal && !previous;
	end

endmodule
