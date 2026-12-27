module PROGRAM_COUNTER
(
	input  logic        clock, reset, enable,
	input  logic [31:0] pc_next,

	output logic [31:0] pc
);

	always_ff @(posedge clock)
	begin
		if(reset)
			pc <= 32'd0;
		else if(enable)
			pc <= pc_next;
	end

endmodule
