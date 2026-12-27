`timescale 1ns/1ps
// Makes the processor clock from the board's 50 MHz: 50 * MULTIPLY / DIVIDE.
module CLOCK_PLL #(parameter MULTIPLY = 1, parameter DIVIDE = 1)
(
	input  logic clock_50,
	output logic clock,
	output logic locked
);

`ifdef SIMULATION
	// stand-in for the PLL, so that a simulator does not need Intel's library
	localparam real HALF_NS = 10.0 * DIVIDE / MULTIPLY;

	initial
	begin
		clock  = 1'b0;
		locked = 1'b0;
		repeat(4) @(posedge clock_50);
		locked = 1'b1;
	end

	always #(HALF_NS) clock = !clock;
`else
	logic [4:0] clocks;

	assign clock = clocks[0];

	altpll #(
		.intended_device_family("Cyclone IV E"),
		.operation_mode("NORMAL"),
		.compensate_clock("CLK0"),
		.inclk0_input_frequency(20000), // ps
		.clk0_multiply_by(MULTIPLY),
		.clk0_divide_by(DIVIDE),
		.clk0_duty_cycle(50),
		.clk0_phase_shift("0"),
		.pll_type("AUTO"),
		.width_clock(5),
		.port_inclk0("PORT_USED"),
		.port_locked("PORT_USED"),
		.port_clk0("PORT_USED")
	) PLL (
		.inclk({1'b0, clock_50}),
		.clk(clocks),
		.locked(locked)
	);
`endif

endmodule
