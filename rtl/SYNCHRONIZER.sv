// Two flip-flops for each input that does not follow our clock.
module SYNCHRONIZER #(parameter WIDTH = 1)
(
	input  logic             clock,
	input  logic [WIDTH-1:0] async_signal,
	output logic [WIDTH-1:0] sync_signal
);

	logic [WIDTH-1:0] stage_one;

	always_ff @(posedge clock)
	begin
		stage_one   <= async_signal;
		sync_signal <= stage_one;
	end

endmodule
