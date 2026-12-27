`timescale 1ns/1ps
module SEVEN_SEGMENT_TB;
	`include "tb/check.svh"

	logic [4:0] code;
	logic [6:0] segments;

	SEVEN_SEGMENT DUT (.*);

	// the segments that are lit, by their letters: a is segment 0 (top), then
	// clockwise to f (segment 5), and g is the middle (segment 6)
	task automatic try(input int c, input string lit);
		logic [6:0] expected;
		expected = 7'h7F;
		for(int i = 0; i < lit.len(); i++)
			expected[lit[i] - "a"] = 1'b0;
		code = c;
		#1 `CHECK(segments, expected, lit)
	endtask

	initial
	begin
		try(0, "abcdef");  try(1, "bc");      try(2, "abdeg");  try(3, "abcdg");
		try(4, "bcfg");    try(5, "acdfg");   try(6, "acdefg"); try(7, "abc");
		try(8, "abcdefg"); try(9, "abcdfg");  try(10, "abcefg"); try(11, "cdefg");
		try(12, "adef");   try(13, "bcdeg");  try(14, "adefg"); try(15, "aefg");
		try(16, "");       try(17, "g");      try(18, "bcefg"); try(19, "def");
		for(int c = 20; c < 32; c++) try(c, "");
		`FINISH
	end
endmodule
