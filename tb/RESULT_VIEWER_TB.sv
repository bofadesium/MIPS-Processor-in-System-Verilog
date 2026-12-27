`timescale 1ns/1ps
module RESULT_VIEWER_TB;
	`include "tb/check.svh"

	logic        clock = 0, reset, halted, next, back, valid;
	logic [7:0]  memory_address, index;
	logic [31:0] memory_data, value;
	logic [31:0] memory [0:255];

	RESULT_VIEWER DUT (.*);

	always #5 clock = !clock;
	always @(posedge clock) memory_data <= memory[memory_address];

	task automatic press(input logic forward);
		if(forward) next = 1; else back = 1;
		@(negedge clock);
		next = 0; back = 0;
		repeat(4) @(negedge clock);
	endtask

	task automatic shows(input int i);
		`CHECK(valid, 1'b1, "valid")
		`CHECK(index, i, "index")
		`CHECK(value, memory[i], "value")
	endtask

	task automatic start(input int count);
		memory[0] = 32'hABCDEF00; // the program is still running
		reset = 1; halted = 0; next = 0; back = 0;
		repeat(2) @(negedge clock);
		reset = 0;
		press(1); // does nothing yet
		`CHECK(valid, 1'b0, "valid before the end")
		memory[0] = count;
		repeat(4) @(negedge clock);
		halted = 1;
		repeat(6) @(negedge clock);
	endtask

	initial
	begin
		for(int i = 0; i < 256; i++) memory[i] = $urandom;
		start(12);
		for(int lap = 0; lap < 2; lap++)
			for(int i = 1; i <= 12; i++) begin shows(i); press(1); end
		shows(1);
		press(0); shows(12);
		press(0); shows(11);
		press(1); shows(12);
		start(1);
		shows(1); press(1); shows(1); press(0); shows(1);
		start(255);
		press(0); shows(255); press(1); shows(1);
		start(0);
		`CHECK(valid, 1'b0, "nothing to show")
		`FINISH
	end
endmodule
