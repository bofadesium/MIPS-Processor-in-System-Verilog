`timescale 1ns/1ps
module DATA_MEMORY_TB;
	`include "tb/check.svh"

	logic        clock = 0;
	logic        a_write_enable, b_write_enable;
	logic [7:0]  a_address, b_address;
	logic [31:0] a_write_data, b_write_data, a_read_data, b_read_data;
	logic [31:0] model [0:255];
	logic [31:0] count;

	DATA_MEMORY DUT (.*);

	DATA_MEMORY #(.INIT_FILE("programs/bubble_sort_data.hex")) LOADED
	(
	.clock(clock), .a_write_enable(1'b0), .a_address(8'd0), .a_write_data(32'd0), .a_read_data(count),
	.b_write_enable(1'b0), .b_address(8'd0), .b_write_data(32'd0), .b_read_data()
	);

	always #5 clock = !clock;

	logic [31:0] expected_a, expected_b;
	logic        known_a, known_b;

	initial
	begin
		// fill the lower half through port A and the upper half through port B
		for(int i = 0; i < 128; i++)
		begin
			a_write_enable = 1; a_address = i;       a_write_data = $urandom; model[i]       = a_write_data;
			b_write_enable = 1; b_address = i + 128; b_write_data = $urandom; model[i + 128] = b_write_data;
			@(negedge clock);
		end
		`CHECK(count, 32'd12, "count of the initial data")

		for(int i = 0; i < 3000; i++)
		begin
			a_write_enable = $urandom; a_address = $urandom; a_write_data = $urandom;
			b_write_enable = $urandom; b_address = $urandom; b_write_data = $urandom;
			if(a_address == b_address) begin a_write_enable = 0; b_write_enable = 0; end
			@(posedge clock);
			// a read at a write to the same address can give anything
			known_a = !a_write_enable; expected_a = model[a_address];
			known_b = !b_write_enable; expected_b = model[b_address];
			if(a_write_enable) model[a_address] = a_write_data;
			if(b_write_enable) model[b_address] = b_write_data;
			@(negedge clock);
			if(known_a) `CHECK(a_read_data, expected_a, "port A")
			if(known_b) `CHECK(b_read_data, expected_b, "port B")
		end
		`FINISH
	end
endmodule
