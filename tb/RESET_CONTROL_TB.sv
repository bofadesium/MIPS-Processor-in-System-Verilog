`timescale 1ns/1ps
module RESET_CONTROL_TB;
	`include "tb/check.svh"

	logic clock = 0, locked, reset_button, load_mode, system_reset, cpu_reset;
	logic [1:0] before_edge;

	RESET_CONTROL DUT (.*);

	always #5 clock = !clock;

	initial
	begin
		for(int repeats = 0; repeats < 4; repeats++)
			for(int i = 0; i < 8; i++)
			begin
				before_edge = {system_reset, cpu_reset};
				{locked, reset_button, load_mode} = i;
				#1 `CHECK({system_reset, cpu_reset}, before_edge, "only changes at a clock edge")
				@(negedge clock);
				`CHECK(system_reset, reset_button | ~locked, "system_reset")
				`CHECK(cpu_reset, reset_button | ~locked | load_mode, "cpu_reset")
			end
		`FINISH
	end
endmodule
