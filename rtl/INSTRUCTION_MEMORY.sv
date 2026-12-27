// 256 words of block RAM. It takes in the address at a clock edge, together with
// PROGRAM_COUNTER, so the instruction is there in the IF stage.
module INSTRUCTION_MEMORY #(parameter INIT_FILE = "")
(
	input  logic        clock,

	input  logic        write_enable,
	input  logic [7:0]  write_address,
	input  logic [31:0] write_data,

	input  logic        read_enable, // low during a stall, to keep the instruction
	input  logic [7:0]  read_address,
	output logic [31:0] instruction
);

	(* ramstyle = "M9K, no_rw_check" *) logic [31:0] memory [0:255];

	initial
		if(INIT_FILE != "")
			$readmemh(INIT_FILE, memory);

	always_ff @(posedge clock)
	begin
		if(write_enable)
			memory[write_address] <= write_data;
		if(read_enable)
			instruction <= memory[read_address];
	end

endmodule
