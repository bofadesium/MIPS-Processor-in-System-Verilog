module EX_MEM
(
	input  logic        clock, reset, flush,

	input  logic        RegWriteE, MemtoRegE, BranchEqE, BranchNeE, ZeroE,
	input  logic [31:0] ALUResultE, PCBranchE,
	input  logic [4:0]  WriteRegE,

	output logic        RegWriteM, MemtoRegM, BranchEqM, BranchNeM, ZeroM,
	output logic [31:0] ALUOutM, PCBranchM,
	output logic [4:0]  WriteRegM
);

	always_ff @(posedge clock)
	begin
		if(reset || flush)
			{RegWriteM, MemtoRegM, BranchEqM, BranchNeM} <= '0;
		else
			{RegWriteM, MemtoRegM, BranchEqM, BranchNeM} <=
				{RegWriteE, MemtoRegE, BranchEqE, BranchNeE};

		ZeroM     <= ZeroE;
		ALUOutM   <= ALUResultE;
		PCBranchM <= PCBranchE;
		WriteRegM <= WriteRegE;
	end

endmodule
