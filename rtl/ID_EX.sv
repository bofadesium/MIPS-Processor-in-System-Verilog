// ID/EX pipeline register. A flush clears the controls, which turns the
// instruction into a bubble.
module ID_EX
(
	input  logic        clock, reset, flush,

	input  logic        RegWriteD, MemtoRegD, MemWriteD, BranchEqD, BranchNeD, ALUSrcD, RegDstD,
	input  logic [2:0]  ALUControlD,
	input  logic [31:0] RD1D, RD2D, SignImmD, PCPlus4D,
	input  logic [4:0]  RsD, RtD, RdD,

	output logic        RegWriteE, MemtoRegE, MemWriteE, BranchEqE, BranchNeE, ALUSrcE, RegDstE,
	output logic [2:0]  ALUControlE,
	output logic [31:0] RD1E, RD2E, SignImmE, PCPlus4E,
	output logic [4:0]  RsE, RtE, RdE
);

	always_ff @(posedge clock)
	begin
		if(reset || flush)
			{RegWriteE, MemtoRegE, MemWriteE, BranchEqE, BranchNeE} <= '0;
		else
			{RegWriteE, MemtoRegE, MemWriteE, BranchEqE, BranchNeE} <=
				{RegWriteD, MemtoRegD, MemWriteD, BranchEqD, BranchNeD};

		// these do nothing without the controls above, so they need no reset
		ALUSrcE     <= ALUSrcD;
		RegDstE     <= RegDstD;
		ALUControlE <= ALUControlD;
		RD1E        <= RD1D;
		RD2E        <= RD2D;
		SignImmE    <= SignImmD;
		PCPlus4E    <= PCPlus4D;
		RsE         <= RsD;
		RtE         <= RtD;
		RdE         <= RdD;
	end

endmodule
