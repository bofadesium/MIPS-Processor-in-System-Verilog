`timescale 1ns/1ps
// Runs random programs on TOP_LEVEL and on a simple model that finishes one
// instruction at a time, and compares the data memory afterwards. The programs
// use few registers, so that almost every instruction depends on the ones just
// before it. They set these registers first, because a reset does not have to
// clear the register file.
module PIPELINE_TB;
	`include "tb/check.svh"

	localparam int BODY = 160, MAX_STEPS = 1000;

	logic        CLOCK_50 = 0;
	logic [17:0] SW = 18'h20000;
	logic [8:0]  LEDG;

	TOP_LEVEL #(.PROGRAM_FILE(""), .DATA_FILE("")) DUT
	(
	.CLOCK_50(CLOCK_50), .KEY(4'hF), .SW(SW), .LEDR(), .LEDG(LEDG),
	.HEX0(), .HEX1(), .HEX2(), .HEX3(), .HEX4(), .HEX5(), .HEX6(), .HEX7()
	);

	always #10 CLOCK_50 = !CLOCK_50;

	logic [31:0] code [0:255], data [0:255], start [0:255], register [0:31];
	logic        finished;
	int          steps;

	// +seed=N gives other programs, and +programs=N more or fewer of them
	int seed = 1, programs = 60, unfinished = 0;

	function automatic logic [31:0] random(input int below);
		random = $unsigned($random(seed)) % below;
	endfunction

	logic [4:0] used [0:5]; // the registers of this program

	function automatic logic [4:0] some_register;
		some_register = used[random(6)];
	endfunction

	// often one of three, so that lw reads what sw has just written
	function automatic logic [15:0] some_offset;
		some_offset = 16'(random(2) ? random(3) : random(32)) << 2;
	endfunction

	function automatic logic [31:0] random_instruction(input int place);
		logic [4:0] rs, rt, rd;
		int offset;
		rs = some_register(); rt = some_register(); rd = some_register();
		case(random(16))
			0, 1, 2:    random_instruction = {6'h00, rs, rt, rd, 5'd0, 6'h20};       // add
			3:          random_instruction = {6'h00, rs, rt, rd, 5'd0, 6'h22};       // sub
			4, 5:       random_instruction = {6'h00, rs, rt, rd, 5'd0, 6'h2A};       // slt
			6, 7:       random_instruction = {6'h08, rs, rt, 16'(random(64)) - 16'd32}; // addi
			8, 9, 10:   random_instruction = {6'h23, rs, rt, some_offset()};         // lw
			11, 12:     random_instruction = {6'h2B, rs, rt, some_offset()};         // sw
			13, 14:
			begin
				offset = random(6); // forward, not past the end of the body
				if(random(8) == 0) offset = -2 - random(10);
				if(place + 1 + offset > BODY || place + 1 + offset < 0) offset = 0;
				random_instruction = {random(2) ? 6'h04 : 6'h05, rs, rt, offset[15:0]};
			end
			default:    random_instruction = 32'h0; // sll, used as nop
		endcase
	endfunction

	task automatic generate_program;
		int first, step;
		used[0] = 0;
		first = random(31); step = 1 + random(30);
		for(int i = 1; i < 6; i++) used[i] = 1 + (first + i * step) % 31; // all different, as 31 is prime
		for(int i = 0; i < 256; i++)
		begin
			start[i] = random(2) ? $random(seed) : random(64);
			code[i]  = random_instruction(i);
		end
		for(int i = 1; i < 6; i++) code[i - 1] = {6'h08, 5'd0, used[i], 16'(random(65536))};
		// store the registers at the end, so that they can be compared too
		for(int i = 1; i < 6; i++) code[BODY + i - 1] = {6'h2B, 5'd0, used[i], 16'(4 * (200 + i))};
		code[BODY + 5] = 32'h1000FFFF;
		// must never run: these would change what was just stored
		for(int i = BODY + 6; i < 256; i++) code[i] = {6'h2B, 5'd0, 5'd0, 16'(4 * (200 + i % 6))};
	endtask

	// one instruction at a time, as in the MIPS manual
	task automatic run_model;
		logic [31:0] pc, instruction, a, b, imm, address;
		register[0] = 0;
		for(int i = 0; i < 256; i++) data[i] = start[i];
		pc = 0; finished = 0; steps = 0;
		while(!finished && steps < MAX_STEPS)
		begin
			instruction = code[pc[9:2]];
			a = register[instruction[25:21]]; b = register[instruction[20:16]];
			imm = $signed(instruction[15:0]);
			address = a + imm;
			finished = (instruction == 32'h1000FFFF);
			pc += 4;
			case(instruction[31:26])
				6'h00:
					case(instruction[5:0])
						6'h20: register[instruction[15:11]] = a + b;
						6'h22: register[instruction[15:11]] = a - b;
						6'h2A: register[instruction[15:11]] = $signed(a) < $signed(b);
						default: ;
					endcase
				6'h08: register[instruction[20:16]] = a + imm;
				6'h23: register[instruction[20:16]] = data[address[9:2]];
				6'h2B: data[address[9:2]] = b;
				6'h04: if(a == b) pc += imm << 2;
				6'h05: if(a != b) pc += imm << 2;
				default: ;
			endcase
			register[0] = 0;
			steps++;
		end
	endtask

	initial #50_000_000 begin $display("FAIL: timeout"); $finish; end

	int total_steps = 0;
	int cycles = 0;

	always @(posedge DUT.clock)
		if(!DUT.cpu_reset && !LEDG[0]) cycles++;

	initial
	begin
		void'($value$plusargs("seed=%d", seed));
		void'($value$plusargs("programs=%d", programs));
		#2000 `CHECK(LEDG[8], 1'b1, "the clock runs")
		for(int p = 0; p < programs; p++)
		begin
			finished = 0;
			while(!finished) // some programs loop forever: take another one
			begin
				generate_program;
				run_model;
				if(!finished) unfinished++;
			end
			total_steps += steps;

			SW[17] = 1;
			#200;
			for(int i = 0; i < 256; i++)
			begin
				DUT.INSTMEM.memory[i] = code[i];
				DUT.DATAMEM.memory[i] = start[i];
			end
			SW[17] = 0;
			#200;
			fork
				wait(LEDG[0] === 1'b1);
				#(MAX_STEPS * 100);
			join_any
			disable fork;
			`CHECK(LEDG[0], 1'b1, "the program finished")
			#200; // time for a wrong instruction after the end to do damage
			for(int i = 0; i < 256; i++) `CHECK(DUT.DATAMEM.memory[i], data[i], $sformatf("program %0d, data word %0d", p, i))
		end
		$display("CYCLES: %0d for %0d instructions in %0d random programs", cycles, total_steps, programs);
		`FINISH
	end
endmodule
