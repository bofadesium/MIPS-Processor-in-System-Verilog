`timescale 1ns/1ps
module REGISTERS_TB;
	`include "tb/check.svh"

	logic        clock = 0, register_write;
	logic [4:0]  read_register_one, read_register_two, write_register;
	logic [31:0] write_data, read_data_one, read_data_two;
	logic [31:0] model [0:31];

	REGISTERS DUT (.*);

	always #5 clock = !clock;

	function automatic logic [31:0] expected(input logic [4:0] r);
		if(r == 0) return 0;
		if(register_write && r == write_register) return write_data; // the new value, in the same cycle
		return model[r];
	endfunction

	initial
	begin
		register_write = 0; write_register = 0; write_data = 0; read_register_one = 0; read_register_two = 0;
		for(int i = 0; i < 32; i++)
		begin
			model[i] = 0;
			read_register_one = i; read_register_two = 31 - i;
			#1 `CHECK(read_data_one, 32'd0, "initially zero")
			`CHECK(read_data_two, 32'd0, "initially zero")
		end

		for(int i = 0; i < 5000; i++)
		begin
			register_write = ($urandom % 4 != 0); write_register = $urandom; write_data = $urandom;
			read_register_one = (i % 3 == 0) ? write_register : $urandom;
			read_register_two = (i % 5 == 0) ? write_register : $urandom;
			#1;
			`CHECK(read_data_one, expected(read_register_one), "port one")
			`CHECK(read_data_two, expected(read_register_two), "port two")
			@(posedge clock);
			if(register_write && write_register != 0) model[write_register] = write_data;
			#1;
			// without the bypass: the value must be stored since the rising edge
			register_write = 0; read_register_one = write_register;
			#1 `CHECK(read_data_one, model[write_register], "stored value")
			@(negedge clock);
			#1; // the inputs change after the falling edge, so a write there comes too late
		end

		`FINISH
	end
endmodule
