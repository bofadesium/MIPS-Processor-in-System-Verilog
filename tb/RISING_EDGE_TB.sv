`timescale 1ns/1ps
module RISING_EDGE_TB;
	`include "tb/check.svh"

	logic clock = 0, signal, rise_edge, previous;

	RISING_EDGE DUT (.*);

	always #5 clock = !clock;

	int pulses;

	initial
	begin
		signal = 1; // held down since power-up
		repeat(3) begin @(negedge clock); `CHECK(rise_edge, 1'b0, "held at power-up") end
		signal = 0;
		repeat(3) begin @(negedge clock); `CHECK(rise_edge, 1'b0, "release") end

		// a long press gives one pulse
		signal = 1; pulses = 0;
		repeat(50) begin @(negedge clock); pulses += rise_edge; end
		`CHECK(pulses, 1, "pulses for a long press")

		previous = 1;
		for(int i = 0; i < 1000; i++)
		begin
			signal = $urandom;
			@(negedge clock);
			`CHECK(rise_edge, signal && !previous, "rise_edge")
			previous = signal;
		end
		`FINISH
	end
endmodule
