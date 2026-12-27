`timescale 1ns/1ps
module PROGRAM_LOADER_TB;
	`include "tb/check.svh"

	logic        clock = 0, reset, enter, back, select_data;
	logic [15:0] switches;
	logic        instruction_write, data_write, lower;
	logic [7:0]  write_address, address;
	logic [31:0] write_data;

	PROGRAM_LOADER DUT (.*);

	always #5 clock = !clock;

	int          writes [0:1];
	logic [7:0]  last_address;
	logic [31:0] last_data;

	always @(negedge clock)
	begin
		if(instruction_write) writes[0]++;
		if(data_write)        writes[1]++;
		if(instruction_write || data_write) begin last_address = write_address; last_data = write_data; end
	end

	task automatic half(input logic [15:0] value);
		switches = value; enter = 1;
		@(posedge clock) #1 enter = 0; switches = ~value;
		repeat(3) @(posedge clock);
		#1;
	endtask

	task automatic go_back;
		back = 1;
		@(posedge clock) #1 back = 0;
		repeat(2) @(posedge clock);
		#1;
	endtask

	task automatic place(input logic [7:0] a, input logic l);
		`CHECK(address, a, "address")
		`CHECK(lower, l, "lower")
	endtask

	task automatic word(input logic [31:0] value, input logic [7:0] where);
		int earlier, other;
		earlier = writes[select_data]; other = writes[!select_data];
		place(where, 0);
		half(value[31:16]);
		`CHECK(writes[select_data], earlier, "no write after one half")
		place(where, 1);
		half(value[15:0]);
		`CHECK(writes[select_data], earlier + 1, "one write after two halves")
		`CHECK(writes[!select_data], other, "the other memory")
		`CHECK(last_address, where, "write address")
		`CHECK(last_data, value, "write data")
	endtask

	initial
	begin
		writes[0] = 0; writes[1] = 0;
		reset = 1; enter = 0; back = 0; select_data = 0; switches = 0;
		@(posedge clock) #1 reset = 0;
		word(32'h8C100000, 0);
		word(32'h1234ABCD, 1);
		select_data = 1; #1;       // the data memory has its own place
		word(32'h0000000C, 0);
		half(16'h5555);            // leave the data half finished
		select_data = 0; #1;
		word(32'hFFFF0001, 2);
		select_data = 1; #1;
		place(1, 1);

		go_back; place(1, 0);      // from the lower half: this word again
		go_back; place(0, 0);      // from the upper half: the word before
		go_back; place(0, 0);      // not before the first word
		word(32'hCAFEF00D, 0);
		word(32'h00000001, 1);
		select_data = 0; #1;
		place(3, 0);
		for(int i = 3; i < 256; i++)
			word($urandom, i);
		place(0, 0);               // full: starts over

		half(16'h7777);
		reset = 1;
		@(posedge clock) #1 reset = 0;
		place(0, 0);
		select_data = 1; #1;
		place(0, 0);
		`FINISH
	end
endmodule
