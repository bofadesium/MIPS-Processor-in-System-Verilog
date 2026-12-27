`timescale 1ns/1ps
module SYNCHRONIZER_TB;
	`include "tb/check.svh"

	logic       clock = 0;
	logic [7:0] async_signal, sync_signal, one_ago, two_ago;

	SYNCHRONIZER #(.WIDTH(8)) DUT (.*);

	always #5 clock = !clock;

	initial
	begin
		for(int i = 0; i < 500; i++)
		begin
			async_signal = $urandom;
			@(posedge clock);
			two_ago = one_ago;
			one_ago = async_signal;
			#1 if(i > 1) `CHECK(sync_signal, two_ago, "right after the rising edge")
			@(negedge clock);
			#1 if(i > 1) `CHECK(sync_signal, two_ago, "two clocks later")
		end
		`FINISH
	end
endmodule
