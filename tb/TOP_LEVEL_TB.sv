`timescale 1ns/1ps
// Uses the whole design the way a person uses the board: sets switches,
// presses buttons and reads the 7-segment digits.
module TOP_LEVEL_TB;
	`include "tb/check.svh"

	logic        CLOCK_50 = 0;
	logic [3:0]  KEY = 4'hF; // 0: pressed
	logic [17:0] SW = 18'h20000;
	logic [6:0]  hex [0:7], ready_hex [0:7];
	logic [17:0] LEDR;
	logic [8:0]  LEDG, ready_LEDG;

	// empty memories, so everything has to come from the switches
	TOP_LEVEL #(.PROGRAM_FILE(""), .DATA_FILE("")) DUT
	(
	.CLOCK_50(CLOCK_50), .KEY(KEY), .SW(SW), .LEDR(LEDR), .LEDG(LEDG),
	.HEX0(hex[0]), .HEX1(hex[1]), .HEX2(hex[2]), .HEX3(hex[3]), .HEX4(hex[4]), .HEX5(hex[5]), .HEX6(hex[6]), .HEX7(hex[7])
	);

	// the board after power-up, with the initial program and data
	TOP_LEVEL READY
	(
	.CLOCK_50(CLOCK_50), .KEY(KEY), .SW(18'd0), .LEDR(), .LEDG(ready_LEDG),
	.HEX0(ready_hex[0]), .HEX1(ready_hex[1]), .HEX2(ready_hex[2]), .HEX3(ready_hex[3]),
	.HEX4(ready_hex[4]), .HEX5(ready_hex[5]), .HEX6(ready_hex[6]), .HEX7(ready_hex[7])
	);

	always #10 CLOCK_50 = !CLOCK_50;

	// digits: what a person would read
	function automatic byte read(input logic [6:0] segments);
		case(segments)
			7'h40: read = "0"; 7'h79: read = "1"; 7'h24: read = "2"; 7'h30: read = "3";
			7'h19: read = "4"; 7'h12: read = "5"; 7'h02: read = "6"; 7'h78: read = "7";
			7'h00: read = "8"; 7'h10: read = "9"; 7'h08: read = "A"; 7'h03: read = "b";
			7'h46: read = "C"; 7'h21: read = "d"; 7'h06: read = "E"; 7'h0E: read = "F";
			7'h3F: read = "-"; 7'h7F: read = " "; 7'h09: read = "H"; 7'h47: read = "L";
			default: read = "?";
		endcase
	endfunction

	logic [63:0] text, ready_text;
	always_comb
		for(int i = 0; i < 8; i++)
		begin
			text[8*i +: 8]       = read(hex[i]);
			ready_text[8*i +: 8] = read(ready_hex[i]);
		end

	function automatic byte nibble(input logic [3:0] n);
		nibble = (n < 10) ? "0" + n : (n == 11 || n == 13) ? "a" + n - 10 : "A" + n - 10;
	endfunction

	function automatic logic [31:0] four(input logic [15:0] n);
		four = {nibble(n[15:12]), nibble(n[11:8]), nibble(n[7:4]), nibble(n[3:0])};
	endfunction

	task automatic shows(input logic [63:0] expected, input string what);
		`CHECK(text, expected, what)
	endtask

	task automatic press(input int key);
		#137 KEY[key] = 0; // not lined up with the clock
		#613 KEY[key] = 1;
		#400;
	endtask

	task automatic enter(input logic data, input logic [7:0] address, input logic [31:0] word);
		SW = {1'b1, data, word[31:16]};
		#200 shows({nibble(address[7:4]), nibble(address[3:0]), data ? "d" : "1", "H", four(word[31:16])}, "digits for the upper half");
		press(1);
		SW = {1'b1, data, word[15:0]};
		#200 shows({nibble(address[7:4]), nibble(address[3:0]), data ? "d" : "1", "L", four(word[15:0])}, "digits for the lower half");
		`CHECK(LEDR, SW, "red LEDs")
		press(1);
	endtask

	logic [31:0] program_words [0:255];
	logic [31:0] values [1:255], swap;
	int          length, count, cycles;

	// sorts values[1..count] with the simulator, not with the processor
	task automatic sort_values;
		for(int i = 1; i <= count; i++)
			for(int j = i + 1; j <= count; j++)
				if($signed(values[j]) < $signed(values[i])) begin swap = values[i]; values[i] = values[j]; values[j] = swap; end
	endtask

	always @(posedge DUT.clock)
		if(DUT.cpu_reset) cycles = 0;
		else if(!LEDG[0]) cycles++;

	task automatic enter_values;
		SW = {2'b11, 16'd0};
		press(0); // back to address 0
		enter(1, 0, count);
		for(int i = 1; i <= count; i++) enter(1, i, values[i]);
	endtask

	task automatic run_and_view;
		SW = 18'd0;
		wait(LEDG[0] === 1'b1);
		#400;
		sort_values;
		for(int i = 1; i <= count; i++)
		begin
			SW[16] = 0; #200 shows({nibble(i / 16), nibble(i % 16), "  ", four(values[i][15:0])}, "sorted value");
			SW[16] = 1; #200 shows({nibble(i / 16), nibble(i % 16), "  ", four(values[i][31:16])}, "its upper half");
			press(1);
		end
		SW[16] = 0;
		press(2); // back from the first to the last
		shows({nibble(count / 16), nibble(count % 16), "  ", four(values[count][15:0])}, "last value");
	endtask

	initial
	begin
		$readmemh("programs/bubble_sort.hex", program_words);
		length = 0;
		while(program_words[length] !== 32'bx) length++;

		#20000;
		`CHECK(LEDG[8], 1'b1, "the clock runs")
		`CHECK(LEDG[1], 1'b1, "loading LED")

		// the board after power-up: sorts the initial data by itself
		`CHECK(ready_LEDG[0], 1'b1, "initial program has finished")
		`CHECK(ready_text, "01  FFA6", "smallest initial value, -90")

		press(0);
		for(int i = 0; i < length; i++) enter(0, i, program_words[i]);

		count = 10;
		values[1] = 9; values[2] = 3; values[3] = 32'hFFFFFFFB; values[4] = 512; values[5] = 3;
		values[6] = 0; values[7] = 32'h7FFFFFFF; values[8] = 32'h80000000; values[9] = 77; values[10] = 1;
		enter_values;
		run_and_view;

		count = 16; // already in reverse order: the most work
		for(int i = 1; i <= count; i++) values[i] = 1000 - 10 * i;
		enter_values;
		run_and_view;
		$display("CYCLES: %0d for 16 values in reverse order", cycles);

		for(int trial = 0; trial < 3; trial++)
		begin
			count = 10 + $urandom % 12;
			for(int i = 1; i <= count; i++) values[i] = $urandom;
			enter_values;
			run_and_view;
		end

		count = 1; values[1] = 42;
		enter_values;
		run_and_view;

		press(0); // reset runs it again
		wait(LEDG[0] === 1'b1);
		#400 `CHECK(text, "01  002A", "after the reset button")
		`FINISH
	end

	initial #5_000_000 begin $display("FAIL: timeout"); $finish; end
endmodule
