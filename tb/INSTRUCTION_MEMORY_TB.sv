`timescale 1ns/1ps
module INSTRUCTION_MEMORY_TB;
	`include "tb/check.svh"

	logic        clock = 0, write_enable, read_enable;
	logic [7:0]  write_address, read_address;
	logic [31:0] write_data, instruction, expected, first;
	logic [31:0] model [0:255];

	INSTRUCTION_MEMORY DUT (.*);

	// the program that the board starts with
	INSTRUCTION_MEMORY #(.INIT_FILE("programs/bubble_sort.hex")) LOADED
	(
	.clock(clock), .write_enable(1'b0), .write_address(8'd0), .write_data(32'd0),
	.read_enable(1'b1), .read_address(8'd0), .instruction(first)
	);

	always #5 clock = !clock;

	initial
	begin
		read_enable = 0; read_address = 0; write_enable = 1;
		for(int i = 0; i < 256; i++)
		begin
			write_address = i; write_data = $urandom; model[i] = write_data;
			@(negedge clock);
		end
		`CHECK(first, 32'h8C100000, "first instruction of the initial program")

		read_enable = 1; write_enable = 0; read_address = 0;
		@(negedge clock);
		expected = model[0];
		for(int i = 0; i < 2000; i++)
		begin
			write_enable = $urandom; write_address = $urandom; write_data = $urandom;
			read_enable = ($urandom % 4 != 0);
			read_address = (i < 256) ? i : $urandom;
			if(read_address == write_address) write_enable = 0; // the design never does both
			@(posedge clock);
			if(read_enable) expected = model[read_address];
			if(write_enable) model[write_address] = write_data;
			@(negedge clock);
			`CHECK(instruction, expected, "instruction")
		end
		`FINISH
	end
endmodule
