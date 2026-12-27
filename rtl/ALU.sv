// EX stage arithmetic. ALUControl uses the usual MIPS codes.
module ALU
(
	input  logic [31:0] SrcA, SrcB,
	input  logic [2:0]  ALUControl,

	output logic [31:0] ALUResult,
	output logic        Zero
);

	localparam logic [2:0] ADD = 3'b010, SUB = 3'b110, SLT = 3'b111;

	logic [31:0] difference;
	logic        less;

	assign difference = SrcA - SrcB;

	// signed compare: when the signs differ, the negative one is smaller
	assign less = (SrcA[31] != SrcB[31]) ? SrcA[31] : difference[31];

	always_comb
		case(ALUControl)
			ADD:     ALUResult = SrcA + SrcB;
			SUB:     ALUResult = difference;
			SLT:     ALUResult = {31'd0, less};
			default: ALUResult = 32'd0;
		endcase

	assign Zero = (ALUResult == 32'd0);

endmodule
