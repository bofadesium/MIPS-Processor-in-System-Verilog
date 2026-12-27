`timescale 1ns/1ps
module RESET_CONTROL_TB;
	`include "tb/check.svh"

	logic clock = 0, locked, reset_button, load_mode, system_reset, cpu_reset;

	RESET_CONTROL DUT (.*);

	always #5 clock = !clock;

	initial
	begin
		for(int repeats = 0; repeats < 4; repeats++)
			for(int i = 0; i < 8; i++)
			begin
				{locked, reset_button, load_mode} = i;
				@(negedge clock);
				`CHECK(system_reset, reset_button | ~locked, "system_reset")
				`CHECK(cpu_reset, reset_button | ~locked | load_mode, "cpu_reset")
			end
		`FINISH
	end
endmodule
