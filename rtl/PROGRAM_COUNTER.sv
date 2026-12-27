// The instruction memory takes in pc_next at the same edge as this register, so
// the word at pc is there in the IF stage. A reset puts pc one word before the
// program, and ValidF is low until the first real word.
module PROGRAM_COUNTER
(
	input  logic        clock, reset, enable,
	input  logic [31:0] pc_next,

	output logic [31:0] pc,
	output logic        ValidF
);

	always_ff @(posedge clock)
	begin
		if(reset)
		begin
			pc     <= 32'hFFFFFFFC;
			ValidF <= 1'b0;
		end
		else if(enable)
		begin
			pc     <= pc_next;
			ValidF <= 1'b1;
		end
	end

endmodule
