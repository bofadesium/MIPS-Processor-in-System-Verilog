`timescale 1ns/1ps
// With -DSIMULATION this only tests the stand-in. tools/run_tests.py also runs
// it with the PLL from Quartus, if Quartus is installed.
module CLOCK_PLL_TB;
	`include "tb/check.svh"

	logic clock_50 = 0, clock, locked;
	int   edges = 0;

	CLOCK_PLL #(.MULTIPLY(5), .DIVIDE(2)) DUT (.*);

	always #10 clock_50 = !clock_50;
	always @(posedge clock) edges++;

	initial
	begin
		#5 `CHECK(locked, 1'b0, "locked at the start")
		wait(locked === 1'b1);
		repeat(4) @(posedge clock_50);
		edges = 0;
		repeat(200) @(posedge clock_50); // 4 us at 125 MHz
		`CHECK(edges >= 499 && edges <= 501, 1'b1, "125 MHz")
		`CHECK(locked, 1'b1, "stays locked")
		`FINISH
	end
endmodule
