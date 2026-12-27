// EX stage arithmetic. ALUControl uses the usual MIPS codes.
module ALU
(
	input  logic [31:0] SrcA, SrcB,
	input  logic [2:0]  ALUControl,

	output logic [31:0] ALUResult,
	output logic        Zero
);

	localparam logic [2:0] ADD = 3'b010, SUB = 3'b110, SLT = 3'b111;

	logic        subtract;
	logic [31:0] diff;
	logic        less;

	assign subtract = (ALUControl == SUB || ALUControl == SLT);
	assign diff = SrcA + (SrcB ^ {32{subtract}}) + subtract;

	// signed compare: when the signs differ, the negative one is smaller
	assign less = (SrcA[31] != SrcB[31]) ? SrcA[31] : diff[31];

	always_comb
		case(ALUControl)
			ADD:     ALUResult = diff;
			SUB:     ALUResult = diff;
			SLT:     ALUResult = {31'd0, less};
			default: ALUResult = 32'd0;
		endcase

	// beq and bne are the only users of Zero, so compare the operands directly.
	assign Zero = (SrcA == SrcB);

endmodule
