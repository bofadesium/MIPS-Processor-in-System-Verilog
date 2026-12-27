`timescale 1ns/1ps
// Runs one program on TOP_LEVEL for many networks, and writes down the data memory after each. It judges nothing:
// check.py compares the memory with the answers of the proven reference.
//
//   +code=FILE      the program, 256 words for $readmemh
//   +networks=FILE  the data memories, 256 words for each network
//   +count=N        how many networks
//   +limit=N        clock cycles until a program counts as stuck
//   +out=FILE       a line for each network: finished, clock cycles, 256 words
module BELLMAN_FORD_TB;
	logic        CLOCK_50 = 0;
	logic [17:0] SW = 18'h20000; // SW17 up holds the processor in reset
	logic [8:0]  LEDG;

	TOP_LEVEL #(.PROGRAM_FILE(""), .DATA_FILE("")) DUT
	(
	.CLOCK_50(CLOCK_50), .KEY(4'hF), .SW(SW), .LEDR(), .LEDG(LEDG),
	.HEX0(), .HEX1(), .HEX2(), .HEX3(), .HEX4(), .HEX5(), .HEX6(), .HEX7()
	);

	always #10 CLOCK_50 = !CLOCK_50;

	logic [31:0] code [0:255], word;
	string       code_file, networks_file, out_file;
	int          count, limit, networks, out, cycles, got;

	initial
	begin
		if(!$value$plusargs("code=%s", code_file) || !$value$plusargs("networks=%s", networks_file)
			|| !$value$plusargs("out=%s", out_file) || !$value$plusargs("count=%d", count)
			|| !$value$plusargs("limit=%d", limit))
			$fatal(1, "an argument is missing");
		$readmemh(code_file, code);
		networks = $fopen(networks_file, "r");
		out = $fopen(out_file, "w");
		repeat(100) @(negedge CLOCK_50);
		for(int i = 0; i < 256; i++) DUT.INSTMEM.memory[i] = code[i];

		for(int n = 0; n < count; n++)
		begin
			SW[17] = 1;
			repeat(10) @(negedge CLOCK_50);
			for(int i = 0; i < 256; i++)
			begin
				got = $fscanf(networks, "%h", word);
				DUT.DATAMEM.memory[i] = word;
			end
			SW[17] = 0;
			cycles = 0;
			while(DUT.cpu_reset || (LEDG[0] !== 1'b1 && cycles < limit))
			begin
				@(negedge CLOCK_50);
				if(!DUT.cpu_reset) cycles++;
			end
			repeat(10) @(negedge CLOCK_50); // time for a wrong instruction after the end to do damage
			$fwrite(out, "%0d %0d", LEDG[0] === 1'b1, cycles);
			for(int i = 0; i < 256; i++) $fwrite(out, " %h", DUT.DATAMEM.memory[i]);
			$fwrite(out, "\n");
		end
		$fclose(out);
		$display("DONE");
		$finish;
	end
endmodule
