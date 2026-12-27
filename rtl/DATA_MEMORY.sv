// 256 words of dual-port block RAM. Port A belongs to the processor. Port B
// belongs to the switches (loading) and the 7-segment viewer (reading).
// Reads are clocked. Port A takes in the address together with the EX/MEM
// register, so a loaded value is there in the MEM stage.
module DATA_MEMORY #(parameter INIT_FILE = "")
(
	input  logic        clock,

	input  logic        a_write_enable,
	input  logic [7:0]  a_address,
	input  logic [31:0] a_write_data,
	output logic [31:0] a_read_data,

	input  logic        b_write_enable,
	input  logic [7:0]  b_address,
	input  logic [31:0] b_write_data,
	output logic [31:0] b_read_data
);

	(* ramstyle = "M9K, no_rw_check" *) logic [31:0] memory [0:255];

	initial
		if(INIT_FILE != "")
			$readmemh(INIT_FILE, memory);

	always @(posedge clock)
	begin
		if(a_write_enable)
			memory[a_address] <= a_write_data;
		a_read_data <= memory[a_address];
	end

	always @(posedge clock)
	begin
		if(b_write_enable)
			memory[b_address] <= b_write_data;
		b_read_data <= memory[b_address];
	end

endmodule
