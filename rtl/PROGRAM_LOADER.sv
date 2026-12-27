// Turns 16 switches into 32-bit words: the upper half first, then the lower
// half. It keeps its place in each memory separately.
module PROGRAM_LOADER
(
	input  logic        clock, reset,
	input  logic        enter, back,
	input  logic        select_data, // 0: instruction memory, 1: data memory
	input  logic [15:0] switches,

	output logic        instruction_write, data_write,
	output logic [7:0]  write_address,
	output logic [31:0] write_data,

	output logic [7:0]  address, // the next word to enter
	output logic        lower    // the next half to enter
);

	logic [7:0]  word [0:1];
	logic        half [0:1];
	logic [15:0] upper;

	assign address = word[select_data];
	assign lower   = half[select_data];

	always_ff @(posedge clock)
	begin
		instruction_write <= 1'b0;
		data_write        <= 1'b0;

		if(reset)
		begin
			word[0] <= 8'd0;
			word[1] <= 8'd0;
			half[0] <= 1'b0;
			half[1] <= 1'b0;
		end
		else if(enter)
		begin
			half[select_data] <= !lower;
			if(!lower)
				upper <= switches;
			else
			begin
				word[select_data] <= address + 8'd1;
				write_address     <= address;
				write_data        <= {upper, switches};
				instruction_write <= !select_data;
				data_write        <= select_data;
			end
		end
		else if(back)
		begin
			// to the start of this word, or else of the word before it
			half[select_data] <= 1'b0;
			if(!lower && address != 8'd0)
				word[select_data] <= address - 8'd1;
		end
	end

endmodule
