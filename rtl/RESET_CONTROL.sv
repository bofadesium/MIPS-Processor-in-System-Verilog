// The processor also stays in reset while a program is loaded.
module RESET_CONTROL
(
	input  logic clock, locked, reset_button, load_mode, // all synchronized
	output logic system_reset, cpu_reset
);

	always_ff @(posedge clock)
	begin
		system_reset <= reset_button || !locked;
		cpu_reset    <= reset_button || !locked || load_mode;
	end

endmodule
